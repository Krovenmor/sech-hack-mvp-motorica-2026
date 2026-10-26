extends MiniGameBase
## «Котообнимашки» (ГДД 6.2). Кот просит обнять («мяу, мяу, МЯУ!») — сжать на третьем «мяу»
## и держать, пока он не мурлыкнет «Мрр!», тогда отпустить. Зевающего кота не трогаем.
## Тренирует удержание и своевременное расслабление.
## Кот — покадровая анимация из assets/visuals/cat_hugging/cat/, если она есть, иначе заглушка.
## Облачка, шкала сердечек, кисть и надписи рисуются поверх (_overlay).

const ROOM := Color("f1faee")
const RUG := Color("e9c46a")
const FUR := Color("f4a261")
const FUR_DARK := Color("e76f51")
const TEXT := Color("1d1f24")
const HEART := Color("e63946")
const CAT := Vector2(960, 640)
const HEAD := CAT + Vector2(0, -250)
const HEARTS := 5
## Сколько держится временное настроение после провала или неудачной попытки.
const MOOD_S := 0.8
const BURST_S := 0.9
const EAR_TWITCH_S := 0.4

const GAME := "cat_hugging"
const CAT_FRAMES := "cat/cat_sprite_frames.tres"
const BACKGROUND := "background/cat_hugging_background.jpg"
const SPRITE_POS := Vector2(960, 720)
const SPRITE_SCALE := 1.25
## Настроение кота → [вход tr_*, цикл cy_*, выход tr_* (необязательно)].
## Переходы играются один раз: выход из прошлого состояния → вход в новое → цикл.
## Пустой или ещё не нарисованный цикл — кот остаётся на последнем кадре перехода.
## Настроения без своей анимации: основное — init_pos, короткая вспышка — без смены.
const SPRITE_STATES := {
	&"idle": [&"", &"init_pos"],
	&"ask": [&"tr_to_hugging", &"cy_please_hug_me"],
	&"hugged": [&"tr_hugging_to_hearts", &"cy_hugging_hearts"],
	# Сигнал «отпусти» — кот спокойно открывает глаза; недоволен, только если
	# отпускание запаздывает (impatient) или уже передержали (angry).
	&"release": [&"", &"init_pos"],
	&"impatient": [&"", &"cy_please_stop_hug"],
	&"angry": [&"", &"cy_please_stop_hug"],
	&"happy": [&"", &"cy_hugging_hearts"],
	&"sad": [&"tr_to_cry", &"cy_crying", &"tr_crying_to_normal"],
	# Ловушка: кот зевает один раз (1,4 с — почти вся ловушка) и дремлет на последнем кадре.
	&"yawn": [&"tr_yawn", &""],
	&"calm": [&"", &""],
	# Тронули зевающего или не тот жест — удивление и подозрительный взгляд, один раз.
	&"shock": [&"tr_cat_surprised", &""],
}
## Ускорение переходов, когда некогда: короткая вспышка или кот уже снова просит обнять.
const HURRY := 2.0
## Плач после неудачной попытки — дольше обычной вспышки, чтобы успел показаться цикл.
const CRY_FLASH_S := 1.2
## Реакция на итог доигрывает чуть раньше следующего призыва, чтобы не обрезался последний кадр.
const REACT_MARGIN_S := 0.15

## Побег после передержки: шипит (tr_to_run), убегает за правый край, выбегает слева,
## тормозит в центре (tr_from_run) и встаёт. Скорость бега — px/с при обычном темпе.
enum Run { NONE, START, OUT, IN, STOP }
const RUN_SPEED := 2400.0
const RUN_OUT_X := 1920.0 + 420.0
const RUN_IN_X := -420.0
## Побег ускоряется, чтобы кот вернулся к моменту следующего ответа (в Ритме он
## прибегает, пока звучит призыв), но не больше чем во столько раз. Не успевает и так —
## подсказка отменяется, и кот бежит к следующей.
const RUN_MAX_HURRY := 3.0
## Запас до следующего ответа, чтобы кот успел встать.
const RUN_MARGIN_S := 0.2

