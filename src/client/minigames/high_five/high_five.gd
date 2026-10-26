extends MiniGameBase
## «Дай пять!» (ГДД 6.2). Прохожие просят «пять» (Разжать) или «кулачок» (Сжать),
## а кто-то просто машет на прощание — тогда ничего делать не надо. «Хитрец» сначала
## показывает один жест и за полдоли до ответа меняет его (поле tease в чарте) —
## только в Ритме: в Ожидании нет «последнего момента». Тренирует изоляцию A / B,
## скорость и сдержанность. Арт — заглушки.

const SKY := Color("a8dadc")
const SIDEWALK := Color("8d99ae")
const STREET := Color("3d405b")
const TEXT := Color("1d1f24")
const SPOT := Vector2(1240, 760)
const ENTER_X := 2150.0
const EXIT_LEFT_X := -300.0
const EXIT_RIGHT_X := 2300.0
const PLAYER_HAND := Vector2(560, 600)
const MEET := Vector2(880, 470)
const REACT_S := 0.7
const EXIT_S := 0.7
const CLAP_S := 0.3
const COATS: Array[Color] = [Color("e07a5f"), Color("81b29a"), Color("f2cc8f"), Color("6d9dc5"), Color("b388eb")]
const CALLS := ["Кулачок!", "Дай пять!"]
const WAVE_CALL := "Пока-пока!"
const CALL_KEYS: Array[StringName] = [&"call_a", &"call_b"]

## Индекс подсказки → прохожий: shown, coat, from, arrive, call_at, phase, phase_at, mood,
## exit_x, result.
var _walkers := {}
var _popups := Popups.new()
var _sounds := SoundBank.new()
var _levels := PackedFloat32Array([0.0, 0.0])
var _hint_for := -1
var _clap_at := -100.0
var _font: Font


func _minigame_ready() -> void:
	_font = ThemeDB.fallback_font
	# «Эй — дай — пять!»: момент хлопка — timing в <призыв>.json рядом с файлом.
	_sounds.add_call(&"call_a", Assets.audio("high_five", "cues", "call_a"), Tones.call_syllable(Emg.A))
	_sounds.add_call(&"call_b", Assets.audio("high_five", "cues", "call_b"), Tones.call_syllable(Emg.B))
	_sounds.add_call(&"call_wave", Assets.audio("high_five", "cues", "call_wave"), Tones.call_syllable(-1))
	call_lead_s = _sounds.call_lead()
	_sounds.add(&"clap", Assets.audio("high_five", "sfx", "clap"), Tones.blip(1400.0, 0.08, 0.5, 0.6))
	_sounds.add(&"miss", Assets.audio("high_five", "sfx", "miss"), Tones.blip(220.0, 0.25, 0.6))


func _minigame_process(_delta: float) -> void:
	var t := now()
	for index: int in _walkers.keys():
		var walker: Dictionary = _walkers[index]
		if walker.phase == &"react" and t - walker.phase_at >= REACT_S:
			walker.phase = &"exit"
			walker.phase_at = t
		elif walker.phase == &"exit" and t - walker.phase_at >= EXIT_S:
			_walkers.erase(index)
	_popups.prune()
	queue_redraw()


# --- Хуки ---

func _on_run_started() -> void:
	_walkers.clear()
	_popups.clear()
	_hint_for = -1
	_clap_at = -100.0


func _on_cue_announced(index: int, cue: Cue) -> void:
	var tease := Emg.parse_channel(str(cue.extra.get("tease", ""))) if tempo_mode == Tempo.Mode.RHYTHM else -1
	var shown := tease if tease >= 0 else cue.channel
	var moment := response_moment(index)
	var call_at := call_start(index)
	_walkers[index] = {
		"shown": shown,
		"coat": COATS[index % COATS.size()],
		"from": now(),
		"arrive": moment,
		"call_at": call_at,
		"phase": &"enter",
		"phase_at": now(),
		"mood": &"neutral",
		"exit_x": EXIT_LEFT_X,
		"result": null,
	}
	schedule_call(index, _sounds.call_phrase(CALL_KEYS[shown] if shown >= 0 else &"call_wave"))
	if tease >= 0 and tease != cue.channel:
		schedule(moment - 0.5 * chart.seconds_per_beat(), _reveal.bind(index, cue.channel))


