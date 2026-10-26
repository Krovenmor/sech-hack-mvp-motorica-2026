extends MiniGameBase
## Тестовая комната: квадраты вместо арта. Проверяет ввод, судей и оба режима
## темпа на одном чарте. M — сменить режим, R — начать заново.

const COLOR_BG := Color("1d1f24")
const COLOR_TEXT := Color("e8e8ea")
const COLOR_DIM := Color("8a8f98")
const COLOR_CHANNEL: Array[Color] = [Color("f28c28"), Color("3a8ee6")]
const COLOR_TRAP := Color("8a8f98")
const COLOR_GRADE: Array[Color] = [Color("5fd068"), Color("f2c94c"), Color("eb5757")]

const SQUARE_CENTERS: Array[Vector2] = [Vector2(640, 470), Vector2(1280, 470)]
const SQUARE_MIN := 120.0
const SQUARE_GAIN := 240.0
const METER_OFFSET := 230.0
const METER_HEIGHT := 360.0
const LANE_Y := 930.0
const HIT_X := 320.0
const PX_PER_S := 360.0
const POPUP_S := 0.9

var _levels := PackedFloat32Array([0.0, 0.0])
var _beat_flash := 0.0
var _announced := {}
var _results := {}
var _release_now := {}
var _hint_for := -1
var _popups: Array[Dictionary] = []
var _last_run: RunResult
var _font: Font


func _minigame_ready() -> void:
	_font = ThemeDB.fallback_font
	tempo_mode = App.preferred_mode


func _minigame_process(delta: float) -> void:
	_beat_flash = maxf(0.0, _beat_flash - delta * 4.0)
	var now_s := _clock()
	_popups.assign(_popups.filter(func(p: Dictionary) -> bool: return now_s - p.born < POPUP_S))
	queue_redraw()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_M:
			start_run(Tempo.Mode.RHYTHM if tempo_mode == Tempo.Mode.WAIT else Tempo.Mode.WAIT)
		KEY_R:
			start_run(tempo_mode)
		KEY_ESCAPE:
			get_tree().change_scene_to_file(App.LAUNCHER_SCENE)


# --- Хуки ---

func _on_run_started() -> void:
	_announced.clear()
	_results.clear()
	_release_now.clear()
	_hint_for = -1
	_popups.clear()
	_last_run = null


func _on_cue_announced(index: int, _cue: Cue) -> void:
	_announced[index] = true


func _on_cue_event(index: int, cue: Cue, event_name: StringName, data: Dictionary) -> void:
	match event_name:
		&"release_now":
			_release_now[index] = true
		&"attempt_failed":
			_popup("Ещё раз: " + CueResult.error_label(data.error), COLOR_GRADE[1], _popup_pos(cue))
		&"dip":
			_popup("провал", COLOR_DIM, _popup_pos(cue) + Vector2(0, 40))
		&"hint":
			_hint_for = index
		&"held_before_prompt":
			_popup("Отпусти и повтори", COLOR_GRADE[1], _popup_pos(cue))


func _on_cue_resolved(index: int, cue: Cue, result: CueResult) -> void:
	_results[index] = result
	var text := CueResult.grade_label(result.grade)
	if result.error != &"":
		text += " · " + CueResult.error_label(result.error)
	_popup(text, COLOR_GRADE[result.grade], _popup_pos(cue))


func _on_stray_onset(ch: int, clean: bool, offset: float) -> void:
	if not clean:
		return
	var text := "рано" if cue_is_coming() else "лишний жест"
	if not is_nan(offset):
		text = CueResult.offset_label(offset)
	_popup(text, COLOR_DIM, SQUARE_CENTERS[ch] + Vector2(0, -200))


func _on_levels(levels: PackedFloat32Array) -> void:
	_levels = levels


func _on_beat(index: int) -> void:
	if index >= 0:
		_beat_flash = 1.0 if posmod(index, Conductor.BEATS_PER_BAR) == 0 else 0.5


func _on_run_finished(run: RunResult) -> void:
	_last_run = run


# --- Отрисовка ---

