extends MiniGameBase
## «Котообнимашки» (ГДД 6.2). Кот просит обнять («Мррр?») — сжать и держать, пока он
## не мяукнет, тогда отпустить. Зевающего кота не трогаем. Тренирует удержание
## и своевременное расслабление. Арт — заглушки.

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


func _minigame_ready() -> void:
	_font = ThemeDB.fallback_font
	_sounds.add(&"call_purr", "res://assets/cat_hugging/voice/purr.ogg", Tones.call_syllable(Emg.A))
	_sounds.add(&"call_yawn", "res://assets/cat_hugging/voice/yawn.ogg", Tones.call_syllable(-1))
	_sounds.add(&"meow", "res://assets/cat_hugging/voice/meow.ogg", Tones.blip(880.0, 0.22, 1.5, 0.5))
	_sounds.add(&"happy", "res://assets/cat_hugging/sfx/happy.ogg", Tones.blip(660.0, 0.3, 1.3, 0.4))
	_sounds.add(&"miss", "res://assets/cat_hugging/sfx/miss.ogg", Tones.blip(220.0, 0.25, 0.6))


func _minigame_process(_delta: float) -> void:
	_popups.prune()
	queue_redraw()


# --- Хуки ---

func _on_run_started() -> void:
	_current = -1
	_mood = &"idle"
	_bubble = ""
	_flash_until = 0.0
	_hint = false
	_popups.clear()


func _on_cue_announced(index: int, cue: Cue) -> void:
	_current = index
	_hint = false
	_mood = &"idle"
	_bubble = ""
	var start := call_start(index)
	schedule(start, _ask.bind(index, cue.gesture == Cue.Gesture.NONE))
	var key := &"call_yawn" if cue.gesture == Cue.Gesture.NONE else &"call_purr"
	var spb := chart.seconds_per_beat()
	if _sounds.is_asset(key):
		schedule(start, play_sound.bind(_sounds.get_stream(key)))
	else:
		for k in maxi(1, roundi(chart.lead_beats)):
			schedule(start + k * spb, play_sound.bind(_sounds.get_stream(key)))


## Кот просит обнять (или зевает) — с этого момента жест уместен.
func _ask(index: int, trap: bool) -> void:
	if index != _current or _mood != &"idle":
		return
	_mood = &"yawn" if trap else &"ask"
	_bubble = "Ааа-ууу…" if trap else "Мррр?"


func _on_cue_event(_index: int, _cue: Cue, event_name: StringName, data: Dictionary) -> void:
	match event_name:
		&"hold_started":
			_mood = &"hugged"
			_bubble = ""
		&"release_now":
			_mood = &"meow"
			_bubble = "Мяу!"
			_ear_twitch_at = now()
			play_sound(_sounds.get_stream(&"meow"))
		&"dip":
			_flash(&"squint", "Хм?")
		&"attempt_failed":
			match data.error:
				&"early_release":
					_flash(&"sad", "Уже всё?")
				&"over_hold":
					_flash(&"angry", "Ш-ш-ш!")
				_:
					_flash(&"shock", "?!")
			_popups.add("Ещё раз: " + CueResult.error_label(data.error), Sketch.GRADE_COLORS[1], HEAD + Vector2(0, -260))
			_mood = &"ask"
			_bubble = "Мррр?"
		&"hint":
			_hint = true
		&"held_before_prompt":
			_popups.add("Отпусти и обними снова", Sketch.GRADE_COLORS[1], HEAD + Vector2(0, -260))


func _on_cue_resolved(_index: int, cue: Cue, result: CueResult) -> void:
	_hint = false
	_popups.add(Sketch.result_text(result), Sketch.GRADE_COLORS[result.grade], HEAD + Vector2(0, -260))
	if result.is_hit():
		_mood = &"happy"
		_bubble = "Мурр ♥" if cue.gesture == Cue.Gesture.HOLD else "Хр-р…"
		if cue.gesture == Cue.Gesture.HOLD:
			_burst_at = now()
			play_sound(_sounds.get_stream(&"happy"), AudioBuses.SFX)
		return
	play_sound(_sounds.get_stream(&"miss"), AudioBuses.SFX)
	match result.error:
		&"trap":
			_mood = &"shock"
			_bubble = "Мяу?!"
		&"over_hold":
			_mood = &"angry"
			_bubble = "Ш-ш-ш!"
		&"early_release":
			_mood = &"sad"
			_bubble = "Мяу…"
		_:
			_mood = &"sad"
			_bubble = "Ну и ладно"


