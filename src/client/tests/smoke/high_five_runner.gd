extends Node
## Проверка ветвления звука, анимаций, ловушки, повторов Ожидания и перезапуска.
## Запуск: Godot --headless --path src/client res://tests/smoke/high_five_runner.tscn
## Передавайте отдельный --profile-dir; --capture-high-five сохраняет кадры в папку temp ОС.

var game: MiniGameBase
var failures: Array[String] = []

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void:
		push_error("High five: тайм-аут проверки сцены")
		get_tree().quit(1))
	call_deferred("probe")

func check(condition: bool, label: String) -> void:
	if not condition:
		failures.append(label)
	print("CHECK ", label, ": ", condition)

func until(t: float) -> void:
	while game.now() < t:
		await get_tree().process_frame

func snap(label: String) -> void:
	if "--capture-high-five" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_tree().root.get_texture().get_image().save_png(OS.get_temp_dir().path_join("highfive-play-%s.png" % label))

func probe() -> void:
	get_tree().root.content_scale_size = Vector2i(1920, 1080)
	get_tree().root.size = Vector2i(1280, 720)
	get_tree().root.get_node("EmgInput").set_source(SmokeBot.new())
	game = load("res://minigames/high_five/high_five.tscn").instantiate()
	game.autostart = false
	game.configure(Chart.load_file(game.chart_path).derive(1.0, 1.0, 4), DifficultySettings.new())
	get_tree().root.add_child(game)
	game.start_run(Tempo.Mode.RHYTHM)
	await until(game.sequencer.cue_time(0))
	check(game.get("_signs").visible, "sign visible during request")
	game.sequencer.on_onset(game.chart.cues[0].channel, game.now(), true, 1.0)
	var rounds: Dictionary = game.get("_rounds")
	var player: AudioStreamPlayer = rounds[0].player
	check((player.stream as AudioStreamSynchronized).get_sync_stream_volume(BranchingPhrase.HIT) == 0.0, "success ending selected")
	await until(float(rounds[0].seam) - 0.015)
	await snap("contact")
	while rounds[0].fox.animation != &"cy_funny" and game.now() < float(rounds[0].seam) + 1.5:
		await get_tree().process_frame
	check(rounds[0].fox.animation == &"cy_funny", "fox smiles after hit")
	await snap("smile")
	await until(game.sequencer.cue_time(1))
	game.sequencer.on_onset(1 - game.chart.cues[1].channel, game.now(), true, 1.0)
	check((rounds[1].player.stream as AudioStreamSynchronized).get_sync_stream_volume(BranchingPhrase.MISS) == 0.0, "wrong gesture selects miss ending")
	await until(float(rounds[1].seam) + 0.1)
	await snap("wrong")
	await until(game.call_start(3) + 0.3)
	check(not game.get("_signs").visible, "passerby has no sign")
	check(rounds[3].player == null, "passerby has no greeting audio")
	await snap("trap")
	while not game.sequencer.is_finished() or game.is_outro_playing():
		await get_tree().process_frame
	check(rounds.is_empty(), "outro removes every visitor")
	check(game.sequencer.run.count(CueResult.Grade.MISS) == 2, "wrong gesture and missing answer each fail once")
	game.start_run(Tempo.Mode.WAIT)
	await until(game.call_start(0) + 1.4)
	check(game.sequencer.run.entries.is_empty(), "WAIT silence does not fail")
	check(is_inf(game.sequencer.judge(0).target), "WAIT input locked during ending")
	while int(rounds[0].attempt) < 2:
		await get_tree().process_frame
	await until(float(rounds[0].start_at) + 0.2)
	game.sequencer.on_onset(1 - game.chart.cues[0].channel, game.now(), true, 1.0)
	check(rounds[0].failed, "WAIT wrong gesture counted")
	while int(rounds[0].attempt) < 3:
		await get_tree().process_frame
	await until(float(rounds[0].start_at) + 0.2)
	game.sequencer.on_onset(game.chart.cues[0].channel, game.now(), true, 1.0)
	check(game.sequencer.run.entries.size() == 1, "WAIT retry accepts correct answer")
	check((rounds[0].player.stream as AudioStreamSynchronized).get_sync_stream_volume(BranchingPhrase.HIT) == 0.0, "WAIT retry chooses success ending")
	game.start_run(Tempo.Mode.RHYTHM)
	check(rounds.is_empty(), "restart clears old actors and attempts")
	game.stop_run()
	game.queue_free()
	await get_tree().process_frame
	print("PROBE failures: ", failures)
	get_tree().quit(0 if failures.is_empty() else 1)