## Подсказка, к которой сейчас относится кот.
var _current := -1
var _mood: StringName = &"idle"
var _bubble := ""
var _flash_mood: StringName = &""
var _flash_bubble := ""
var _flash_until := 0.0
var _ear_twitch_at := -100.0
var _burst_at := -100.0
var _hint := false
var _levels := PackedFloat32Array([0.0, 0.0])
var _popups := Popups.new()
var _sounds := SoundBank.new()
var _font: Font
## Анимированный кот; null — анимаций нет, рисуется заглушка.
var _sprite: AnimatedSprite2D
var _sprite_mood: StringName = &""
## Что проиграть дальше: [[анимация, скорость], …], последней — цикл.
var _queue: Array = []
var _run := Run.NONE
var _run_speed := 1.0
## Слой поверх кота: облачка, сердечки, кисть, надписи.
var _overlay: Node2D
var _background: Texture2D
## Анимация → {offset, scale}: приводит лист к масштабу init_pos и ставит «на пол».
var _fit := {}
var _anim_scale := 1.0
## К этому моменту реакция на итог подсказки должна доиграть — переход ускоряется.
var _react_until := INF


func _minigame_ready() -> void:
	_font = ThemeDB.fallback_font
	var background_path := Assets.visual(GAME, BACKGROUND)
	if ResourceLoader.exists(background_path):
		_background = load(background_path)
	var frames_path := Assets.visual(GAME, CAT_FRAMES)
	if ResourceLoader.exists(frames_path):
		_sprite = AnimatedSprite2D.new()
		_sprite.sprite_frames = load(frames_path)
		_sprite.position = SPRITE_POS
		_sprite.scale = Vector2.ONE * SPRITE_SCALE
		_fit = SpriteBaseline.fit(_sprite.sprite_frames, &"init_pos")
		_sprite.animation_changed.connect(_on_sprite_animation_changed)
		_sprite.animation_finished.connect(_on_sprite_finished)
		add_child(_sprite)
		_sync_sprite(&"idle")
	_overlay = Node2D.new()
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	# «мяу, мяу, МЯУ!» — сжать на третьем «мяу»: его момент — timing в meow.json.
	_sounds.add_call(&"call_hug", Assets.audio(GAME, "cues", "meow"), Tones.call_syllable(Emg.A))
	_sounds.add_call(&"call_yawn", Assets.audio(GAME, "cues", "yawn"), Tones.call_syllable(-1))
	call_lead_s = _sounds.call_lead()
	_sounds.add(&"release", Assets.audio(GAME, "cues", "release"), Tones.blip(880.0, 0.22, 1.5, 0.5))
	_sounds.add(&"happy", Assets.audio(GAME, "sfx", "happy"), Tones.blip(660.0, 0.3, 1.3, 0.4))
	_sounds.add(&"miss", Assets.audio(GAME, "sfx", "miss"), Tones.blip(220.0, 0.25, 0.6))


func _minigame_process(delta: float) -> void:
	_popups.prune()
	_update_impatience()
	if _sprite != null:
		_update_run(delta)
		if _run == Run.NONE:
			_sync_sprite(_current_mood())
		# Кот чуть сплющивается в такт силе объятия — анимация следует за мышцей.
		var hugging := _run == Run.NONE and _mood in [&"hugged", &"release", &"impatient"]
		var hug := _levels[Emg.A] if hugging else 0.0
		_sprite.scale = SPRITE_SCALE * _anim_scale * Vector2(1.0 + 0.06 * hug, 1.0 - 0.05 * hug)
	queue_redraw()
	_overlay.queue_redraw()


# --- Хуки ---

func _on_run_started() -> void:
	_stop_run()
	_current = -1
	_mood = &"idle"
	_bubble = ""
	_flash_until = 0.0
	_hint = false
	_popups.clear()


func _on_cue_announced(index: int, cue: Cue) -> void:
	_current = index
	_react_until = INF
	_hint = false
	_mood = &"idle"
	_bubble = ""
	var trap := cue.gesture == Cue.Gesture.NONE
	schedule(call_start(index), _ask.bind(index, trap))
	schedule_call(index, _sounds.call_phrase(&"call_yawn" if trap else &"call_hug"))


## Кот просит обнять (или зевает) — с этого момента жест уместен.
func _ask(index: int, trap: bool) -> void:
	if index != _current or _mood != &"idle":
		return
	_mood = &"yawn" if trap else &"ask"
	_bubble = "Ааа-ууу…" if trap else "Мяу?"


