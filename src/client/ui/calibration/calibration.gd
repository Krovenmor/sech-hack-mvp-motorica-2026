extends Node2D
## Проверка сигнала и калибровка с Варежкой (ГДД 3.3, 10.2) — точка входа и «Мастерская
## Варежки» в Бюро (уходя, возвращается туда, откуда пришли: App.calibration_back). При запуске — по стадии игрока: новичку проверка и быстрая калибровка,
## опытного с готовой калибровкой сцена сразу отправляет на карту (App.checks_on_launch).
## Проверка: Варежка повторяет сигнал, рядом две шкалы, задания «сожми», «разожми», «расслабь».
## Потом калибровка по шагам (CalibrationFlow): быстрая, если источник уже калибровали,
## первичная — если нет или пора плановой. Итог — сила по сравнению с прошлым разом и наводка.
## Жесты здесь — задания, поэтому до итога управление ими не работает; Esc — пропустить
## (остаётся прошлая калибровка). Источнику с уже нормализованным сигналом калибровка не нужна.

signal done(calibration: EmgCalibration)

enum Phase { CHECK, CALIBRATE, RESULT, FAILED }

const VIEW := Vector2(1920, 1080)
const BACKGROUND := Color("fdf0d5")
const TEXT := Color("1d1f24")
const DIM := Color("5c6370")
const MITTEN := Color("e76f51")
const BAR_COLORS: Array[Color] = [Color("f28c28"), Color("3a8ee6")]
const MITTEN_POS := Vector2(960, 610)
const BUBBLE_ABOVE := 330.0
const MITTEN_SCALE := 1.6
const BAR_SIZE := Vector2(70, 440)
const BAR_X: Array[float] = [520.0, 1330.0]
const BAR_TOP := 320.0
## Расслабь: оба канала ниже порога выключения столько секунд.
const RELAX_HOLD_S := 1.0
const CHECK_PAUSE_S := 0.8

## Сцена сама уходит на карту; прогон сцен выключает и слушает done.
@export var leaves := true

var phase := Phase.CHECK
var flow: CalibrationFlow
## Задания проверки: squeeze, open, relax → выполнено.
var tasks := {&"squeeze": false, &"open": false, &"relax": false}
var _levels := PackedFloat32Array([0.0, 0.0])
var _relaxed_since := INF
var _checked_at := INF
var _retry_message := ""
## Калибровка из итога — уйдёт в done, когда игрок выберет «На карту».
var _result_calibration: EmgCalibration
var _font: Font
var _menu: GestureMenu
var _menu_box: Control
var _result_title: Label
var _result_text: Label


func _ready() -> void:
	if leaves and App.is_starting() and not App.checks_on_launch():
		Log.info("emg", "стадия «%s», калибровка «%s» есть — сразу на карту" % [
			PlayerProfile.STAGES[App.profile.stage], EmgInput.source.get_display_name()])
		hide()
		set_process(false)
		set_process_unhandled_input(false)
		get_tree().change_scene_to_file.call_deferred(App.HUB_SCENE)
		return
	_font = ThemeDB.fallback_font
	_build_ui()
	EmgInput.onset.connect(_on_onset)
	EmgInput.frame_processed.connect(_on_frame)
	EmgInput.raw_frame.connect(_on_raw_frame)
	EmgInput.quality.connection_changed.connect(_on_connection_changed)
	Log.info("emg", "проверка сигнала: %s" % EmgInput.source.get_display_name())


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec() / 1e6
	if phase == Phase.CHECK:
		_update_check(now)
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE and phase in [Phase.CHECK, Phase.CALIBRATE]:
		Log.info("emg", "калибровка пропущена")
		_leave(null)


# --- Проверка сигнала ---

func _on_onset(ch: int, _t_usec: int, clean: bool, _selectivity: float) -> void:
	if phase != Phase.CHECK or not clean:
		return
	tasks[&"squeeze" if ch == Emg.A else &"open"] = true


func _on_frame(_t_usec: int, levels: PackedFloat32Array) -> void:
	_levels = levels


