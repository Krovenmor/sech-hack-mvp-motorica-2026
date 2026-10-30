extends MiniGameBase
## «Дай пять!»: Bunny отвечает, Fox просит и уходит влево.
## Доля MetroTheme — начало start; ответ — timing записи, окончание — без паузы.

const GAME := "high_five"
const LEVEL_SCENE := "res://minigames/high_five/high_five_lvl.tscn"
const ENTER_S := 1.2
const EXIT_S := 1.6
const SMILE_S := 0.45
const RETRY_GAP_S := 0.3
const AUDIO_GUARD_S := 0.008
const START_KEYS: Array[StringName] = [&"kick_start", &"hand_start"]
const END_KEYS: Array[StringName] = [&"end_kick", &"end_hand"]
const REACH: Array[StringName] = [&"tr_idle_kick", &"tr_idle_hand"]
const WAITING: Array[StringName] = [&"cy_waiting_kick", &"cy_waiting_hand"]
const LOOSE: Array[StringName] = [&"tr_kick_loose", &"tr_hand_loose"]
const POPUP_AT := Vector2(1280, 130)

## Подвод к ладони/кулачку: можно подстроить, если художник переставит персонажей.
@export var hand_contact_offset := Vector2(60, -10)
@export var kick_contact_offset := Vector2(20, -10)

var _sounds := SoundBank.new()
var _phrases: Array[BranchingPhrase] = []
var _popups := Popups.new()
var _font: Font
var _level: Node2D
var _bunny: AnimatedSprite2D
var _fox_template: AnimatedSprite2D
var _signs: Node2D
var _hand_sign: CanvasItem
var _kick_sign: CanvasItem
var _overlay: Node2D
var _bunny_home := Vector2.ZERO
var _fox_home := Vector2.ZERO
var _rounds := {}
var _sign_index := -1
var _bunny_act := 0
var _bunny_tween: Tween
var _walk_tweens: Array[Tween] = []
var _input_channel := -1
var _queue_guard := 0.0


func _minigame_ready() -> void:
	_font = ThemeDB.fallback_font
	if Assets.exists_visual(GAME) and ResourceLoader.exists(LEVEL_SCENE):
		_level = (load(LEVEL_SCENE) as PackedScene).instantiate()
		add_child(_level)
		_bunny = _level.get_node_or_null("Bunny") as AnimatedSprite2D
		_fox_template = _level.get_node_or_null("Fox") as AnimatedSprite2D
		_signs = _level.get_node_or_null("Signs") as Node2D
		_hand_sign = _level.get_node_or_null("Signs/HandSign") as CanvasItem
		_kick_sign = _level.get_node_or_null("Signs/KickSign") as CanvasItem
		if _bunny != null:
			_bunny_home = _bunny.position
		if _fox_template != null:
			_fox_home = _fox_template.position
			_fox_template.stop()
			_fox_template.hide()
	for channel in Emg.CHANNEL_COUNT:
		_sounds.add_call(START_KEYS[channel], Assets.audio(GAME, "cues", START_KEYS[channel]),
			Tones.blip(440.0 + channel * 220.0, 1.2))
		var phrase := _sounds.call_phrase(START_KEYS[channel])
		if not phrase.is_recorded():
			phrase.timing = 1.09
		_sounds.add(END_KEYS[channel], Assets.audio(GAME, "cues", END_KEYS[channel]), Tones.blip(880.0, 1.2))
	_sounds.add(&"end_loose", Assets.audio(GAME, "cues", "end_loose"), Tones.blip(220.0, 2.4))
	for channel in Emg.CHANNEL_COUNT:
		_phrases.append(BranchingPhrase.new(_sounds.get_stream(START_KEYS[channel]), _sounds.get_stream(END_KEYS[channel]), _sounds.get_stream(&"end_loose")))
	call_lead_s = _sounds.call_lead() + ENTER_S
	_overlay = Node2D.new()
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	_show_sign(-1, -1)