func _on_cue_event(index: int, _cue: Cue, event_name: StringName, data: Dictionary) -> void:
	match event_name:
		&"hold_started":
			_stop_run()  # обняли, пока бегал, — кот сразу рядом
			# Обняли до конца призыва (в Ожидании) — кот больше не зовёт: лишнее «мяу» посреди
			# объятия легко принять за сигнал отпустить.
			stop_call(index)
			_mood = &"hugged"
			_bubble = ""
			_flash_until = 0.0  # обняли посреди плача — кот сразу утешается
		&"release_now":
			_mood = &"release"
			_bubble = "Мрр!"
			_ear_twitch_at = now()
			play_sound(_sounds.get_stream(&"release"))
		&"dip":
			_flash(&"squint", "Хм?")
		&"attempt_failed":
			match data.error:
				&"early_release":
					_flash(&"sad", "Уже всё?", CRY_FLASH_S)
				&"over_hold":
					_flash(&"angry", "Ш-ш-ш!")
					_run_away(index)
				_:
					_flash(&"shock", "?!")
			_popups.add("Ещё раз: " + CueResult.error_label(data.error), Sketch.GRADE_COLORS[1], HEAD + Vector2(0, -260))
			_mood = &"ask"
			_bubble = "Мяу?"
		&"hint":
			_hint = true
		&"held_before_prompt":
			_popups.add("Отпусти и обними снова", Sketch.GRADE_COLORS[1], HEAD + Vector2(0, -260))


func _on_cue_resolved(index: int, cue: Cue, result: CueResult) -> void:
	_hint = false
	_react_until = now() + _time_until_next_call(index) - REACT_MARGIN_S
	_popups.add(Sketch.result_text(result), Sketch.GRADE_COLORS[result.grade], HEAD + Vector2(0, -260))
	if result.is_hit():
		if cue.gesture == Cue.Gesture.HOLD:
			_mood = &"happy"
			_bubble = "Мурр ♥"
			_burst_at = now()
			play_sound(_sounds.get_stream(&"happy"), AudioBuses.SFX)
		else:
			# Зевающего кота не тронули — он спокойно дремлет дальше.
			_mood = &"calm"
			_bubble = "Хр-р…"
		return
	play_sound(_sounds.get_stream(&"miss"), AudioBuses.SFX)
	match result.error:
		&"trap":
			_mood = &"shock"
			_bubble = "Мяу?!"
		&"over_hold":
			_mood = &"angry"
			_bubble = "Ш-ш-ш!"
			_run_away(index)
		&"early_release":
			_mood = &"sad"
			_bubble = "Мяу…"
		_:
			_mood = &"sad"
			_bubble = "Ну и ладно"


func _on_cue_skipped(_index: int, _cue: Cue) -> void:
	_popups.add("Кот ещё бегает — пропускаем", TEXT, HEAD + Vector2(0, -260))


func _on_stray_onset(_ch: int, clean: bool, offset: float) -> void:
	if not clean:
		return
	var text := "Рано — дождись «мяу»" if cue_is_coming() else "лишний жест"
	if not is_nan(offset):
		text = CueResult.offset_label(offset) + " — сжимай вместе с третьим «мяу»"
	_popups.add(text, TEXT, Vector2(960, 860))


func _on_assist(_ch: int) -> void:
	_popups.add("Сделаем полегче", TEXT, Vector2(960, 820))


func _on_levels(levels: PackedFloat32Array) -> void:
	_levels = levels


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_R and autostart:
		start_run(tempo_mode)


func _flash(mood: StringName, bubble: String, duration: float = MOOD_S) -> void:
	_flash_mood = mood
	_flash_bubble = bubble
	_flash_until = Time.get_ticks_msec() / 1000.0 + duration


# --- Отрисовка ---

func _draw() -> void:
	var view := get_viewport_rect().size
	if _background != null:
		# Фон заполняет экран целиком (cover), лишнее по краям обрезается.
		var size := _background.get_size()
		var cover := maxf(view.x / size.x, view.y / size.y)
		draw_texture_rect(_background, Rect2((view - size * cover) / 2.0, size * cover), false)
	else:
		draw_rect(Rect2(Vector2.ZERO, view), ROOM)
		draw_rect(Rect2(260, 820, view.x - 520, 160), RUG)
	if _sprite == null:
		_draw_cat(_current_mood(), now())


