extends MiniGameBase
## «Котообнимашки» (ГДД 6.2). Кот грустно зовёт «мяу, мяу, МЯУ!» — сжать на третьем «мяу»
## и держать, пока он не мяукнет весело, — отпустить на третьем весёлом «мяу». Зевающего кота
## не трогаем. Тренирует удержание и своевременное расслабление.
## В Ритме подсказки стоят на долях фоновой музыки (чарт «по музыке», сетка — из описания трека).
## Арт — сцена уровня cat_hugging_lvl.tscn (её правит художник): задник, кот «Cat» (анимации —
## cat.tscn) и сердечки шкалы мурчания «Hearts». Без ассетов — заглушка из Sketch.
## Поверх рисуются кисть, надписи и оценки (_overlay).

const GAME := "cat_hugging"
const LEVEL_SCENE := "res://minigames/cat_hugging/cat_hugging_lvl.tscn"
## Анимации кота (cat.tscn): tr_* играются один раз, cy_* — по кругу, pp_* — туда-обратно.
const A_IN := &"tr_going_in"  # выходит и садится; задом наперёд — уходит в конце
const A_IDLE := &"cy_idle"
const A_ASK := &"cy_hug_request"  # грустное «мяу»: рот открывается на каждый слог
const A_WAIT := &"pp_waiting_for_hugs"
const A_TO_HUG := &"tr_to_hugs"  # прыгает в объятия, дальше крупный план
const A_HUG := &"cy_hearts_bar"
const A_EAR := &"tr_ear_tickle"  # весёлое «мяу»: дёргает ухом на каждый слог
const A_FROM_HUG := &"tr_from_hugs"
const A_ANNOYED := &"tr_overhugging_reaction"
const A_OVERHUG := &"cy_overhugging"
const A_OUT := &"tr_going_out"  # передержали — взъерошился и убежал
const A_CRY_START := &"tr_idle_cry"
const A_CRY := &"pp_crying"
const A_YAWN := &"pp_yawn"  # ловушка: один зевок туда-обратно
const A_STARTLED := &"tr_yawn_interupts"
## С этого кадра tr_to_hugs — уже крупный план: взмах уха может его прервать, прыжок — нет.
const TO_HUG_CLOSE_FRAME := 4
## Слогов в призывах: три через равные промежутки, последний — на timing фразы.
const SYLLABLES := 3
## Доля взмаха уха до кадра с прижатым ухом (2 из 6): он приходится на слог.
const EAR_PEAK := 1.0 / 3.0
## Ожидание: столько кот плачет после неудачной попытки, потом просит снова.
const CRY_S := 1.5
## Ожидание: кот снова зовёт через столько после решения позвать (звук успевает запуститься).
const REASK_DELAY_S := 0.1
## Ритм: запас, чтобы убежавший кот успел сесть до призыва следующей подсказки.
const RUN_MARGIN_S := 0.2
const POPUP_AT := Vector2(960, 170)

# Заглушка без арта
const ROOM := Color("f1faee")
const RUG := Color("e9c46a")
const FUR := Color("f4a261")
const FUR_DARK := Color("e76f51")
const TEXT := Color("1d1f24")
const HEART := Color("e63946")
const CAT := Vector2(960, 640)
const HEAD := CAT + Vector2(0, -250)
const HEARTS := 5
const BURST_S := 0.9
const EAR_TWITCH_S := 0.4

## Подсказка, к которой сейчас относится кот.
var _current := -1
## Настроение заглушки.
var _mood: StringName = &"idle"
var _ear_twitch_at := -100.0
var _burst_at := -100.0
var _hint := false
var _levels := PackedFloat32Array([0.0, 0.0])
var _popups := Popups.new()
var _sounds := SoundBank.new()
var _font: Font
## Слой поверх кота: кисть, надписи, оценки.
var _overlay: Node2D
var _has_level := false
## Кот из сцены уровня; null — арта нет, рисуется заглушка.
var _cat: AnimatedSprite2D
## Сердечки шкалы мурчания из сцены уровня — показываются по одному, пока держат.
var _hearts: Node2D
## Что играть дальше, когда кончится текущая анимация: имена анимаций и действия (Callable).
var _queue: Array = []
## Номер сценки кота: с каждой новой растёт, и отложенные шаги прошлой (слоги призыва)
## уже не срабатывают.
var _act := 0
## Кот убежал после передержки и ещё не вернулся.
var _away := false
## Кот возмущается: его держат после весёлого «мяу» дольше окна «Отлично».
var _impatient := false