func _on_run_started() -> void:
	# F6 запускает сцену без кривой сложности — там тоже расширяем ранний ответ.
	if not difficulty.timing.has("good"):
		timing.good += 0.06
	if not difficulty.timing.has("perfect"):
		timing.perfect += 0.02
	# Переключаем уже играющие синхронные дорожки: нового play() / ожидания замеса нет.
	_queue_guard = AudioServer.get_output_latency() + AUDIO_GUARD_S
	timing.announce_s = ENTER_S
	# Каждый start начинается точно на сетке, даже если timing у файлов различается.
	for index in chart.cues.size():
		var cue := chart.cues[index]
		var window := _copy_timing()
		if cue.gesture == Cue.Gesture.NONE:
			sequencer.cue_time_overrides[index] = chart.time_of(cue.beat) + 0.25
			window.good = 0.25
			window.good_late = 0.75
			window.trap_s = 1.0
		else:
			var phrase := _sounds.call_phrase(START_KEYS[cue.channel])
			sequencer.cue_time_overrides[index] = chart.time_of(cue.beat) + phrase.timing
			# Ответ должен попасть в микшер до перехода на end; позднее — уже промах.
			# Подтверждение приходит на следующем кадре после 50 мс, а не ровно через 50 мс.
			window.tap_confirmation_s = EmgInput.recognizer.min_duration_usec / 1e6 + 1.0 / 60.0
			window.good_late = minf(window.good_late, phrase.stream.get_length() - phrase.timing - _queue_guard - window.tap_confirmation_s)
			window.perfect_late = minf(window.perfect_late, window.good_late)
		sequencer.cue_timings[index] = window
	_play_actor(_bunny, &"idle")
	_popups.clear()


func _copy_timing() -> Timing:
	var copy := Timing.new()
	for property: Dictionary in timing.get_property_list():
		if property.type in [TYPE_FLOAT, TYPE_INT]:
			copy.set(property.name, timing.get(property.name))
	return copy


func call_start(index: int) -> float:
	if _rounds.has(index):
		return float(_rounds[index].start_at)
	return chart.time_of(chart.cues[index].beat) if tempo_mode == Tempo.Mode.RHYTHM else response_moment(index)


func _on_cue_announced(index: int, cue: Cue) -> void:
	var at := call_start(index)
	var fox: AnimatedSprite2D
	if _fox_template != null:
		fox = _fox_template.duplicate() as AnimatedSprite2D
		_level.add_child(fox)
		fox.show()
		fox.position = Vector2(2350, _fox_home.y)
		_play_actor(fox, &"cy_walking")
		_move_fox(fox, _fox_home, maxf(0.01, at - now()))
	_rounds[index] = {"fox": fox, "start_at": at, "seam": at, "deadline": INF,
		"attempt": 0, "committed": false, "failed": false, "result": null, "player": null}
	if cue.gesture == Cue.Gesture.NONE:
		schedule(at, _pass_by.bind(index))
	else:
		_schedule_attempt(index, at)


func _schedule_attempt(index: int, at: float) -> void:
	var round: Dictionary = _rounds[index]
	var phrase := _sounds.call_phrase(START_KEYS[chart.cues[index].channel])
	round.start_at = at
	round.seam = at + phrase.stream.get_length()
	round.deadline = float(round.seam) - _queue_guard
	round.attempt += 1
	round.committed = false
	round.failed = false
	var attempt: int = round.attempt
	schedule(at - audio_delay(), _play_phrase.bind(index, attempt))
	schedule(at, _show_request.bind(index, attempt))


func _play_phrase(index: int, attempt: int) -> void:
	if not _current_attempt(index, attempt):
		return
	var channel := chart.cues[index].channel
	var phrase := _sounds.call_phrase(START_KEYS[channel])
	var stream := _phrases[channel].create_stream()
	stream.resource_name = "%s → end" % START_KEYS[channel]
	var round: Dictionary = _rounds[index]
	var delay := audio_delay()
	var from := maxf(0.0, now() + delay - float(round.start_at))
	round.player = _start_sound(stream, AudioBuses.VOICE, from, INF, float(round.start_at) + phrase.timing, delay)


func _show_request(index: int, attempt: int) -> void:
	if not _current_attempt(index, attempt):
		return
	var channel := chart.cues[index].channel
	_show_sign(index, channel)
	var fox: AnimatedSprite2D = _rounds[index].fox
	_play_actor(fox, REACH[channel])
	schedule(now() + _anim_s(fox, REACH[channel]), _wait_pose.bind(index, attempt))


