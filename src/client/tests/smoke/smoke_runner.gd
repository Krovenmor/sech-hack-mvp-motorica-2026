extends Node
## Прогон сцен без окна: make smoke. Тестовая комната и каждая игра каталога проходятся
## ботом в обоих режимах, а игры каталога — ещё и без ввода в Ритме и «как человек»
## по призыву: в Ожидании — жест через реакцию после начала призыва (регрессия «мёртвой зоны»),
## в Ритме — с опозданием за долей, как жмут на звук. Проверяет, что
## прохождение доходит до конца, бот получает высокий счёт, а результат записан
## в прогресс и принят MockApi. Код выхода 1 при любой проблеме.
## Профиль — во временной папке: make передаёт --profile-dir.

const GREYBOX := "res://minigames/greybox/greybox.tscn"
const CUE_LIMIT := 4
const TIMEOUT_S := 45.0
const BOT_MIN_SCORE := 0.85

var _bot := SmokeBot.new()
var _game: MiniGameBase
var _bot_enabled := true
var _reactive := false
## Не пусто — ручные уровни вместо бота (жесты в меню).
var _manual := PackedFloat32Array()
## Идёт случай калибровки: сцена и её источник, начало случая и показа итога, мс.
var _calibration: Node
var _calibration_source: CalibrationBot
var _calibration_started := 0
var _result_shown := 0
var _failures: Array[String] = []


func _ready() -> void:
	# Уровни для текущего физического тика, до опроса EmgInput (-100).
	process_physics_priority = -101
	EmgInput.set_source(_bot)
	_run_all.call_deferred()


func _physics_process(_delta: float) -> void:
	if _calibration != null:
		_calibration_source.values = _calibration_values()
	if not _manual.is_empty():
		_bot.levels = _manual
	elif _game != null and is_instance_valid(_game) and _bot_enabled:
		_bot.levels = SmokeBot.desired_levels(_game, _reactive)
	else:
		_bot.levels = PackedFloat32Array([0.0, 0.0])


func _run_all() -> void:
	for mode: Tempo.Mode in [Tempo.Mode.WAIT, Tempo.Mode.RHYTHM]:
		await _case_greybox(mode)
	for entry in App.catalog.entries:
		for mode: Tempo.Mode in [Tempo.Mode.WAIT, Tempo.Mode.RHYTHM]:
			await _case_hosted(entry, mode, true)
		for mode: Tempo.Mode in [Tempo.Mode.WAIT, Tempo.Mode.RHYTHM]:
			await _case_hosted(entry, mode, true, true)
		await _case_hosted(entry, Tempo.Mode.RHYTHM, false)
	await _case_quick_mode_switch(App.catalog.entries[0])
	await _case_dropout(App.catalog.entries[0])
	await _case_street()
	await _case_bureau()
	await _case_calibration()
	await _case_raw_source()
	print("")
	if _failures.is_empty():
		print("Прогон сцен: всё прошло")
	else:
		print("Прогон сцен: проблем %d" % _failures.size())
		for failure in _failures:
			print("  ✗ " + failure)
	var profile_dir := App.store.root
	if profile_dir != App.DEFAULT_PROFILE_DIR:
		LocalStore.remove_dir(profile_dir)
	# Дать доиграть последним звукам: выход посреди звука движок считает утечкой.
	await get_tree().create_timer(0.5).timeout
	get_tree().quit(1 if not _failures.is_empty() else 0)


func _case_greybox(mode: Tempo.Mode) -> void:
	var label := "greybox / %s / бот" % Tempo.mode_key(mode)
	var game: MiniGameBase = (load(GREYBOX) as PackedScene).instantiate()
	game.autostart = false
	game.configure(Chart.load_file(game.chart_path).derive(1.0, 1.0, CUE_LIMIT), DifficultySettings.new())
	add_child(game)
	game.start_run(mode)
	var run := await _await_run(game, true)
	_check_run(label, run, true)
	game.queue_free()
	await get_tree().process_frame