func _minigame_ready() -> void:
	_font = ThemeDB.fallback_font
	var packed: PackedScene = load(LEVEL_SCENE) if Assets.exists_visual(GAME) and ResourceLoader.exists(LEVEL_SCENE) else null
	if packed != null:
		var level := packed.instantiate()
		add_child(level)
		_has_level = true
		_cat = level.get_node_or_null("Cat") as AnimatedSprite2D
		_hearts = level.get_node_or_null("Hearts") as Node2D
		if _cat == null:
			Log.error("run", "%s: нет кота — узла Cat (AnimatedSprite2D)" % LEVEL_SCENE)
	if _cat != null:
		_cat.animation_finished.connect(_next_step)
		_cat.animation_looped.connect(_on_cat_looped)
		intro_s = _anim_length(A_IN)
	if _hearts != null:
		_hearts.hide()
	_overlay = Node2D.new()
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	# Грустное «мяу, мяу, МЯУ!» — сжать на третьем; весёлое — отпустить на третьем. Момент
	# жеста — timing в <звук>.json рядом с файлом.
	_sounds.add_call(&"call_hug", Assets.audio(GAME, "cues", "sad-meow"), Tones.call_syllable(Emg.A))
	_sounds.add_call(&"call_yawn", Assets.audio(GAME, "cues", "yawn"), Tones.call_syllable(-1))
	_sounds.add_call(&"release", Assets.audio(GAME, "cues", "happy-meow"), Tones.blip(880.0, 0.22, 1.5, 0.5))
	call_lead_s = _sounds.call_lead()
	_sounds.add(&"happy", Assets.audio(GAME, "sfx", "happy"), Tones.blip(660.0, 0.3, 1.3, 0.4))
	_sounds.add(&"miss", Assets.audio(GAME, "sfx", "miss"), Tones.blip(220.0, 0.25, 0.6))


func _minigame_process(_delta: float) -> void:
	_popups.prune()
	_update_hold()
	queue_redraw()
	_overlay.queue_redraw()


## Декор усиливает движение только пока слышен призыв, включая «отпусти» и зевок.
## Проверяем плееры, а не состояние судьи: удержание может длиться дольше самого cue.
func is_cat_cue_playing() -> bool:
	for child in get_children():
		if child is AudioStreamPlayer and child.playing and child.bus == AudioBuses.VOICE:
			for key: StringName in [&"call_hug", &"call_yawn", &"release"]:
				if child.stream == _sounds.call_phrase(key).stream:
					return true
	return false


# --- Хуки ---

func _on_run_started() -> void:
	_current = -1
	_mood = &"idle"
	_hint = false
	_away = false
	_impatient = false
	_popups.clear()
	if _cat != null:
		_cat.show()
		_act_out(A_IN, [A_IDLE])


func _on_cue_announced(index: int, cue: Cue) -> void:
	_current = index
	_hint = false
	_impatient = false
	var trap := cue.gesture == Cue.Gesture.NONE
	var phrase := _sounds.call_phrase(&"call_yawn" if trap else &"call_hug")
	schedule_call(index, phrase)
	# Кот просит вместе с фразой: рот — на её слоги. Жест во фразе — в Ритме в момент ответа,
	# в Ожидании фраза звучит с открытия подсказки.
	var moment := response_moment(index) + (phrase.lead() if tempo_mode == Tempo.Mode.WAIT else 0.0)
	var first := _syllables(phrase, moment)[0] if phrase.is_recorded() else call_start(index)
	schedule(first, _ask.bind(index, trap, phrase, moment))


## Кот просит обнять (или зевает) — с этого момента жест уместен. moment — жест во фразе.
func _ask(index: int, trap: bool, phrase: CallPhrase, moment: float) -> void:
	if index != _current or _away:
		return
	_mood = &"yawn" if trap else &"ask"
	if _cat == null:
		return
	if trap:
		_act_out(A_YAWN, [A_IDLE])
	else:
		_meow(phrase, moment)