func _draw_overlay() -> void:
	var view := get_viewport_rect().size
	var t := now()
	if _sprite == null:
		_draw_burst(_overlay, t)  # у анимации свои сердечки
	_draw_hearts(_overlay, t)
	var bubble := _flash_bubble if _is_flashing() else _bubble
	# Облачко следует за котом; пока он убегает, молчит.
	var shift := Vector2(_sprite.position.x - SPRITE_POS.x, 0) if _sprite != null else Vector2.ZERO
	if bubble != "" and _run != Run.OUT:
		Sketch.bubble(_overlay, _font, HEAD + shift + Vector2(230, -80), bubble)
	Sketch.hand(_overlay, Vector2(960, 1000), _levels[Emg.A], _levels[Emg.B], Sketch.SKIN, 0.8)
	_draw_hud(_overlay, view)
	_popups.draw(_overlay, _font)  # поверх подложек интерфейса


## Кот мурлыкнул «Мрр!», а его всё ещё держат дольше окна «Отлично» — начинает возмущаться.
func _update_impatience() -> void:
	if _mood != &"release" or sequencer == null or _current < 0:
		return
	var hold := sequencer.judge(_current) as HoldJudge
	if hold != null and hold.is_holding() and now() > hold.late_after():
		_mood = &"impatient"
		_bubble = "Мяу!!"


func _is_flashing() -> bool:
	return Time.get_ticks_msec() / 1000.0 < _flash_until


func _current_mood() -> StringName:
	return _flash_mood if _is_flashing() else _mood


## Переводит кота в анимацию настроения: выход из прошлого состояния (если есть),
## вход tr_*, затем цикл cy_*. Объятие начинается сразу — анимация следует за мышцей.
func _sync_sprite(mood: StringName) -> void:
	if mood == _sprite_mood:
		return
	var state: Array = SPRITE_STATES.get(mood, [])
	if state.is_empty():
		if mood != _mood:
			return  # короткая вспышка без своей анимации — не дёргаем кота
		state = SPRITE_STATES[&"idle"]
	var previous: Array = SPRITE_STATES.get(_sprite_mood, [])
	_sprite_mood = mood
	var exit_first := previous.size() > 2 and mood != &"hugged"
	# Спешим во вспышке и когда кот выходит из плача, а уже пора снова просить.
	var speed := HURRY if _is_flashing() or (exit_first and mood == &"ask") else 1.0
	if speed == 1.0 and state[0] != &"" and _react_until < INF:
		speed = clampf(_anim_length(state[0]) / maxf(0.001, _react_until - now()), 1.0, HURRY)
	_queue.clear()
	if exit_first:
		_queue.append([previous[2], speed])
	if state[0] != &"":
		_queue.append([state[0], speed])
	_queue.append([state[1], 1.0])
	_play_next()


func _on_sprite_finished() -> void:
	match _run:
		Run.START:
			_run_out()
		Run.STOP:
			_stop_run()
		_:
			_play_next()


## Кот убегает после передержки подсказки from. Скорость — чтобы успеть к ближайшей
## следующей подсказке, до которой хватает ускорения RUN_MAX_HURRY; подсказки раньше
## неё отменяются. Повторный вызов во время побега только пересчитывает скорость.
func _run_away(from: int) -> void:
	if _sprite == null or not _sprite.sprite_frames.has_animation(&"cy_running"):
		return
	var distance := (RUN_OUT_X - SPRITE_POS.x) + (SPRITE_POS.x - RUN_IN_X)
	var natural := _anim_length(&"tr_to_run") + _anim_length(&"tr_from_run") + distance / RUN_SPEED
	var hurry := 1.0
	var next := from + 1
	while next < chart.cues.size():
		var needed := natural / maxf(0.001, _time_until_response(next, from))
		if needed <= RUN_MAX_HURRY or tempo_mode == Tempo.Mode.WAIT:
			# В Ожидании отменять бесполезно: следующая подсказка придёт в то же время.
			hurry = clampf(needed, 1.0, RUN_MAX_HURRY)
			break
		Log.debug("cue", "кот не успеет к #%d даже ×%.0f (нужно ×%.1f) — отменяем" % [next, RUN_MAX_HURRY, needed])
		skip_cue(next)
		next += 1
	if _run != Run.NONE:
		_run_speed = maxf(_run_speed, hurry)
		return
	_run_speed = hurry
	Log.debug("cue", "кот убегает после #%d, скорость ×%.2f" % [from, hurry])
	_queue.clear()
	_run = Run.START
	if _sprite.sprite_frames.has_animation(&"tr_to_run"):
		_sprite.play(&"tr_to_run", _run_speed)
	else:
		_run_out()