func _wait_pose(index: int, attempt: int) -> void:
	if _current_attempt(index, attempt) and not _rounds[index].committed:
		_play_actor(_rounds[index].fox, WAITING[chart.cues[index].channel])


func _pass_by(index: int) -> void:
	if not _rounds.has(index):
		return
	_show_sign(-1, -1)
	_play_actor(_rounds[index].fox, &"idle")
	schedule(now() + 0.18, _leave_fox.bind(index))


func _minigame_process(_delta: float) -> void:
	for index: int in _rounds.keys():
		var round: Dictionary = _rounds[index]
		if chart.cues[index].gesture != Cue.Gesture.NONE and not round.committed and now() > float(round.deadline):
			_commit_attempt(index)
	_popups.prune()
	_overlay.queue_redraw()


func _commit_attempt(index: int) -> void:
	var round: Dictionary = _rounds[index]
	round.committed = true
	if _sign_index == index:
		_show_sign(-1, -1)
	if round.result == null and tempo_mode == Tempo.Mode.WAIT:
		# В Ожидании не наказываем за медленную реакцию: доигрываем loose и зовём снова.
		var judge := sequencer.judge(index)
		if judge != null:
			judge.target = INF
		TimelineTrace.close_window(index, &"press", _trace_time(now()))
		var retry_at := float(round.seam) + _sounds.get_stream(&"end_loose").get_length() + RETRY_GAP_S
		schedule(retry_at - audio_delay(), _repeat_request.bind(index, retry_at))
		return
	schedule(maxf(now(), float(round.seam)), _react_fox.bind(index))


func _repeat_request(index: int, at: float) -> void:
	if not _rounds.has(index) or _rounds[index].result != null:
		return
	var judge := sequencer.judge(index)
	if judge == null:
		return
	judge.target = at
	_announced_at[index] = at - timing.announce_s
	_schedule_attempt(index, at)
	_trace_window(index, &"press", chart.cues[index].channel, Vector2(at, float(_rounds[index].deadline)), Vector2(at, float(_rounds[index].deadline)), at)


func _on_cue_event(index: int, _cue: Cue, event_name: StringName, data: Dictionary) -> void:
	match event_name:
		&"attempt_failed":
			if _rounds.has(index):
				_rounds[index].failed = true
				var judge := sequencer.judge(index)
				if judge != null:
					judge.target = INF
				_show_bunny_reply(index, false)
				_popups.add("Ещё раз: " + CueResult.error_label(data.error), Sketch.GRADE_COLORS[1], POPUP_AT)
		&"held_before_prompt":
			_popups.add("Отпусти и попробуй снова", Sketch.GRADE_COLORS[1], POPUP_AT)


func _on_cue_resolved(index: int, cue: Cue, result: CueResult) -> void:
	if not _rounds.has(index):
		return
	var round: Dictionary = _rounds[index]
	round.result = result
	_popups.add(Sketch.result_text(result), Sketch.GRADE_COLORS[result.grade], POPUP_AT)
	if _sign_index == index:
		_show_sign(-1, -1)
	if cue.gesture != Cue.Gesture.NONE:
		if result.is_hit() and is_instance_valid(round.player):
			BranchingPhrase.choose_hit((round.player as AudioStreamPlayer).stream as AudioStreamSynchronized)
		if not round.failed:
			_show_bunny_reply(index, result.is_hit())
		var ending: StringName = END_KEYS[cue.channel] if result.is_hit() else &"end_loose"
		var audio_end := float(round.seam) + _sounds.get_stream(ending).get_length()
		var visual_end := float(round.seam) + _anim_s(round.fox, REACH[cue.channel]) + SMILE_S + _anim_s(round.fox, &"tr_idle_walk") + EXIT_S
		sequencer.wait_rest_until = maxf(audio_end, visual_end)
	else:
		if not result.is_hit():
			_show_bunny_reply(index, false)
		sequencer.wait_rest_until = float(round.start_at) + 0.18 + _anim_s(round.fox, &"tr_idle_walk") + EXIT_S