func _on_cue_event(index: int, _cue: Cue, event_name: StringName, data: Dictionary) -> void:
	match event_name:
		&"hold_started":
			# Обняли до конца призыва (в Ожидании) — кот больше не зовёт: лишнее «мяу» посреди
			# объятия легко принять за сигнал отпустить.
			stop_call(index)
			cancel_signal(&"ask")
			_mood = &"hugged"
			_impatient = false
			var release := _sounds.call_phrase(&"release")
			var release_at := float(data.release_at)
			schedule_signal(&"release", release, release_at)
			if _cat != null:
				_away = false  # обняли, пока бегал (Ожидание), — кот сразу в объятиях
				_cat.show()
				_act_out(A_TO_HUG, [A_HUG], 1.0, 1)
				_flick_ears(release, release_at)
		&"release_now":
			_mood = &"release"
			_ear_twitch_at = now()
		&"attempt_failed":
			cancel_signal(&"release")
			_impatient = false
			_popups.add("Ещё раз: " + CueResult.error_label(data.error), Sketch.GRADE_COLORS[1], POPUP_AT)
			match data.error:
				&"early_release":
					_mood = &"sad"
					_cry_then_ask(index, true)
				&"over_hold":
					_mood = &"angry"
					_run_away(index)
				_:
					_mood = &"sad"
					_cry_then_ask(index, false)
		&"hint":
			_hint = true
			_reask(index)
		&"held_before_prompt":
			_popups.add("Отпусти и обними снова", Sketch.GRADE_COLORS[1], POPUP_AT)


func _on_cue_resolved(index: int, cue: Cue, result: CueResult) -> void:
	_hint = false
	_popups.add(Sketch.result_text(result), Sketch.GRADE_COLORS[result.grade], POPUP_AT)
	if result.is_hit():
		if cue.gesture == Cue.Gesture.HOLD:
			_mood = &"happy"
			_burst_at = now()
			play_sound(_sounds.get_stream(&"happy"), AudioBuses.SFX)
			_act_out(A_FROM_HUG, [A_IDLE])
		else:
			# Зевающего кота не тронули — он дозевает и сядет.
			_mood = &"calm"
		return
	play_sound(_sounds.get_stream(&"miss"), AudioBuses.SFX)
	match result.error:
		&"trap":
			_mood = &"shock"
			_act_out(A_STARTLED, [A_IDLE])
		&"over_hold":
			_mood = &"angry"
			_run_away(index)
		&"early_release":
			cancel_signal(&"release")
			_mood = &"sad"
			_act_out(A_FROM_HUG, [A_CRY_START, A_CRY])
		_:
			_mood = &"sad"
			_act_out(A_CRY_START, [A_CRY])


func _on_cue_skipped(_index: int, _cue: Cue) -> void:
	_popups.add("Кот ещё бегает — пропускаем", TEXT, POPUP_AT)


func _on_stray_onset(_ch: int, clean: bool, offset: float) -> void:
	if not clean:
		return
	var text := "Рано — дождись «мяу»" if cue_is_coming() else "лишний жест"
	if not is_nan(offset):
		text = CueResult.offset_label(offset) + " — сжимай на третье «мяу»"
	_popups.add(text, TEXT, Vector2(960, 860))


func _on_assist(_ch: int) -> void:
	_popups.add("Сделаем полегче", TEXT, Vector2(960, 820))


func _on_levels(levels: PackedFloat32Array) -> void:
	_levels = levels


## Прохождение окончено — кот доигрывает реакцию и уходит со сцены, итог — после.
func _start_outro() -> bool:
	if _cat == null or not _cat.visible:
		return false
	if _cat.animation == A_OUT and _cat.is_playing():
		_queue = [_off_stage]  # убегает — пусть добежит и не возвращается
	elif _cat.is_playing() and _plays_once(_cat.animation):
		_queue = [_leave]
	else:
		_leave()
	return true


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_R and autostart:
		start_run(tempo_mode)


# --- Сценки кота ---

## Грустное «мяу»: рот открывается на каждый слог фразы (жест в ней — в moment), после неё
## кот ждёт с раскрытыми лапами.
func _meow(phrase: CallPhrase, moment: float) -> void:
	var syllables := _syllables(phrase, moment)
	_act_out(A_ASK, [], _speed_for(A_ASK, syllables))
	var step := syllables[1] - syllables[0] if syllables.size() > 1 else _anim_length(A_ASK)
	schedule(syllables[syllables.size() - 1] + step, _in_act.bind(_act, _act_out.bind(A_WAIT)))


## Весёлое «мяу»: на каждый его слог кот дёргает ухом — прижатое ухо приходится на слог.
## Пока кот ещё в прыжке в объятия, взмах пропускается.
func _flick_ears(phrase: CallPhrase, moment: float) -> void:
	var syllables := _syllables(phrase, moment)
	var speed := _speed_for(A_EAR, syllables)
	var lead := _anim_length(A_EAR) / speed * EAR_PEAK
	for at in syllables:
		schedule(at - lead, _flick_ear.bind(_act, speed))


func _flick_ear(act: int, speed: float) -> void:
	if act != _act or (_cat.animation == A_TO_HUG and _cat.frame < TO_HUG_CLOSE_FRAME):
		return
	_play_now(A_EAR, [A_HUG], speed)