## Обрыв посреди калибровки — нулевые кадры её испортят: начинаем с проверки сигнала заново.
func _on_connection_changed(connected: bool) -> void:
	if not connected and phase == Phase.CALIBRATE:
		Log.info("emg", "калибровка прервана: нет связи")
		_restart()


func _update_check(now: float) -> void:
	var relaxed := true
	for ch in Emg.CHANNEL_COUNT:
		relaxed = relaxed and _levels[ch] < EmgInput.recognizer.off_threshold(ch)
	if not (tasks.squeeze and tasks.open) or not relaxed:
		_relaxed_since = INF
	elif is_inf(_relaxed_since):
		_relaxed_since = now
	elif now - _relaxed_since >= RELAX_HOLD_S:
		tasks.relax = true
	if tasks.values().all(func(ok: bool) -> bool: return ok):
		if is_inf(_checked_at):
			_checked_at = now
		elif now - _checked_at >= CHECK_PAUSE_S:
			_start_calibration()


func _signal_missing() -> bool:
	return not EmgInput.quality.is_connected_now()


# --- Калибровка ---

func _start_calibration() -> void:
	if not EmgInput.needs_calibration():
		_show_result(null, "Этому источнику калибровка не нужна — сигнал уже в долях силы.")
		return
	flow = CalibrationFlow.new(App.calibration_for(EmgInput.source), App.calibration_need(EmgInput.source) == CalibrationFlow.Need.PRIMARY)
	flow.step_retried.connect(_on_step_retried)
	flow.step_started.connect(_on_step_started)
	flow.finished.connect(_on_flow_finished)
	flow.failed.connect(_on_flow_failed)
	phase = Phase.CALIBRATE
	Log.info("emg", "%s: %d шагов" % [_flow_title().to_lower(), flow.steps.size()])


func _on_raw_frame(t_usec: int, values: PackedFloat32Array) -> void:
	if phase == Phase.CALIBRATE:
		flow.feed(t_usec / 1e6, values)


func _on_step_started(_index: int) -> void:
	if flow.retries == 0:
		_retry_message = ""


func _on_step_retried(_index: int) -> void:
	_retry_message = "Не вижу %s — попробуй ещё раз, чуть сильнее" % ("сжатия" if flow.step().ch == Emg.A else "раскрытия")
	Log.info("emg", "калибровка: шаг %d повторяем (%d)" % [flow.current, flow.retries])


func _on_flow_finished(calibration: EmgCalibration) -> void:
	App.save_calibration(calibration)
	var lines := PackedStringArray()
	for ch in Emg.CHANNEL_COUNT:
		var label := "Сжатие" if ch == Emg.A else "Раскрытие"
		var delta := flow.change(ch)
		if is_nan(delta):
			lines.append("%s: запомнила" % label)
		elif absf(delta) <= CalibrationFlow.CHANGE_WARN:
			lines.append("%s: как в прошлый раз (%s %%)" % [label, _signed(delta)])
		else:
			lines.append("%s: %s %% к прошлому разу — проверь, как сидят датчики" % [label, _signed(delta)])
	var leak := maxf(calibration.crosstalk[Emg.A], calibration.crosstalk[Emg.B])
	if leak > 0.5:
		lines.append("Каналы мешают друг другу (%d %%) — разнеси датчики подальше" % roundi(leak * 100.0))
	_show_result(calibration, "\n".join(lines))


## +12 / −35: с настоящим минусом.
static func _signed(delta: float) -> String:
	return ("%+d" % roundi(delta * 100.0)).replace("-", "−")


func _on_flow_failed(_index: int) -> void:
	phase = Phase.FAILED
	_result_title.text = "Не получилось"
	_result_text.text = "Варежка не видит %s. Проверь, плотно ли прилегают датчики и сухая ли кожа, и попробуй ещё раз." % (
		"сжатия" if flow.step().ch == Emg.A else "раскрытия")
	_open_menu([[&"again", "Ещё раз"], [&"skip", "Пропустить"]])
	Log.info("emg", "калибровка не удалась на шаге %d" % flow.current)