func _on_emg_onset(ch: int, t_usec: int, clean: bool, selectivity: float) -> void:
	_input_channel = ch
	if tempo_mode == Tempo.Mode.RHYTHM and is_running() and not is_paused():
		# Подтверждённый слишком поздно жест уже не может менять звучащее окончание.
		sequencer.update(now())
	# Lock WAIT exactly when the audio ending has become irrevocable, even if the
	# input callback runs before this frame's _minigame_process.
	if tempo_mode == Tempo.Mode.WAIT and sequencer != null:
		var index := sequencer.current_index()
		if _rounds.has(index) and chart.cues[index].gesture != Cue.Gesture.NONE:
			if now() >= float(_rounds[index].deadline):
				var judge := sequencer.judge(index)
				if judge != null:
					judge.target = INF
	super._on_emg_onset(ch, t_usec, clean, selectivity)
	_input_channel = -1


func _react_fox(index: int) -> void:
	if not _rounds.has(index):
		return
	var round: Dictionary = _rounds[index]
	var channel := chart.cues[index].channel
	var fox: AnimatedSprite2D = round.fox
	_play_actor(fox, REACH[channel], true)
	var back_at := now() + _anim_s(fox, REACH[channel])
	var hit: bool = round.result != null and (round.result as CueResult).is_hit()
	schedule(back_at, _play_actor.bind(fox, &"cy_funny" if hit else &"idle"))
	schedule(back_at + SMILE_S, _leave_fox.bind(index))


func _leave_fox(index: int) -> void:
	if not _rounds.has(index):
		return
	var fox: AnimatedSprite2D = _rounds[index].fox
	_play_actor(fox, &"tr_idle_walk")
	var walk_at := now() + _anim_s(fox, &"tr_idle_walk")
	schedule(walk_at, _walk_out.bind(index))


func _walk_out(index: int) -> void:
	if not _rounds.has(index):
		return
	var fox: AnimatedSprite2D = _rounds[index].fox
	_play_actor(fox, &"cy_walking")
	if is_instance_valid(fox):
		_move_fox(fox, Vector2(-650, _fox_home.y), EXIT_S)
	schedule(now() + EXIT_S, _finish_round.bind(index))


func _finish_round(index: int) -> void:
	if not _rounds.has(index):
		return
	var round: Dictionary = _rounds[index]
	if is_instance_valid(round.fox):
		(round.fox as Node).queue_free()
	if is_instance_valid(round.player):
		_end_sound(round.player)
	_rounds.erase(index)
	if _rounds.is_empty() and is_outro_playing():
		finish_outro()


func _show_bunny_reply(index: int, hit: bool) -> void:
	if _bunny == null:
		return
	_bunny_act += 1
	var act := _bunny_act
	var channel := _input_channel if _input_channel >= 0 else maxi(0, chart.cues[index].channel)
	var reach: StringName = REACH[channel]
	var contact_s := clampf(float(_rounds[index].seam) - now(), 0.08, _anim_s(_bunny, reach))
	_bunny_play(reach, false, _anim_s(_bunny, reach) / contact_s, act)
	_bunny_move(_bunny_home + (hand_contact_offset if channel == Emg.B else kick_contact_offset), contact_s, act)
	var back_at := now() + contact_s + (0.12 if hit else 0.5)
	if not hit:
		schedule(now() + contact_s, _bunny_play.bind(LOOSE[channel], false, 1.0, act))
	schedule(back_at, _bunny_play.bind(reach, true, 1.0, act))
	schedule(back_at, _bunny_move.bind(_bunny_home, _anim_s(_bunny, reach), act))
	var idle_at := back_at + _anim_s(_bunny, reach)
	if hit:
		schedule(idle_at, _bunny_play.bind(&"tr_idle_win", false, 1.0, act))
		idle_at += _anim_s(_bunny, &"tr_idle_win") + 0.15
		schedule(idle_at, _bunny_play.bind(&"tr_idle_win", true, 1.0, act))
		idle_at += _anim_s(_bunny, &"tr_idle_win")
	schedule(idle_at, _bunny_play.bind(&"idle", false, 1.0, act))


func _bunny_play(animation: StringName, backwards: bool, speed: float, act: int) -> void:
	if act == _bunny_act:
		_play_actor(_bunny, animation, backwards, speed)