func _run_out() -> void:
	_run = Run.OUT
	_sprite.play(&"cy_running", _run_speed)


func _update_run(delta: float) -> void:
	var step := RUN_SPEED * _run_speed * delta
	match _run:
		Run.OUT:
			_sprite.position.x += step
			if _sprite.position.x >= RUN_OUT_X:
				_sprite.position.x = RUN_IN_X
				_run = Run.IN
				if _mood == &"angry":
					_bubble = ""  # возвращается уже успокоившимся
		Run.IN:
			_sprite.position.x = minf(SPRITE_POS.x, _sprite.position.x + step)
			if _sprite.position.x >= SPRITE_POS.x:
				_run = Run.STOP
				if _sprite.sprite_frames.has_animation(&"tr_from_run"):
					_sprite.play(&"tr_from_run", _run_speed)
				else:
					_stop_run()


## Побег закончен или прерван: кот на месте, анимация — по текущему настроению.
func _stop_run() -> void:
	if _run == Run.NONE:
		return
	_run = Run.NONE
	_sprite.position = SPRITE_POS
	_sprite_mood = &""
	if _mood == &"angry":
		_mood = &"idle"
		_bubble = ""


## Сколько осталось до призыва следующей подсказки после итога подсказки from.
func _time_until_next_call(from: int) -> float:
	if from + 1 >= chart.cues.size():
		return INF
	if tempo_mode == Tempo.Mode.RHYTHM:
		return call_start(from + 1) - now()
	return timing.rest_s


## Сколько осталось до момента ответа на подсказку index после подсказки from;
## INF — спешить некуда.
func _time_until_response(index: int, from: int) -> float:
	if sequencer == null:
		return INF
	if tempo_mode == Tempo.Mode.RHYTHM:
		return response_moment(index) - now() - RUN_MARGIN_S
	# Ожидание: следующая откроется после отдыха и анонса; пока текущая открыта — не спешим.
	if sequencer.is_cue_resolved(from):
		return timing.rest_s + timing.announce_s - RUN_MARGIN_S
	return INF


func _anim_length(animation: StringName) -> float:
	var frames := _sprite.sprite_frames
	if not frames.has_animation(animation):
		return 0.0
	var total := 0.0
	for i in frames.get_frame_count(animation):
		total += frames.get_frame_duration(animation, i)
	return total / frames.get_animation_speed(animation)


## Следующая анимация из очереди. Пустые и ещё не нарисованные пропускаются;
## если играть нечего, кот остаётся на последнем кадре.
func _play_next() -> void:
	while not _queue.is_empty():
		var item: Array = _queue.pop_front()
		if item[0] != &"" and _sprite.sprite_frames.has_animation(item[0]):
			_sprite.play(item[0], item[1])
			return


func _on_sprite_animation_changed() -> void:
	var fit: Dictionary = _fit.get(_sprite.animation, {})
	_sprite.offset = fit.get("offset", Vector2.ZERO)
	_anim_scale = fit.get("scale", 1.0)