func _show_result(calibration: EmgCalibration, text: String) -> void:
	phase = Phase.RESULT
	_result_title.text = "Готово!"
	_result_text.text = text
	_open_menu([[&"street", "На карту"], [&"again", "Ещё раз"]])
	_result_calibration = calibration


func _open_menu(items: Array) -> void:
	_menu.set_items(items)
	_menu_box.show()
	_menu.activate(0)


func _on_menu_chosen(id: StringName) -> void:
	match id:
		&"again":
			_restart()
		&"street":
			_leave(_result_calibration)
		&"skip":
			_leave(null)


func _restart() -> void:
	_menu_box.hide()
	tasks = {&"squeeze": false, &"open": false, &"relax": false}
	_relaxed_since = INF
	_checked_at = INF
	_retry_message = ""
	flow = null
	phase = Phase.CHECK


func _leave(calibration: EmgCalibration) -> void:
	done.emit(calibration)
	if leaves:
		var back := App.calibration_back
		App.calibration_back = App.HUB_SCENE
		get_tree().change_scene_to_file(back)


# --- Рисование ---

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW), BACKGROUND)
	var title := "Проверка сигнала"
	if phase == Phase.CALIBRATE:
		title = _flow_title()
	elif phase in [Phase.RESULT, Phase.FAILED]:
		title = "Калибровка"
	Sketch.text(self, _font, Vector2(0, 110), title, 60, TEXT, HORIZONTAL_ALIGNMENT_CENTER, VIEW.x)
	for ch in Emg.CHANNEL_COUNT:
		_draw_bar(ch)
	var hold_ch: int = flow.step().ch if phase == Phase.CALIBRATE else -1
	Sketch.hand(self, MITTEN_POS, _levels[Emg.A], _levels[Emg.B], MITTEN, MITTEN_SCALE)
	Sketch.face(self, MITTEN_POS + Vector2(0, 18), 54.0, &"happy" if hold_ch < 0 else &"calm")
	match phase:
		Phase.CHECK:
			_draw_check()
		Phase.CALIBRATE:
			_draw_calibration()
	if _signal_missing():
		Sketch.text(self, _font, Vector2(0, 810), "Нет сигнала — проверь, подключены ли датчики", 34, Sketch.GRADE_COLORS[2], HORIZONTAL_ALIGNMENT_CENTER, VIEW.x)
	if phase in [Phase.CHECK, Phase.CALIBRATE]:
		Sketch.text(self, _font, Vector2(40, 50), "Esc — пропустить (останется прошлая калибровка)", 22, DIM)


func _flow_title() -> String:
	if not flow.primary:
		return "Быстрая калибровка"
	return "Первая калибровка" if flow.previous == null else "Плановая калибровка"


func _draw_bar(ch: int) -> void:
	var rect := Rect2(Vector2(BAR_X[ch], BAR_TOP), BAR_SIZE)
	Sketch.rounded_rect(self, rect, Color(1, 1, 1, 0.8), 18.0)
	var fill := clampf(_levels[ch] / EmgCalibration.MAX_LEVEL, 0.0, 1.0)
	var height := rect.size.y * fill
	Sketch.rounded_rect(self, Rect2(rect.position.x, rect.end.y - height, rect.size.x, height), BAR_COLORS[ch], 18.0)
	var threshold := EmgInput.recognizer.on_threshold(ch) / EmgCalibration.MAX_LEVEL
	var y := rect.end.y - rect.size.y * threshold
	draw_line(Vector2(rect.position.x - 12, y), Vector2(rect.end.x + 12, y), TEXT, 3.0)
	var icon := Vector2(rect.get_center().x, rect.end.y + 90)
	Sketch.hand(self, icon, 1.0 if ch == Emg.A else 0.0, 1.0 if ch == Emg.B else 0.0, BAR_COLORS[ch], 0.35)
	Sketch.text(self, _font, Vector2(rect.get_center().x - 120, rect.end.y + 170), "Сжать" if ch == Emg.A else "Разжать", 30, TEXT, HORIZONTAL_ALIGNMENT_CENTER, 240)