func _bunny_move(to: Vector2, duration: float, act: int) -> void:
	if act != _bunny_act or _bunny == null:
		return
	if _bunny_tween != null:
		_bunny_tween.kill()
	_bunny_tween = create_tween()
	_bunny_tween.tween_property(_bunny, "position", to, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _move_fox(fox: AnimatedSprite2D, to: Vector2, duration: float) -> void:
	var tween := create_tween()
	tween.tween_property(fox, "position", to, duration)
	_walk_tweens = _walk_tweens.filter(func(item: Tween) -> bool: return item.is_valid())
	_walk_tweens.append(tween)


func _play_actor(actor: AnimatedSprite2D, animation: StringName, backwards: bool = false, speed: float = 1.0) -> void:
	if not is_instance_valid(actor) or actor.is_queued_for_deletion():
		return
	if actor.sprite_frames.has_animation(animation):
		actor.stop()
		actor.play(animation, -speed if backwards else speed, backwards)


func _anim_s(actor: AnimatedSprite2D, animation: StringName) -> float:
	if not is_instance_valid(actor) or not actor.sprite_frames.has_animation(animation):
		return 0.417
	var frames := actor.sprite_frames
	var duration := 0.0
	for frame in frames.get_frame_count(animation):
		duration += frames.get_frame_duration(animation, frame)
	return duration / frames.get_animation_speed(animation)


func _current_attempt(index: int, attempt: int) -> bool:
	return _rounds.has(index) and _rounds[index].attempt == attempt


func _show_sign(index: int, channel: int) -> void:
	_sign_index = index
	if _signs != null:
		_signs.visible = channel >= 0
	if _hand_sign != null:
		_hand_sign.visible = channel == Emg.B
	if _kick_sign != null:
		_kick_sign.visible = channel == Emg.A


func _start_outro() -> bool:
	return not _rounds.is_empty()


func stop_run() -> void:
	_bunny_act += 1
	if _bunny_tween != null:
		_bunny_tween.kill()
	for tween in _walk_tweens:
		if tween.is_valid():
			tween.kill()
	_walk_tweens.clear()
	for round: Dictionary in _rounds.values():
		for key in ["fox", "player"]:
			if is_instance_valid(round[key]):
				(round[key] as Node).queue_free()
	_rounds.clear()
	if _bunny != null:
		_bunny.position = _bunny_home
	_show_sign(-1, -1)
	super.stop_run()


func _on_stray_onset(_ch: int, clean: bool, offset: float) -> void:
	if clean:
		var text := CueResult.offset_label(offset) if not is_nan(offset) else "Дождись знака над сценой"
		_popups.add(text, Color.WHITE, POPUP_AT)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_R and autostart:
		start_run(tempo_mode)


func _draw_overlay() -> void:
	var view := get_viewport_rect().size
	if _level == null:
		_overlay.draw_rect(Rect2(Vector2.ZERO, view), Color("3d405b"))
		if _sign_index >= 0:
			var channel := chart.cues[_sign_index].channel
			Sketch.hand(_overlay, Vector2(960, 540), 1.0 if channel == Emg.A else 0.0, 1.0 if channel == Emg.B else 0.0, Sketch.SKIN, 2.0)
	_draw_hud(_overlay)
	_popups.draw(_overlay, _font)


func _draw_hud(canvas: CanvasItem) -> void:
	const TEXT := Color("1d1f24")
	Sketch.rounded_rect(canvas, Rect2(24, 20, 600, 172), Color(1, 1, 1, 0.8), 18.0)
	Sketch.text(canvas, _font, Vector2(40, 56), "Дай пять! · %s" % Tempo.mode_name(tempo_mode), 28, TEXT)
	if sequencer != null:
		var run := sequencer.run
		Sketch.text(canvas, _font, Vector2(40, 88), "Отлично %d · Хорошо %d · Мимо %d" % [
			run.count(CueResult.Grade.PERFECT), run.count(CueResult.Grade.GOOD), run.count(CueResult.Grade.MISS),
		], 22, TEXT)
	Sketch.text(canvas, _font, Vector2(40, 128), "Кулачок — F · Ладонь — J", 22, TEXT)
	Sketch.text(canvas, _font, Vector2(40, 166), "Проходит мимо — ничего не нажимай · Esc: меню", 20, TEXT)