## Ожидание: неудачная попытка — кот (выпрыгнув из объятий) плачет и снова просит.
func _cry_then_ask(index: int, from_hug: bool) -> void:
	if _cat == null:
		return
	var steps := [A_CRY_START, A_CRY]
	var delay := _anim_length(A_CRY_START) + CRY_S
	if from_hug:
		steps.push_front(A_FROM_HUG)
		delay += _anim_length(A_FROM_HUG)
	_act_out(steps[0], steps.slice(1))
	schedule(now() + delay, _in_act.bind(_act, _reask.bind(index)))


## Ожидание: кот снова зовёт обниматься — грустное «мяу» ещё раз.
func _reask(index: int) -> void:
	if sequencer == null or index != _current or _away or _holding() != null \
			or sequencer.is_cue_resolved(index) or chart.cues[index].gesture != Cue.Gesture.HOLD:
		return
	var phrase := _sounds.call_phrase(&"call_hug")
	var moment := now() + REASK_DELAY_S + phrase.lead()
	schedule_signal(&"ask", phrase, moment)
	_mood = &"ask"
	if _cat != null:
		schedule(_syllables(phrase, moment)[0], _in_act.bind(_act, _meow.bind(phrase, moment)))


## Передержали — кот взъерошился, убежал и вернулся. В Ритме подсказки, призыв которых
## начнётся раньше, чем он сядет, отменяются: кот не ускоряется. В Ожидании, вернувшись,
## снова просит.
func _run_away(from: int) -> void:
	if _cat == null or _away:
		return
	_away = true
	var back_at := now() + _anim_length(A_OUT) + _anim_length(A_IN) + RUN_MARGIN_S
	if tempo_mode == Tempo.Mode.RHYTHM:
		for next in range(from + 1, chart.cues.size()):
			if call_start(next) >= back_at:
				break
			Log.debug("cue", "#%d отменена: кот вернётся только к t=%.2f" % [next, back_at])
			skip_cue(next)
	_act_out(A_OUT, [A_IN, _came_back.bind(from), A_IDLE])


func _came_back(from: int) -> void:
	_away = false
	if tempo_mode == Tempo.Mode.WAIT:
		_reask(from)


func _leave() -> void:
	_act_out(A_IN, [_off_stage], 1.0, 0, true)


func _off_stage() -> void:
	_cat.hide()
	finish_outro()


## Новая сценка кота: first сразу, дальше по очереди then — анимации и действия (Callable).
## Отложенные шаги прошлой сценки после этого не срабатывают (_in_act).
func _act_out(first: StringName, then: Array = [], speed: float = 1.0, from_frame: int = 0, backwards: bool = false) -> void:
	_act += 1
	_play_now(first, then, speed, from_frame, backwards)


## Сыграть first с начала (или с from_frame), не начиная новой сценки.
func _play_now(first: StringName, then: Array = [], speed: float = 1.0, from_frame: int = 0, backwards: bool = false) -> void:
	if _cat == null:
		return
	_queue = then.duplicate()
	if not _cat.sprite_frames.has_animation(first):
		_next_step()
		return
	_cat.play(first, -speed if backwards else speed, backwards)
	# Та же анимация не перезапускается сама — ставим кадр явно.
	if backwards:
		_cat.set_frame_and_progress(_cat.sprite_frames.get_frame_count(first) - 1, 1.0)
	else:
		_cat.set_frame_and_progress(from_frame, 0.0)


## Анимация кончилась — следующий шаг сценки. Действия выполняются сразу; на цикле
## (cy_*, pp_*) сценка стоит, пока не начнётся следующая.
func _next_step() -> void:
	while not _queue.is_empty():
		var step: Variant = _queue.pop_front()
		if step is Callable:
			var act := _act
			(step as Callable).call()
			if act != _act:
				return  # действие начало новую сценку
			continue
		if _cat.sprite_frames.has_animation(step):
			_cat.play(step)
			_cat.set_frame_and_progress(0, 0.0)
			return


## Зевок — один раз туда-обратно: вернулся к первому кадру — дальше по сценке.
func _on_cat_looped() -> void:
	if _cat.animation == A_YAWN and _cat.frame == 0:
		_next_step()


## Отложенный шаг сценки act — если кот всё ещё в ней.
func _in_act(act: int, action: Callable) -> void:
	if act == _act:
		action.call()


## Анимация, которая кончается сама: переход tr_* или зевок.
func _plays_once(animation: StringName) -> bool:
	return animation == A_YAWN or _cat.sprite_frames.get_animation_loop_mode(animation) == SpriteFrames.LOOP_NONE