func _draw_cat(mood: StringName, t: float) -> void:
	var hug := _levels[Emg.A] if mood in [&"hugged", &"release", &"impatient"] else 0.0
	var body_scale := Vector2(1.0 + 0.15 * hug, 1.0 - 0.12 * hug)
	if mood == &"angry":
		body_scale *= 1.2
	draw_set_transform(CAT, 0.0, body_scale)
	draw_circle(Vector2.ZERO, 230.0, FUR)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if mood == &"angry":
		for i in 14:
			var direction := Vector2.RIGHT.rotated(TAU * i / 14.0)
			draw_line(CAT + direction * 250.0, CAT + direction * 300.0, FUR_DARK, 10.0)
	# хвост
	draw_arc(CAT + Vector2(260, 60), 90.0, -0.5 * PI, 0.6 * PI + sin(t * 3.0) * 0.3, 16, FUR_DARK, 26.0)
	# лапы: раскрыты, когда кот просит обнять
	var raised := mood == &"ask"
	for side: float in [-1.0, 1.0]:
		var paw := CAT + (Vector2(side * 250.0, -160.0) if raised else Vector2(side * 170.0, 170.0))
		draw_circle(paw, 55.0, FUR_DARK)
	# голова и уши
	var twitch := sin((t - _ear_twitch_at) * 40.0) * 0.25 if t - _ear_twitch_at < EAR_TWITCH_S else 0.0
	for side: float in [-1.0, 1.0]:
		var ear := HEAD + Vector2(side * 95.0, -110.0)
		var lean := twitch * side
		draw_colored_polygon(PackedVector2Array([
			ear + Vector2(-50, 40).rotated(lean),
			ear + Vector2(50, 40).rotated(lean),
			ear + Vector2(side * 10.0, -70).rotated(lean),
		]), FUR_DARK)
	draw_circle(HEAD, 150.0, FUR)
	var face_mood: StringName = {&"hugged": &"happy", &"impatient": &"squint"}.get(mood, mood)
	Sketch.face(self, HEAD, 150.0, face_mood)


## Сердечки разлетаются после удачных обнимашек.
func _draw_burst(canvas: CanvasItem, t: float) -> void:
	if t - _burst_at >= BURST_S:
		return
	var k := (t - _burst_at) / BURST_S
	for i in 6:
		var x := HEAD.x + (i - 2.5) * 70.0
		Sketch.heart(canvas, Vector2(x, HEAD.y - 160.0 - k * 220.0 - (i % 2) * 40.0), 50.0, Color(HEART, 1.0 - k))


## Шкала мурчания: сердечки заполняются по ходу удержания.
func _draw_hearts(canvas: CanvasItem, t: float) -> void:
	if sequencer == null or _current < 0:
		return
	var hold := sequencer.judge(_current) as HoldJudge
	if hold == null or not hold.is_holding():
		return
	var filled := hold.hold_progress(t) * HEARTS
	for i in HEARTS:
		var alpha := clampf(filled - i, 0.0, 1.0)
		var pos := Vector2(960 + (i - (HEARTS - 1) / 2.0) * 90.0, 120)
		Sketch.heart(canvas, pos, 70.0, Color(HEART, 0.2 + 0.8 * alpha))


func _draw_hud(canvas: CanvasItem, view: Vector2) -> void:
	if _background != null:
		# Подложки, чтобы надписи читались поверх картинки.
		var plate := Color(1, 1, 1, 0.8)
		Sketch.rounded_rect(canvas, Rect2(24, 20, 540, 100), plate, 18.0)
		Sketch.rounded_rect(canvas, Rect2(view.x - 960, 20, 936, 96), plate, 18.0)
		if _hint:
			Sketch.rounded_rect(canvas, Rect2(view.x / 2.0 - 520, view.y - 84, 1040, 60), plate, 18.0)
	Sketch.text(canvas, _font, Vector2(40, 60), "Котообнимашки · %s" % Tempo.mode_name(tempo_mode), 32, TEXT)
	if sequencer != null:
		var run := sequencer.run
		Sketch.text(canvas, _font, Vector2(40, 100), "Отлично %d · Хорошо %d · Мимо %d" % [
			run.count(CueResult.Grade.PERFECT), run.count(CueResult.Grade.GOOD), run.count(CueResult.Grade.MISS),
		], 24, TEXT)
	Sketch.text(canvas, _font, Vector2(view.x - 940, 60), "мяу, мяу, МЯУ! — сжать и держать (F) · «Мрр!» — отпустить", 24, TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 900)
	Sketch.text(canvas, _font, Vector2(view.x - 940, 96), "Кот зевает — не трогай · Esc — меню", 22, TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 900)
	if _hint:
		var cue: Cue = chart.cues[_current] if _current >= 0 else null
		var hint := "ничего не делай" if cue != null and cue.gesture == Cue.Gesture.NONE else "зажми F, отпусти, когда кот мурлыкнет «Мрр!»"
		Sketch.text(canvas, _font, Vector2(0, view.y - 40), "Подсказка: " + hint, 30, TEXT, HORIZONTAL_ALIGNMENT_CENTER, view.x)