func _draw() -> void:
	var view := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, view), COLOR_BG)
	if _beat_flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, view), Color(1, 1, 1, 0.05 * _beat_flash))
	_draw_hud(view)
	for ch in Emg.CHANNEL_COUNT:
		_draw_channel(ch)
	_draw_focus_cue()
	if tempo_mode == Tempo.Mode.RHYTHM and chart != null:
		_draw_lane(view)
	for p in _popups:
		var age: float = _clock() - p.born
		var color: Color = p.color
		color.a = 1.0 - age / POPUP_S
		_text(p.pos + Vector2(-300, -age * 60.0), p.text, 34, color, HORIZONTAL_ALIGNMENT_CENTER, 600)
	if _last_run != null:
		_draw_results(view)


func _draw_hud(view: Vector2) -> void:
	var source_name := EmgInput.source.get_display_name() if EmgInput.source != null else "—"
	var lines := [
		"Тестовая комната · %s" % Tempo.mode_name(tempo_mode),
		"Источник: %s" % source_name,
	]
	if sequencer != null:
		var run := sequencer.run
		lines.append("Отлично %d · Хорошо %d · Мимо %d · лишних жестов %d" % [
			run.count(CueResult.Grade.PERFECT), run.count(CueResult.Grade.GOOD),
			run.count(CueResult.Grade.MISS), run.false_activations,
		])
	if tempo_mode == Tempo.Mode.RHYTHM and conductor.is_running():
		lines.append("Доля %.1f · %d BPM" % [conductor.beat_at(now()), roundi(chart.bpm)])
	for i in lines.size():
		_text(Vector2(40, 56 + i * 38), lines[i], 28 if i == 0 else 24, COLOR_TEXT if i == 0 else COLOR_DIM)
	var help := [
		"Сжать (A): S слабо · D средне · F сильно · левый курок",
		"Разжать (B): L слабо · K средне · J сильно · правый курок",
		"M — режим · R — заново · Esc — меню · F1 — отладка · F2 — источник",
	]
	for i in help.size():
		_text(Vector2(view.x - 940, 56 + i * 32), help[i], 22, COLOR_DIM, HORIZONTAL_ALIGNMENT_RIGHT, 900)


func _draw_channel(ch: int) -> void:
	var center := SQUARE_CENTERS[ch]
	var color := COLOR_CHANNEL[ch]
	var active := EmgInput.recognizer.is_active(ch)
	var side := SQUARE_MIN + SQUARE_GAIN * _levels[ch]
	draw_rect(_square(center, side), color if active else color.darkened(0.5))
	var on := SQUARE_MIN + SQUARE_GAIN * EmgInput.recognizer.on_threshold(ch)
	var off := SQUARE_MIN + SQUARE_GAIN * EmgInput.recognizer.off_threshold(ch)
	draw_rect(_square(center, on), Color(1, 1, 1, 0.5), false, 2.0)
	draw_rect(_square(center, off), Color(1, 1, 1, 0.2), false, 2.0)
	var title := "A · СЖАТЬ" if ch == Emg.A else "B · РАЗЖАТЬ"
	_text(center + Vector2(-200, 230), title, 34, color, HORIZONTAL_ALIGNMENT_CENTER, 400)
	_text(center + Vector2(-200, 270), "%d%%" % roundi(_levels[ch] * 100.0), 26, COLOR_DIM, HORIZONTAL_ALIGNMENT_CENTER, 400)


## Ближайшая подсказка, которая уже анонсирована и ещё не решена.
func _focus_index() -> int:
	var best := -1
	for index: int in _announced:
		if not _results.has(index) and (best < 0 or index < best):
			best = index
	return best


func _draw_focus_cue() -> void:
	var index := _focus_index()
	if index < 0:
		return
	var cue := chart.cues[index]
	var color := COLOR_TRAP if cue.gesture == Cue.Gesture.NONE else COLOR_CHANNEL[cue.channel]
	var open: CueJudge = sequencer.judge(index) if sequencer != null else null
	_text(Vector2(560, 160), _cue_text(cue), 52, color if open != null else color.darkened(0.4), HORIZONTAL_ALIGNMENT_CENTER, 800)
	if index == _hint_for:
		_text(Vector2(560, 210), "Подсказка: " + _key_hint(cue), 26, COLOR_DIM, HORIZONTAL_ALIGNMENT_CENTER, 800)
	if open is HoldJudge:
		var hold := open as HoldJudge
		var bar := Rect2(760, 240, 400, 18)
		draw_rect(bar, Color(1, 1, 1, 0.1))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * hold.hold_progress(now()), bar.size.y)), color)
		if _release_now.has(index):
			_text(Vector2(560, 310), "ОТПУСТИ!", 44, COLOR_TEXT, HORIZONTAL_ALIGNMENT_CENTER, 800)
	if cue.gesture == Cue.Gesture.GRADE:
		_draw_zone_meter(cue, color)


