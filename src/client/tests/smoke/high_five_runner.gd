extends Node
## Регрессия тайминга и звука: точная нота, поздний ответ, неверный канал, нет ввода,
## проход мимо, Ожидание без штрафа за паузу, повтор ошибочной попытки, перезапуск.
## Запуск с ассетами: Godot --headless --path src/client res://tests/smoke/high_five_runner.tscn
## Передавайте отдельный --profile-dir; --capture-high-five сохраняет кадры в temp ОС.

var game: MiniGameBase
var failures: Array[String] = []


func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(func() -> void:
		push_error("High five: тайм-аут проверки сцены")
		get_tree().quit(1))
	probe.call_deferred()


func check(condition: bool, label: String) -> void:
	if not condition:
		failures.append(label)
	print("CHECK ", label, ": ", condition)


func until(t: float) -> void:
	while game.now() < t:
		await get_tree().process_frame


func answer(index: int, offset: float = 0.0, wrong: bool = false) -> void:
	var sounds: SoundBank = game.get("_sounds")
	var channel := game.chart.cues[index].channel
	var starts := [&"kick_start", &"hand_start"]
	var delay := sounds.get_stream(starts[channel]).get_length()
	var onset := game.chart.time_of(game.chart.cues[index].beat) + delay + offset
	# Как настоящий распознаватель: подтверждает позже, сообщает время начала жеста.
	await until(onset + 0.06)
	game._on_emg_onset(1 - channel if wrong else channel, roundi(game.ticks_at(onset) * 1e6), true, 1.0)


func snap(label: String) -> void:
	if "--capture-high-five" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_tree().root.get_texture().get_image().save_png(OS.get_temp_dir().path_join("highfive-play-%s.png" % label))


func probe() -> void:
	get_tree().root.content_scale_size = Vector2i(1920, 1080)
	get_tree().root.size = Vector2i(1280, 720)
	var source := SmokeBot.new()
	EmgInput.set_source(source)
	game = load("res://minigames/high_five/high_five.tscn").instantiate()
	game.autostart = false
	game.configure(Chart.load_file(game.chart_path).derive(1.0, 1.0, 4), DifficultySettings.new())
	get_tree().root.add_child(game)
	var sounds: SoundBank = game.get("_sounds")
	var expected := sounds.get_stream(&"hand_start").get_length()
	var metronome_ticks := {}
	var metronome_tap := [true]
	game.conductor.beat.connect(func(beat: int) -> void:
		metronome_ticks[beat] = Time.get_ticks_usec()
		if beat == 0 and metronome_tap[0]:
			metronome_tap[0] = false
			# Метроном запускает призыв; игрок жмёт на конце start, где в записи начинается хлопок.
			game.schedule(game.now() + expected, func() -> void:
				source.levels = PackedFloat32Array([0.0, SmokeBot.PRESS])))
	game.start_run(Tempo.Mode.RHYTHM)
	replay_recorded_playtest()
	var rounds: Dictionary = game.get("_rounds")
	check(is_equal_approx(game.call_start(0), game.chart.time_of(0)), "metronome grid starts the cue, not the input window")
	check(is_equal_approx(game.sequencer.cue_time(0) - game.chart.time_of(0), expected), "response is at the end of start, without the ending tail")
	await until(game.chart.time_of(0) + 0.12)
	check(is_instance_valid(rounds[0].start_player), "start is playing immediately after the metronome click")
	check(game.get("_signs").visible, "sign visible during request")
	check(rounds[0].player == null, "no automatic end before answer")
	await until(game.chart.time_of(0) + expected + 0.12)
	source.levels = PackedFloat32Array([0.0, 0.0])
	check(metronome_ticks.has(0), "Conductor actually emitted the cue-start click")
	check(game.sequencer.run.entries[0].result.grade == CueResult.Grade.PERFECT, "real recognizer tap at the end of start is PERFECT")
	check(rounds[0].player.stream == sounds.get_stream(&"end_hand"), "palm sound starts on answer")
	check(rounds[0].player.get_playback_position() < 0.2, "ending starts immediately from its attack")
	var reaction_at := game.now()
	await until(reaction_at + 0.07)
	await snap("contact")
	while rounds[0].fox.animation != &"cy_funny" and game.now() < reaction_at + 1.5:
		await get_tree().process_frame
	check(rounds[0].fox.animation == &"cy_funny", "fox smiles after hit")
	await snap("smile")
	await answer(1, 0.2)
	check(game.sequencer.run.entries[1].result.grade == CueResult.Grade.GOOD, "200 ms late is GOOD, not MISS")
	check(rounds[1].player.stream == sounds.get_stream(&"end_kick"), "late valid fist plays clap")
	await answer(2, 0.0, true)
	check(game.sequencer.run.entries[2].result.grade == CueResult.Grade.MISS, "wrong channel fails once")
	check(rounds[2].player.stream == sounds.get_stream(&"end_loose"), "wrong gesture plays sad ending immediately")
	await snap("wrong")
	await until(game.call_start(3) + 0.3)
	check(not game.get("_signs").visible, "passerby has no sign")
	check(rounds[3].player == null, "passerby has no greeting audio")
	await snap("trap")
	while not game.sequencer.is_finished() or game.is_outro_playing():
		await get_tree().process_frame
	check(rounds.is_empty(), "outro removes every visitor")

	# Слишком ранний жест слышен сразу как ошибка, даже до открытия судьи.
	game.configure(game.chart.derive(1.0, 1.0, 1), DifficultySettings.new())
	game.start_run(Tempo.Mode.RHYTHM)
	var early_window: Timing = game.sequencer.cue_timings[0]
	var early_at := game.sequencer.cue_time(0) - early_window.good - 0.1
	await until(early_at)
	game._on_emg_onset(game.chart.cues[0].channel, roundi(game.ticks_at(early_at) * 1e6), true, 1.0)
	check(game.sequencer.run.false_activations == 1, "outside-window input is recorded as stray")
	check(rounds[0].player.stream == sounds.get_stream(&"end_loose"), "outside-window input plays sad immediately")

	# При отсутствии ввода sad появляется только после полного позднего окна.
	game.configure(game.chart.derive(1.0, 1.0, 1), DifficultySettings.new())
	game.start_run(Tempo.Mode.RHYTHM)
	var target := game.sequencer.cue_time(0)
	var window: Timing = game.sequencer.cue_timings[0]
	await until(target + window.good_late - 0.02)
	check(game.sequencer.run.entries.is_empty() and rounds[0].player == null, "silence does not close the late window early")
	await until(target + window.good_late + window.tap_confirmation_s + 0.1)
	check(game.sequencer.run.count(CueResult.Grade.MISS) == 1, "no input resolves exactly one miss")
	check(rounds[0].player.stream == sounds.get_stream(&"end_loose"), "no-input sad starts after window closes")
	var miss_player: AudioStreamPlayer = rounds[0].player
	await until(game.now() + 0.2)
	check(rounds[0].player == miss_player, "automatic miss sound is not retriggered")

	game.start_run(Tempo.Mode.WAIT)
	await until(game.call_start(0) + 4.0)
	check(game.sequencer.run.entries.is_empty(), "WAIT silence does not fail")
	check(rounds[0].player == null and rounds[0].attempt == 1, "WAIT keeps waiting without automatic sad sounds")
	game._on_emg_onset(1 - game.chart.cues[0].channel, Time.get_ticks_usec(), true, 1.0)
	check(rounds[0].failed, "WAIT wrong gesture counted")
	check(rounds[0].player.stream == sounds.get_stream(&"end_loose"), "WAIT wrong gesture sounds immediately")
	while int(rounds[0].attempt) < 2:
		await get_tree().process_frame
	await until(float(rounds[0].start_at) + 0.2)
	game._on_emg_onset(game.chart.cues[0].channel, Time.get_ticks_usec(), true, 1.0)
	check(game.sequencer.run.entries.size() == 1, "WAIT retry accepts correct answer")
	check(rounds[0].player.stream == sounds.get_stream(&"end_hand"), "WAIT retry plays successful ending")
	game.start_run(Tempo.Mode.RHYTHM)
	check(rounds.is_empty(), "restart clears old actors and attempts")
	game.stop_run()
	game.queue_free()
	game = null
	await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout
	print("PROBE failures: ", failures)
	get_tree().quit(0 if failures.is_empty() else 1)