func _on_stray_onset(_ch: int, clean: bool) -> void:
	if clean:
		var text := "Рано — дождись «Мррр?»" if cue_is_coming() else "лишний жест"
		_popups.add(text, TEXT, Vector2(960, 860))


func _on_assist(_ch: int) -> void:
	_popups.add("Сделаем полегче", TEXT, Vector2(960, 820))


func _on_levels(levels: PackedFloat32Array) -> void:
	_levels = levels


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_R and autostart:
		start_run(tempo_mode)


func _flash(mood: StringName, bubble: String) -> void:
	_flash_mood = mood
	_flash_bubble = bubble
	_flash_until = Time.get_ticks_msec() / 1000.0 + MOOD_S


# --- Отрисовка ---

func _draw() -> void:
	var view := get_viewport_rect().size
	var t := now()
	draw_rect(Rect2(Vector2.ZERO, view), ROOM)
	draw_rect(Rect2(260, 820, view.x - 520, 160), RUG)
	var flashing := Time.get_ticks_msec() / 1000.0 < _flash_until
	var mood := _flash_mood if flashing else _mood
	_draw_cat(mood, t)
	_draw_hearts(t)
	var bubble := _flash_bubble if flashing else _bubble
	if bubble != "":
		Sketch.bubble(self, _font, HEAD + Vector2(230, -80), bubble)
	Sketch.hand(self, Vector2(960, 1000), _levels[Emg.A], _levels[Emg.B], Sketch.SKIN, 0.8)
	_popups.draw(self, _font)
	_draw_hud(view)


func _draw_cat(mood: StringName, t: float) -> void:
	var hug := _levels[Emg.A] if mood in [&"hugged", &"meow"] else 0.0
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
	var face_mood := &"happy" if mood == &"hugged" else mood
	Sketch.face(self, HEAD, 150.0, face_mood)
	if t - _burst_at < BURST_S:
		var k := (t - _burst_at) / BURST_S
		for i in 6:
			var x := HEAD.x + (i - 2.5) * 70.0
			Sketch.heart(self, Vector2(x, HEAD.y - 160.0 - k * 220.0 - (i % 2) * 40.0), 50.0, Color(HEART, 1.0 - k))


## Шкала мурчания: сердечки заполняются по ходу удержания.
func _draw_hearts(t: float) -> void:
	if sequencer == null or _current < 0:
		return
	var hold := sequencer.judge(_current) as HoldJudge
	if hold == null or not hold.is_holding():
		return
	var filled := hold.hold_progress(t) * HEARTS
	for i in HEARTS:
		var alpha := clampf(filled - i, 0.0, 1.0)
		var pos := Vector2(960 + (i - (HEARTS - 1) / 2.0) * 90.0, 120)
		Sketch.heart(self, pos, 70.0, Color(HEART, 0.2 + 0.8 * alpha))


func _draw_hud(view: Vector2) -> void:
	Sketch.text(self, _font, Vector2(40, 60), "Котообнимашки · %s" % Tempo.mode_name(tempo_mode), 32, TEXT)
	if sequencer != null:
		var run := sequencer.run
		Sketch.text(self, _font, Vector2(40, 100), "Отлично %d · Хорошо %d · Мимо %d" % [
			run.count(CueResult.Grade.PERFECT), run.count(CueResult.Grade.GOOD), run.count(CueResult.Grade.MISS),
		], 24, TEXT)
	Sketch.text(self, _font, Vector2(view.x - 940, 60), "«Мррр?» — сжать и держать (F) · «Мяу!» — отпустить", 24, TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 900)
	Sketch.text(self, _font, Vector2(view.x - 940, 96), "Кот зевает — не трогай · Esc — меню", 22, TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 900)
	if _hint:
		var cue: Cue = chart.cues[_current] if _current >= 0 else null
		var hint := "ничего не делай" if cue != null and cue.gesture == Cue.Gesture.NONE else "зажми F, отпусти, когда кот мяукнет"
		Sketch.text(self, _font, Vector2(0, view.y - 40), "Подсказка: " + hint, 30, TEXT, HORIZONTAL_ALIGNMENT_CENTER, view.x)