func _draw_zone_meter(cue: Cue, color: Color) -> void:
	var center := SQUARE_CENTERS[cue.channel]
	var x := center.x + (METER_OFFSET if cue.channel == Emg.B else -METER_OFFSET)
	var top := center.y - METER_HEIGHT / 2.0
	var px_per_level := METER_HEIGHT / EmgCalibration.MAX_LEVEL
	draw_rect(Rect2(x - 16, top, 32, METER_HEIGHT), Color(1, 1, 1, 0.08))
	var zone_top := top + METER_HEIGHT - cue.zone.y * px_per_level
	draw_rect(Rect2(x - 16, zone_top, 32, (cue.zone.y - cue.zone.x) * px_per_level), Color(color, 0.45))
	var level_y := top + METER_HEIGHT - minf(_levels[cue.channel], EmgCalibration.MAX_LEVEL) * px_per_level
	draw_line(Vector2(x - 28, level_y), Vector2(x + 28, level_y), COLOR_TEXT, 4.0)


func _draw_lane(view: Vector2) -> void:
	var t := now()
	draw_line(Vector2(0, LANE_Y), Vector2(view.x, LANE_Y), Color(1, 1, 1, 0.15), 2.0)
	var spb := chart.seconds_per_beat()
	var first_beat := ceili(conductor.beat_at(t - HIT_X / PX_PER_S))
	var last_beat := floori(conductor.beat_at(t + (view.x - HIT_X) / PX_PER_S))
	for b in range(first_beat, last_beat + 1):
		var bx := HIT_X + (chart.time_of(b) - t) * PX_PER_S
		var tall := 22.0 if posmod(b, Conductor.BEATS_PER_BAR) == 0 else 10.0
		draw_line(Vector2(bx, LANE_Y - tall), Vector2(bx, LANE_Y + tall), Color(1, 1, 1, 0.2), 2.0)
	draw_line(Vector2(HIT_X, LANE_Y - 70), Vector2(HIT_X, LANE_Y + 70), COLOR_TEXT, 3.0)
	for index in chart.cues.size():
		var cue := chart.cues[index]
		var x := HIT_X + (chart.time_of(cue.beat) - t) * PX_PER_S
		if x < -400.0 or x > view.x + 40.0:
			continue
		var color := COLOR_TRAP if cue.gesture == Cue.Gesture.NONE else COLOR_CHANNEL[cue.channel]
		var result: CueResult = _results.get(index)
		if result != null:
			color = Color(COLOR_GRADE[result.grade], 0.5)
		match cue.gesture:
			Cue.Gesture.HOLD:
				var length := cue.hold_beats * spb * PX_PER_S
				draw_rect(Rect2(x - 18, LANE_Y - 18, length + 36, 36), Color(color, 0.6))
				draw_rect(_square(Vector2(x, LANE_Y), 36), color)
			Cue.Gesture.GRADE:
				draw_rect(_square(Vector2(x, LANE_Y), 44), color, false, 4.0)
				_text(Vector2(x - 60, LANE_Y - 40), "%d–%d%%" % [roundi(cue.zone.x * 100), roundi(cue.zone.y * 100)], 20, color, HORIZONTAL_ALIGNMENT_CENTER, 120)
			Cue.Gesture.NONE:
				draw_line(Vector2(x - 16, LANE_Y - 16), Vector2(x + 16, LANE_Y + 16), color, 4.0)
				draw_line(Vector2(x - 16, LANE_Y + 16), Vector2(x + 16, LANE_Y - 16), color, 4.0)
			_:
				draw_rect(_square(Vector2(x, LANE_Y), 36), color)
		if cue.channel >= 0:
			_text(Vector2(x - 30, LANE_Y + 58), Emg.channel_label(cue.channel), 22, color, HORIZONTAL_ALIGNMENT_CENTER, 60)