func _draw_check() -> void:
	var lines := [[&"squeeze", "Сожми (F)"], [&"open", "Разожми (J)"], [&"relax", "Расслабь"]]
	var labels: Array[String] = []
	var widths: Array[float] = []
	var gap := 70.0
	var total := -gap
	for item: Array in lines:
		var label: String = ("● " if tasks[item[0]] else "○ ") + item[1]
		labels.append(label)
		widths.append(_font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 38).x if _font != null else 200.0)
		total += widths[-1] + gap
	var x := (VIEW.x - total) / 2.0
	for i in lines.size():
		var ok: bool = tasks[lines[i][0]]
		Sketch.text(self, _font, Vector2(x, 1010), labels[i], 38, Sketch.GRADE_COLORS[0] if ok else TEXT)
		x += widths[i] + gap
	Sketch.bubble(self, _font, MITTEN_POS + Vector2(0, -BUBBLE_ABOVE), _check_prompt(), 36)


func _check_prompt() -> String:
	if not tasks.squeeze:
		return "Сожми кулак — я сожмусь вместе с тобой"
	if not tasks.open:
		return "Теперь раскрой ладонь"
	if not tasks.relax:
		return "А теперь расслабь руку"
	return "Отлично, я тебя чувствую!"


func _draw_calibration() -> void:
	var step := flow.step()
	var prompt := ""
	var hint := ""
	match step.kind:
		CalibrationFlow.Kind.REST:
			prompt = "Расслабь руку и не двигай ей"
			hint = "Запоминаю покой"
		CalibrationFlow.Kind.HOLD:
			prompt = "Сожми кулак и держи" if step.ch == Emg.A else "Раскрой ладонь и держи"
			hint = "Крепко, но без боли · %d из %d" % [flow.rep_of_current(), CalibrationFlow.REPS[flow.primary]]
		CalibrationFlow.Kind.RELAX:
			prompt = "Отпусти и отдохни"
	Sketch.bubble(self, _font, MITTEN_POS + Vector2(0, -BUBBLE_ABOVE), prompt, 38)
	Sketch.text(self, _font, Vector2(0, 985), _retry_message if _retry_message != "" else hint, 34, Sketch.GRADE_COLORS[1] if _retry_message != "" else DIM, HORIZONTAL_ALIGNMENT_CENTER, VIEW.x)
	var now := Time.get_ticks_usec() / 1e6
	var bar := Rect2(720, 1005, 480, 16)
	Sketch.rounded_rect(self, bar, Color(1, 1, 1, 0.8), 9.0)
	Sketch.rounded_rect(self, Rect2(bar.position, Vector2(bar.size.x * flow.progress(now), bar.size.y)), MITTEN, 9.0)
	var dots := flow.steps.size()
	for i in dots:
		var center := Vector2(960.0 + (i - (dots - 1) / 2.0) * 34.0, 1042.0)
		draw_circle(center, 9.0, MITTEN if i < flow.current else (TEXT if i == flow.current else Color(TEXT, 0.25)))


# --- Интерфейс итога ---

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var indicator := SignalIndicator.new()
	indicator.align_right = true
	indicator.position = Vector2(1920 - 760 - 32, 24)
	layer.add_child(indicator)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(860, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color.WHITE
	style.set_corner_radius_all(28)
	style.set_content_margin_all(40)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)
	_result_title = _label(52, TEXT)
	_result_text = _label(28, TEXT)
	_result_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_menu = GestureMenu.new()
	_menu.chosen.connect(_on_menu_chosen)
	for node: Control in [_result_title, _result_text, _menu]:
		box.add_child(node)
	box.add_child(_label(22, DIM, "Разжать — следующий пункт · Сжать — выбрать"))
	_menu_box = center
	_menu_box.hide()


func _label(font_size: int, color: Color, text: String = "") -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