func _case_hosted(entry: MinigameEntry, mode: Tempo.Mode, bot: bool, reactive: bool = false) -> void:
	var who := ("бот на призыв" if reactive else "бот") if bot else "без ввода"
	var label := "%s / %s / %s" % [entry.id, Tempo.mode_key(mode), who]
	_reactive = reactive
	var runs_before := App.progress.runs_of(entry.id)
	var sessions_before := (App.api as MockApi).session_count(App.profile.id)
	App.prepare_launch(entry.id, mode, {"cue_limit": CUE_LIMIT})
	var host: Node = (load(App.HOST_SCENE) as PackedScene).instantiate()
	add_child(host)
	var run := await _await_run(host.get("game"), bot)
	_check_run(label, run, bot, reactive and mode == Tempo.Mode.RHYTHM)
	if run != null:
		await get_tree().process_frame
		if App.progress.runs_of(entry.id) != runs_before + 1:
			_failures.append("%s: прохождение не записано в прогресс" % label)
		if App.sync.size() != 0:
			_failures.append("%s: сессия осталась в очереди" % label)
		if (App.api as MockApi).session_count(App.profile.id) != sessions_before + 1:
			_failures.append("%s: MockApi не принял сессию" % label)
	host.queue_free()
	await get_tree().process_frame
	_check_trace_closed(label)


## Регрессия: игру удалили посреди звука или открытого окна — на отладочном таймлайне
## они тянулись бесконечно.
func _check_trace_closed(label: String) -> void:
	var open_sounds := TimelineTrace.sounds.filter(func(sound: Dictionary) -> bool: return is_inf(sound.to))
	var open_windows := TimelineTrace.windows.filter(func(window: Dictionary) -> bool: return is_inf(window.to))
	if not open_sounds.is_empty() or not open_windows.is_empty():
		_failures.append("%s: после выхода из игры на таймлайне открыто звуков %d, окон %d" % [label, open_sounds.size(), open_windows.size()])


## Итоги: «Разжать» и «Сжать» сразу после показа — новая игра в другом режиме.
## Регрессия: меню глотало жесты первые 0,7 с, и игра перезапускалась в том же режиме.
func _case_quick_mode_switch(entry: MinigameEntry) -> void:
	var label := "%s / итоги: сразу «Разжать» и «Сжать» — смена режима" % entry.id
	App.prepare_launch(entry.id, Tempo.Mode.WAIT, {"cue_limit": 1})
	var host: Node = (load(App.HOST_SCENE) as PackedScene).instantiate()
	add_child(host)
	var run := await _await_run(host.get("game"), true)
	if run == null:
		_failures.append("%s: прохождение не закончилось" % label)
	else:
		await _gesture(Emg.B)
		await _gesture(Emg.A)
		var game: MiniGameBase = host.get("game")
		if host.get("mode") != Tempo.Mode.RHYTHM or game == null or game.tempo_mode != Tempo.Mode.RHYTHM or not game.is_running():
			_failures.append("%s: режим не сменился" % label)
			print("✗ " + label)
		else:
			print("✓ " + label)
	host.queue_free()
	await get_tree().process_frame


## Обрыв связи посреди Ритма: пауза, связь вернулась — отсчёт и продолжение. Подсказки
## не сгорают (часы прохождения стоят на паузе), паузы — в событиях сигнала итога.
func _case_dropout(entry: MinigameEntry) -> void:
	var label := "%s / rhythm / обрыв связи: пауза и продолжение" % entry.id
	App.prepare_launch(entry.id, Tempo.Mode.RHYTHM, {"cue_limit": CUE_LIMIT})
	var host: Node = (load(App.HOST_SCENE) as PackedScene).instantiate()
	add_child(host)
	var game: MiniGameBase = host.get("game")
	_game = game
	_bot_enabled = true
	_reactive = false
	var deadline := Time.get_ticks_msec() + int(TIMEOUT_S * 1000.0)
	while (game.sequencer == null or game.sequencer.run.entries.is_empty()) and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_bot.muted = true
	await get_tree().create_timer(0.6).timeout
	var paused := game.is_paused()
	_bot.muted = false
	var run := await _await_run(game, true)
	var events := [] if run == null else run.signal_events.map(func(event: Dictionary) -> String: return str(event.get("event", "")))
	if paused and run != null and run.score() >= BOT_MIN_SCORE and "pause" in events and "resume" in events:
		print("✓ %s: счёт %d%%" % [label, roundi(run.score() * 100.0)])
	else:
		_failures.append("%s: пауза %s, итог %s, события %s" % [label, paused, run.score() if run != null else null, events])
		print("✗ " + label)
	host.queue_free()
	await get_tree().process_frame
	_check_trace_closed(label)