func _draw_results(view: Vector2) -> void:
	var panel := Rect2(view.x / 2 - 460, 300, 920, 430)
	draw_rect(panel, Color(0, 0, 0, 0.85))
	draw_rect(panel, Color(1, 1, 1, 0.2), false, 2.0)
	var run := _last_run
	var left := panel.position.x + 60
	_text(Vector2(left, panel.position.y + 80), RunResult.rating_label(run.rating()), 56, COLOR_TEXT)
	_text(Vector2(left, panel.position.y + 130), "Счёт %d%% · %s" % [roundi(run.score() * 100), Tempo.mode_name(run.mode)], 28, COLOR_DIM)
	var lines := [
		"Отлично %d · Хорошо %d · Мимо %d" % [run.count(CueResult.Grade.PERFECT), run.count(CueResult.Grade.GOOD), run.count(CueResult.Grade.MISS)],
		"Лишних жестов: %d" % run.false_activations,
	]
	var timing_key := "offset_s" if run.mode == Tempo.Mode.RHYTHM else "reaction_s"
	var median := run.median_metric(timing_key)
	if not is_nan(median):
		var label := "Медиана отклонения" if run.mode == Tempo.Mode.RHYTHM else "Медиана реакции"
		lines.append("%s: %d мс" % [label, roundi(median * 1000.0)])
	var errors := run.error_counts()
	if not errors.is_empty():
		var parts := PackedStringArray()
		for error: StringName in errors:
			parts.append("%s ×%d" % [CueResult.error_label(error), errors[error]])
		lines.append("Ошибки: " + ", ".join(parts))
	for i in lines.size():
		_text(Vector2(left, panel.position.y + 190 + i * 40), lines[i], 26, COLOR_TEXT, HORIZONTAL_ALIGNMENT_LEFT, 800)
	_text(Vector2(left, panel.end.y - 40), "R — заново · M — сменить режим", 24, COLOR_DIM)


# --- Вспомогательное ---

func _cue_text(cue: Cue) -> String:
	var verb := "СЖАТЬ" if cue.channel == Emg.A else "РАЗЖАТЬ"
	match cue.gesture:
		Cue.Gesture.HOLD:
			return "%s И ДЕРЖАТЬ · %.1f с" % [verb, cue.hold_seconds(tempo_mode, chart.seconds_per_beat())]
		Cue.Gesture.GRADE:
			return "%s В ЗОНУ %d–%d%%" % [verb, roundi(cue.zone.x * 100), roundi(cue.zone.y * 100)]
		Cue.Gesture.NONE:
			return "НЕ ДВИГАЙСЯ"
	return verb


func _key_hint(cue: Cue) -> String:
	if cue.gesture == Cue.Gesture.NONE:
		return "ничего не нажимай"
	var key := EmulatorEmgSource.strongest_key(cue.channel)
	if cue.gesture == Cue.Gesture.GRADE:
		var zone_key := EmulatorEmgSource.key_for_level(cue.channel, cue.zone.x, cue.zone.y)
		if zone_key != KEY_NONE:
			key = zone_key
		return "держи %s" % OS.get_keycode_string(key)
	if cue.gesture == Cue.Gesture.HOLD:
		return "зажми %s и отпусти по сигналу" % OS.get_keycode_string(key)
	return "нажми %s" % OS.get_keycode_string(key)


func _popup_pos(cue: Cue) -> Vector2:
	if cue.channel < 0:
		return Vector2(960, 300)
	return SQUARE_CENTERS[cue.channel] + Vector2(0, -200)


func _popup(text: String, color: Color, pos: Vector2) -> void:
	_popups.append({"text": text, "color": color, "pos": pos, "born": _clock()})


func _clock() -> float:
	return Time.get_ticks_msec() / 1000.0


func _square(center: Vector2, side: float) -> Rect2:
	return Rect2(center - Vector2(side, side) / 2.0, Vector2(side, side))


func _text(pos: Vector2, text: String, size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	# В headless-запуске (тесты, CI) шрифта по умолчанию нет.
	if _font != null:
		draw_string(_font, pos, text, align, width, size, color)