func _on_cue_event(index: int, _cue: Cue, event_name: StringName, data: Dictionary) -> void:
	match event_name:
		&"attempt_failed":
			_set_mood(index, &"shock")
			_popups.add("Ещё раз: " + CueResult.error_label(data.error), Sketch.GRADE_COLORS[1], SPOT + Vector2(0, -470))
		&"hint":
			_hint_for = index
		&"held_before_prompt":
			_popups.add("Отпусти и попробуй снова", Sketch.GRADE_COLORS[1], SPOT + Vector2(0, -470))


func _on_cue_resolved(index: int, cue: Cue, result: CueResult) -> void:
	if index == _hint_for:
		_hint_for = -1
	_popups.add(Sketch.result_text(result), Sketch.GRADE_COLORS[result.grade], SPOT + Vector2(0, -470))
	var walker: Dictionary = _walkers.get(index, {})
	if walker.is_empty():
		return
	walker.phase = &"react"
	walker.phase_at = now()
	walker.result = result
	if result.is_hit():
		walker.mood = &"happy"
		if cue.gesture != Cue.Gesture.NONE:
			_clap_at = now()
			play_sound(_sounds.get_stream(&"clap"), AudioBuses.SFX)
		return
	play_sound(_sounds.get_stream(&"miss"), AudioBuses.SFX)
	match result.error:
		&"trap":
			walker.mood = &"shock"
			walker.exit_x = EXIT_RIGHT_X
		&"no_input":
			walker.mood = &"sad"
			walker.exit_x = EXIT_RIGHT_X
		_:
			walker.mood = &"shock"


func _on_stray_onset(_ch: int, clean: bool, offset: float) -> void:
	if not clean:
		return
	var text := "Рано — дождись просьбы" if cue_is_coming() else "лишний жест"
	if not is_nan(offset):
		text = CueResult.offset_label(offset)
	_popups.add(text, TEXT, PLAYER_HAND + Vector2(0, -260))


func _on_assist(_ch: int) -> void:
	_popups.add("Сделаем полегче", TEXT, PLAYER_HAND + Vector2(0, -320))


func _on_levels(levels: PackedFloat32Array) -> void:
	_levels = levels


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_R and autostart:
		start_run(tempo_mode)


# --- Призыв ---

## «Хитрец» меняет жест в последний момент. Записанный призыв нового жеста звучит с того
## места, откуда его момент жеста придётся на долю; заглушка — одним слогом.
func _reveal(index: int, channel: int) -> void:
	var walker: Dictionary = _walkers.get(index, {})
	if walker.is_empty() or walker.result != null:
		return
	walker.shown = channel
	var phrase := _sounds.call_phrase(CALL_KEYS[channel])
	if phrase.is_recorded():
		stop_call(index, true)
		schedule_call(index, phrase)
	else:
		play_sound(phrase.stream)


func _set_mood(index: int, mood: StringName) -> void:
	var walker: Dictionary = _walkers.get(index, {})
	if not walker.is_empty():
		walker.mood = mood


# --- Отрисовка ---

func _draw() -> void:
	var view := get_viewport_rect().size
	var t := now()
	draw_rect(Rect2(Vector2.ZERO, view), SKY)
	draw_rect(Rect2(0, 780, view.x, view.y - 780), SIDEWALK)
	draw_rect(Rect2(0, 940, view.x, view.y - 940), STREET)
	var order: Array = _walkers.keys()
	order.sort()
	for index: int in order:
		_draw_walker(_walkers[index], t)
	_draw_player(t)
	_popups.draw(self, _font)
	_draw_hud(view)