## Карта: при открытии ничего не выбрано; «Разжать» — метро, ещё раз — дом с котом, «Сжать» —
## меню, в нём «Разжать» — Ритм, «Сжать» — играть.
func _case_street() -> void:
	var label := "карта: жестами к дому с котом и в Ритм"
	var saved_mode := App.preferred_mode
	App.preferred_mode = Tempo.Mode.WAIT
	App.hub_place = ""
	var street: Node = (load(App.HUB_SCENE) as PackedScene).instantiate()
	street.set("launches", false)
	var requested := []
	street.play_requested.connect(func(id: String, mode: Tempo.Mode) -> void: requested.append([id, mode]))
	add_child(street)
	await get_tree().create_timer(0.2).timeout
	for ch in [Emg.B, Emg.B, Emg.A, Emg.B, Emg.A]:
		await _tap(ch)
	var expected := [["cat_hugging", Tempo.Mode.RHYTHM]]
	if requested != expected:
		_failures.append("%s: запрошено %s, ожидалось %s" % [label, requested, expected])
		print("✗ " + label)
	else:
		print("✓ " + label)
	street.queue_free()
	App.preferred_mode = saved_mode
	await get_tree().process_frame


## Бюро: «Сжать» — мастерская; «Разжать», «Сжать» — карточка мастера, в ней «Сжать» — назад;
## «Разжать», «Сжать» — на карту.
func _case_bureau() -> void:
	var label := "Бюро: жестами в мастерскую, карточку мастера и на карту"
	var bureau: Node = (load(App.BUREAU_SCENE) as PackedScene).instantiate()
	bureau.set("launches", false)
	var requested := []
	bureau.scene_requested.connect(func(path: String) -> void: requested.append(path))
	add_child(bureau)
	await get_tree().create_timer(0.2).timeout
	for ch in [Emg.A, Emg.B, Emg.A]:
		await _tap(ch)
	var card_shown: bool = (bureau.get("_card_view") as Control).visible
	for ch in [Emg.A, Emg.B, Emg.A]:
		await _tap(ch)
	var expected := [App.CALIBRATION_SCENE, App.HUB_SCENE]
	if requested != expected or not card_shown:
		_failures.append("%s: запрошено %s, ожидалось %s; карточка %s" % [label, requested, expected, "открылась" if card_shown else "не открылась"])
		print("✗ " + label)
	else:
		print("✓ " + label)
	bureau.queue_free()
	await get_tree().process_frame


## Проверка сигнала заданиями, быстрая калибровка по шагам, «На карту» — калибровка
## сохранена и применена.
func _case_calibration() -> void:
	var label := "калибровка: проверка сигнала → быстрая калибровка → итог"
	var source := CalibrationBot.new()
	# Прошлая калибровка есть — калибровка быстрая.
	App.calibrations[source.get_key()] = EmgCalibration.uniform(CalibrationBot.REST, 0.004, 0.8).to_dict()
	EmgInput.set_source(source)
	var scene: Node = (load(App.CALIBRATION_SCENE) as PackedScene).instantiate()
	scene.set("leaves", false)
	var results := []
	scene.done.connect(func(calibration: EmgCalibration) -> void: results.append(calibration))
	_calibration_source = source
	_calibration_started = Time.get_ticks_msec()
	_result_shown = 0
	_calibration = scene
	add_child(scene)
	var deadline := Time.get_ticks_msec() + 60000
	while results.is_empty() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_calibration = null
	var saved := App.calibration_for(source)
	EmgInput.set_source(_bot)
	var ok := results.size() == 1 and results[0] != null and saved != null \
		and absf(saved.mvc[Emg.A] - CalibrationBot.SQUEEZE) < 0.02 and absf(saved.mvc[Emg.B] - CalibrationBot.OPEN) < 0.02
	if ok:
		print("✓ " + label)
	else:
		_failures.append("%s: итог %s, сохранено %s" % [label, results, saved.to_dict() if saved != null else null])
		print("✗ " + label)
	scene.queue_free()
	await get_tree().process_frame


