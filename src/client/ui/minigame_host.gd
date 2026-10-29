extends Node
## Запускает мини-игру из каталога (App.launch): сложность по уровню навыка, прохождение,
## запись результата, экран итогов. Esc — назад на карту, прохождение не сохраняется.
## Следит за сигналом: индикатор качества в углу, при обрыве связи — пауза, а когда связь
## вернулась — обратный отсчёт и продолжение (ГДД 3.5).

signal outcome_shown(run: RunResult, changes: Array[Dictionary])

## Связь вернулась — продолжаем через столько секунд: успеть положить руку как надо.
const RESUME_COUNTDOWN_S := 3.0

var entry: MinigameEntry
var mode: Tempo.Mode = Tempo.Mode.WAIT
## Параметры сложности поверх кривой (прогон сцен, отладка).
var overrides := {}
var game: MiniGameBase
var difficulty: DifficultySettings

var _results: ResultsScreen
var _reviews: Reviews
## На итогах предложили следующий режим: выбор другого пункта — отказ.
var _offered := false
var _rng := RandomNumberGenerator.new()
var _pause_box: Control
var _pause_text: Label
## Когда продолжить после паузы (секунды Time.get_ticks_usec); INF — ждём связь.
var _resume_at := INF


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
	_build_signal_ui()
	EmgInput.quality.connection_changed.connect(_on_connection_changed)
	_start()


func _process(_delta: float) -> void:
	if is_inf(_resume_at) or game == null:
		return
	var left := _resume_at - Time.get_ticks_usec() / 1e6
	if left > 0.0:
		_pause_text.text = "Связь есть! Продолжаем через %d…" % ceili(left)
		return
	_resume_at = INF
	_pause_box.hide()
	game.resume()


func _on_connection_changed(connected: bool) -> void:
	if game == null:
		return
	if not connected:
		_resume_at = INF
		game.pause(&"dropout")
		if game.is_paused():
			_pause_text.text = "Нет связи с датчиками — проверь подключение. Игра подождёт."
			_pause_box.show()
	elif game.is_paused():
		_resume_at = Time.get_ticks_usec() / 1e6 + RESUME_COUNTDOWN_S


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE:
		_to_menu()


func _start() -> void:
	_results.hide_screen()
	_pause_box.hide()
	_resume_at = INF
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
	var previous := App.progress.last_run(entry.id, Tempo.mode_key(run.mode))
	var xp_before := App.progress.xp
	var changes := App.record_run(entry.id, run, difficulty, game.chart.skills)
	_offered = App.progress.offers_next_mode(entry.id, run.mode)
	# Прохождение уже записано; итог — когда сцена доиграет (персонаж ушёл).
	if game.is_outro_playing():
		await game.outro_finished
	_results.show_outcome(entry.title, run, changes, _reviews.pick(run, _rng),
		RunSummary.compare_lines(run, previous), MasterRanks.award_lines(xp_before, App.progress.xp), _offered)
	outcome_shown.emit(run, changes)


func _on_action(id: StringName) -> void:
	if _offered and id != &"switch_mode":
		App.progress.decline_next_mode(entry.id)
		App.save_progress()
		Log.info("app", "%s: остаёмся в %s" % [entry.title, Tempo.mode_name(mode)])
	_offered = false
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
	get_tree().change_scene_to_file(App.HUB_SCENE)


func _build_signal_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var indicator := SignalIndicator.new()
	indicator.position = Vector2(24, 1080 - 64 - 24)
	layer.add_child(indicator)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(900, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color.WHITE
	style.set_corner_radius_all(28)
	style.set_content_margin_all(40)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)
	var title := Label.new()
	title.text = "Пауза"
	title.add_theme_font_size_override("font_size", 56)
	title.add_theme_color_override("font_color", Color("1d1f24"))
	box.add_child(title)
	_pause_text = Label.new()
	_pause_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pause_text.add_theme_font_size_override("font_size", 30)
	_pause_text.add_theme_color_override("font_color", Color("1d1f24"))
	box.add_child(_pause_text)
	var hint := Label.new()
	hint.text = "Esc — выйти на карту"
	hint.add_theme_font_size_override("font_size", 22)
	hint.add_theme_color_override("font_color", Color("5c6370"))
	box.add_child(hint)
	_pause_box = center
	_pause_box.hide()
