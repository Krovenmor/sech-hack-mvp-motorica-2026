extends Node
## Запускает мини-игру из каталога (App.launch): сложность по уровню навыка, прохождение,
## запись результата, экран итогов. Esc — назад в меню, прохождение не сохраняется.
## На этапе 4 на нём же будут собраны «Заказы дня».

signal outcome_shown(run: RunResult, changes: Array[Dictionary])

var entry: MinigameEntry
var mode: Tempo.Mode = Tempo.Mode.WAIT
## Параметры сложности поверх кривой (прогон сцен, отладка).
var overrides := {}
var game: MiniGameBase
var difficulty: DifficultySettings

var _results: ResultsScreen
var _reviews: Reviews
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	var launch := App.take_launch()
	entry = App.catalog.find(str(launch.get("minigame", "")))
	if entry == null:
		Log.error("app", "нет мини-игры «%s» в каталоге" % launch.get("minigame", ""))
		_to_menu.call_deferred()
		return
	mode = launch.get("mode", App.preferred_mode)
	overrides = launch.get("overrides", {})
	_reviews = Reviews.load_file(entry.reviews_path)
	_results = ResultsScreen.new()
	add_child(_results)
	_results.action.connect(_on_action)
	_start()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE:
		_to_menu()


func _start() -> void:
	_results.hide_screen()
	if game != null:
		game.queue_free()
		game = null
	var curve := DifficultyCurve.load_file(entry.curve_path)
	if not curve.is_valid():
		Log.error("app", "кривая %s: %s" % [entry.curve_path, "; ".join(PackedStringArray(curve.errors))])
	difficulty = curve.settings_for(App.progress.level(curve.skill))
	for key: String in overrides:
		difficulty.set_param(key, overrides[key])
	var chart_id := difficulty.chart_id if difficulty.chart_id != "" else entry.default_chart
	var chart := Chart.load_file(Chart.path_for(chart_id)).derive(difficulty.bpm_scale, difficulty.hold_scale, difficulty.cue_limit)
	if not chart.is_valid():
		Log.error("app", "чарт %s: %s" % [chart_id, "; ".join(PackedStringArray(chart.errors))])
		return
	game = (load(entry.scene_path) as PackedScene).instantiate()
	game.autostart = false
	game.configure(chart, difficulty)
	add_child(game)
	game.run_finished.connect(_on_run_finished)
	game.start_run(mode)


func _on_run_finished(run: RunResult) -> void:
	var changes := App.record_run(entry.id, run, difficulty, game.chart.skills)
	_results.show_outcome(entry.title, run, changes, _reviews.pick(run, _rng))
	outcome_shown.emit(run, changes)


func _on_action(id: StringName) -> void:
	match id:
		&"retry":
			_start()
		&"switch_mode":
			mode = Tempo.other(mode)
			App.preferred_mode = mode
			_start()
		&"menu":
			_to_menu()


func _to_menu() -> void:
	get_tree().change_scene_to_file(App.LAUNCHER_SCENE)