func _walker_pos(walker: Dictionary, t: float) -> Vector2:
	match walker.phase:
		&"enter":
			var span := maxf(0.001, float(walker.arrive) - float(walker.from))
			var k := clampf((t - float(walker.from)) / span, 0.0, 1.0)
			var pos := Vector2(lerpf(ENTER_X, SPOT.x, 1.0 - (1.0 - k) * (1.0 - k)), SPOT.y)
			if k >= 1.0:
				pos.y -= absf(sin(t * 6.0)) * 8.0  # ждёт и нетерпеливо притоптывает
			return pos
		&"react":
			var bounce := absf(sin((t - float(walker.phase_at)) * 12.0)) * 30.0 if walker.mood == &"happy" else 0.0
			return SPOT - Vector2(0, bounce)
		&"exit":
			var k := clampf((t - float(walker.phase_at)) / EXIT_S, 0.0, 1.0)
			return Vector2(lerpf(SPOT.x, float(walker.exit_x), k * k), SPOT.y)
	return SPOT


func _draw_walker(walker: Dictionary, t: float) -> void:
	var pos := _walker_pos(walker, t)
	var coat: Color = walker.coat
	Sketch.rounded_rect(self, Rect2(pos + Vector2(-75, -260), Vector2(150, 260)), coat, 40.0)
	var head := pos + Vector2(0, -330)
	draw_circle(head, 70.0, Sketch.SKIN)
	Sketch.face(self, head, 70.0, walker.mood)
	if t < float(walker.call_at):
		# Ещё не просит: рука опущена, облачка нет.
		draw_line(pos + Vector2(-60, -200), pos + Vector2(-90, -90), coat, 34.0)
		draw_circle(pos + Vector2(-90, -80), 30.0, Sketch.SKIN)
		return
	var hand_pos := pos + Vector2(-220, -250)
	draw_line(pos + Vector2(-60, -200), hand_pos, coat, 34.0)
	var shown: int = walker.shown
	match shown:
		Emg.A:
			Sketch.hand(self, hand_pos, 1.0, 0.0, Sketch.SKIN, 0.7)
		Emg.B:
			Sketch.hand(self, hand_pos, 0.0, 1.0, Sketch.SKIN, 0.7)
		_:
			Sketch.hand(self, hand_pos + Vector2(sin(t * 10.0) * 20.0, 0), 0.0, 0.6, Sketch.SKIN, 0.7)
	if walker.result == null:
		Sketch.bubble(self, _font, head + Vector2(40, -70), CALLS[shown] if shown >= 0 else WAVE_CALL)


func _draw_player(t: float) -> void:
	draw_line(Vector2(240, 1080), PLAYER_HAND + Vector2(0, 60), Color("457b9d"), 80.0)
	Sketch.hand(self, PLAYER_HAND, _levels[Emg.A], _levels[Emg.B], Sketch.SKIN, 1.2)
	if t - _clap_at < CLAP_S:
		var k := (t - _clap_at) / CLAP_S
		for i in 8:
			var direction := Vector2.RIGHT.rotated(TAU * i / 8.0)
			draw_line(MEET + direction * (40.0 + 80.0 * k), MEET + direction * (70.0 + 120.0 * k), Color(1, 1, 1, 1.0 - k), 8.0)


func _draw_hud(view: Vector2) -> void:
	Sketch.text(self, _font, Vector2(40, 60), "Дай пять! · %s" % Tempo.mode_name(tempo_mode), 32, TEXT)
	if sequencer != null:
		var run := sequencer.run
		Sketch.text(self, _font, Vector2(40, 100), "Отлично %d · Хорошо %d · Мимо %d" % [
			run.count(CueResult.Grade.PERFECT), run.count(CueResult.Grade.GOOD), run.count(CueResult.Grade.MISS),
		], 24, TEXT)
	Sketch.text(self, _font, Vector2(view.x - 940, 60), "Кулачок — сжать (F) · Пять — разжать (J) · машут — ничего", 24, TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 900)
	Sketch.text(self, _font, Vector2(view.x - 940, 96), "Esc — меню · F1 — отладка", 22, TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 900)
	if _hint_for >= 0 and _walkers.has(_hint_for):
		var shown: int = _walkers[_hint_for].shown
		var hint: String = ["Сожми кулак — нажми F", "Раскрой ладонь — нажми J"][shown] if shown >= 0 else "Ничего не делай"
		Sketch.text(self, _font, Vector2(0, view.y - 60), "Подсказка: " + hint, 30, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, view.x)