## Моменты слогов фразы, жест в которой — в moment: SYLLABLES через равные промежутки,
## последний — на moment. У фразы, записанной в темпе трека (по музыке), первый слог — на доле
## начала призыва, за response_delay до жеста; иначе — в начале файла. У заглушки — один, в moment.
func _syllables(phrase: CallPhrase, moment: float) -> PackedFloat32Array:
	var times := PackedFloat32Array()
	var span := phrase.timing if phrase.is_recorded() else 0.0
	var on_grid := sequencer.response_delay() if sequencer != null else 0.0
	if on_grid > 0.0:
		span = minf(span, on_grid)
	if span <= 0.0:
		times.append(moment)
		return times
	for k in SYLLABLES:
		times.append(moment - span * (SYLLABLES - 1 - k) / (SYLLABLES - 1))
	return times


## Скорость анимации, чтобы один её проход занял промежуток между слогами.
func _speed_for(animation: StringName, syllables: PackedFloat32Array) -> float:
	if syllables.size() < 2 or _anim_length(animation) <= 0.0:
		return 1.0
	return _anim_length(animation) / (syllables[1] - syllables[0])


## Длина одного прохода анимации при обычной скорости, с.
func _anim_length(animation: StringName) -> float:
	var frames := _cat.sprite_frames
	if not frames.has_animation(animation):
		return 0.0
	var total := 0.0
	for i in frames.get_frame_count(animation):
		total += frames.get_frame_duration(animation, i)
	return total / frames.get_animation_speed(animation)


## Судья удержания текущей подсказки, если её сейчас держат; иначе null.
func _holding() -> HoldJudge:
	if sequencer == null or _current < 0:
		return null
	var hold := sequencer.judge(_current) as HoldJudge
	return hold if hold != null and hold.is_holding() else null


## Пока держат: сердечки шкалы мурчания появляются по одному по ходу удержания, а после
## весёлого «мяу» и окна «Отлично» кот начинает возмущаться.
func _update_hold() -> void:
	var hold := _holding()
	if _hearts != null:
		_hearts.visible = hold != null
		var progress := hold.hold_progress(now()) if hold != null else 0.0
		var hearts := _hearts.get_children()
		for i in hearts.size():
			var heart := hearts[i] as CanvasItem
			if heart != null:
				heart.visible = progress * hearts.size() >= i + 1
	if hold != null and not _impatient and now() > hold.late_after():
		_impatient = true
		_mood = &"impatient"
		_act_out(A_ANNOYED, [A_OVERHUG])


# --- Отрисовка ---

func _draw() -> void:
	var view := get_viewport_rect().size
	if not _has_level:
		draw_rect(Rect2(Vector2.ZERO, view), ROOM)
		draw_rect(Rect2(260, 820, view.x - 520, 160), RUG)
	if _cat == null:
		_draw_cat(_mood, now())


func _draw_overlay() -> void:
	var view := get_viewport_rect().size
	var t := now()
	if _cat == null:
		_draw_burst(_overlay, t)
		_draw_hearts(_overlay, t)  # у арта — сердечки из сцены уровня
	Sketch.hand(_overlay, Vector2(960, 1000), _levels[Emg.A], _levels[Emg.B], Sketch.SKIN, 0.8)
	_draw_hud(_overlay, view)
	_popups.draw(_overlay, _font)  # поверх подложек интерфейса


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
	var hold := _holding()
	if hold == null:
		return
	var filled := hold.hold_progress(t) * HEARTS
	for i in HEARTS:
		var alpha := clampf(filled - i, 0.0, 1.0)
		var pos := Vector2(960 + (i - (HEARTS - 1) / 2.0) * 90.0, 120)
		Sketch.heart(canvas, pos, 70.0, Color(HEART, 0.2 + 0.8 * alpha))


func _draw_hud(canvas: CanvasItem, view: Vector2) -> void:
	if _has_level:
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
	Sketch.text(canvas, _font, Vector2(view.x - 940, 60), "грустное «мяу» — сжать и держать (F) · весёлое — отпустить", 24, TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 900)
	Sketch.text(canvas, _font, Vector2(view.x - 940, 96), "Кот зевает — не трогай · Esc — меню", 22, TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 900)
	if _hint:
		var cue: Cue = chart.cues[_current] if _current >= 0 else null
		var hint := "ничего не делай" if cue != null and cue.gesture == Cue.Gesture.NONE else "зажми F на третье грустное «мяу», отпусти на третье весёлое"
		Sketch.text(canvas, _font, Vector2(0, view.y - 40), "Подсказка: " + hint, 30, TEXT, HORIZONTAL_ALIGNMENT_CENTER, view.x)