## Независимые реальные нажатия, а не бот, вычисляющий ввод из цели судьи.
func replay_recorded_playtest() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/high_five_playtest.json"))
	var recorded_chart := Chart.load_file(game.chart_path)
	recorded_chart.offset_s = data.grid_start_s
	recorded_chart.bpm = 60.0 / float(data.grid_interval_s)
	var replay := CueSequencer.new(recorded_chart, Tempo.Mode.RHYTHM, game.timing)
	replay.call_lead_s = game.call_lead_s
	for index in recorded_chart.cues.size():
		var cue := recorded_chart.cues[index]
		var trap := cue.gesture == Cue.Gesture.NONE
		replay.cue_time_overrides[index] = recorded_chart.time_of(cue.beat) + (0.25 if trap else game._response_delay(cue.channel))
		replay.cue_timings[index] = game.sequencer.cue_timings[3 if trap else 0]
	replay.start(0.0)
	var at := 0.0
	for input: Dictionary in data.inputs:
		var confirmed := float(input.onset_s) + float(input.confirmation_s)
		while at < confirmed:
			at = minf(confirmed, at + 1.0 / 120.0)
			replay.update(at)
		replay.on_onset(Emg.A if input.ch == "A" else Emg.B, input.onset_s, true, 1.0)
	while at < 64.0:
		at += 1.0 / 120.0
		replay.update(at)
	var steady_indices: Array[int] = []
	for index: float in data.perfect_cue_indices:
		steady_indices.append(int(index))
	var checked := 0
	for entry: Dictionary in replay.run.entries:
		if int(entry.index) in steady_indices:
			checked += 1
			check(entry.result.grade == CueResult.Grade.PERFECT, "recorded on-beat input #%d is PERFECT" % entry.index)
	check(checked == 8, "all eight steady recorded inputs were checked")
	check(replay.run.count(CueResult.Grade.PERFECT) == 10, "playtest replay: 8 steady hits and 2 ignored passersby are PERFECT")
	check(replay.run.count(CueResult.Grade.GOOD) == 1, "playtest replay: one late beginning input is GOOD")
	check(replay.run.count(CueResult.Grade.MISS) == 1, "playtest replay: only the first wrong-channel input misses")