## Сырой сигнал в реальном времени: пачки отсчётов → фильтры и огибающая → жесты. Демо-сценарий
## сырой синтетики: за 3,5 с — тап A, тап B и удержание A, связь не рвётся.
func _case_raw_source() -> void:
	var label := "сырой сигнал 2 кГц: фильтры → огибающая → жесты"
	EmgInput.set_source(SyntheticEmgSource.demo_raw())
	var onsets: Array[int] = []
	var on_onset := func(ch: int, _t: int, _clean: bool, _selectivity: float) -> void: onsets.append(ch)
	EmgInput.onset.connect(on_onset)
	var dropped := [false]
	var on_connection := func(connected: bool) -> void: dropped[0] = dropped[0] or not connected
	EmgInput.quality.connection_changed.connect(on_connection)
	await get_tree().create_timer(3.5).timeout
	EmgInput.onset.disconnect(on_onset)
	EmgInput.quality.connection_changed.disconnect(on_connection)
	EmgInput.set_source(_bot)
	var expected: Array[int] = [Emg.A, Emg.B, Emg.A]
	if onsets == expected and not dropped[0]:
		print("✓ " + label)
	else:
		_failures.append("%s: жесты %s, обрыв %s" % [label, onsets, dropped[0]])
		print("✗ " + label)


## Что «делает рукой» бот калибровки: задания проверки по времени, сжатия на шагах
## калибровки, в итоге — «Сжать», чтобы выбрать «На карту».
func _calibration_values() -> PackedFloat32Array:
	var out := PackedFloat32Array([CalibrationBot.REST, CalibrationBot.REST])
	var now := Time.get_ticks_msec()
	match int(_calibration.get("phase")):
		0:  # проверка: сжать, разжать, расслабить
			var t := (now - _calibration_started) / 1000.0
			if t >= 0.3 and t < 0.6:
				out[Emg.A] = CalibrationBot.SQUEEZE
			elif t >= 0.9 and t < 1.2:
				out[Emg.B] = CalibrationBot.OPEN
		1:
			var flow: CalibrationFlow = _calibration.get("flow")
			var step := flow.step()
			if step.kind == CalibrationFlow.Kind.HOLD:
				out[step.ch] = CalibrationBot.SQUEEZE if step.ch == Emg.A else CalibrationBot.OPEN
		_:
			if _result_shown == 0:
				_result_shown = now
			var t := (now - _result_shown) / 1000.0
			if t >= 0.3 and t < 0.6:
				out[Emg.A] = CalibrationBot.SQUEEZE
	return out


## Отдельный жест: нажать и отпустить — следующий жест того же канала тоже засчитается.
func _tap(ch: int) -> void:
	await _gesture(ch)
	_manual = PackedFloat32Array([0.0, 0.0])
	await get_tree().create_timer(0.2).timeout
	_manual = PackedFloat32Array()


func _gesture(ch: int) -> void:
	_manual = PackedFloat32Array([0.0, 0.0])
	_manual[ch] = SmokeBot.PRESS
	await get_tree().create_timer(0.2).timeout
	_manual[ch] = 0.0
	await get_tree().create_timer(0.15).timeout
	_manual = PackedFloat32Array()


func _await_run(game: MiniGameBase, bot: bool) -> RunResult:
	if game == null:
		return null
	_game = game
	_bot_enabled = bot
	var deadline := Time.get_ticks_msec() + int(TIMEOUT_S * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if game.sequencer != null and game.sequencer.is_finished() and not game.is_outro_playing():
			_game = null
			return game.sequencer.run
		await get_tree().process_frame
	_game = null
	return null


## late — бот жмёт позже доли: «Отлично» не обязательно, но ни одного промаха.
func _check_run(label: String, run: RunResult, bot: bool, late: bool = false) -> void:
	if run == null:
		_failures.append("%s: прохождение не закончилось за %d с" % [label, TIMEOUT_S])
		print("✗ " + label)
		return
	var misses := run.count(CueResult.Grade.MISS)
	var ok := not bot or (misses == 0 if late else run.score() >= BOT_MIN_SCORE)
	print("%s %s: %s, счёт %d%%, лишних жестов %d" % [
		"✓" if ok else "✗",
		label, RunResult.rating_label(run.rating()), roundi(run.score() * 100.0), run.false_activations,
	])
	if ok:
		return
	if late:
		_failures.append("%s: промахов %d внутри позднего окна" % [label, misses])
	else:
		_failures.append("%s: бот набрал %d%% — судьи или сцена работают не так" % [label, roundi(run.score() * 100.0)])
