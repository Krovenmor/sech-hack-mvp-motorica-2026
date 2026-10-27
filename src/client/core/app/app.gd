extends Node
## Состояние игрока (autoload App): профиль, прогресс, калибровки источников ЭМГ, связь
## с сервером, каталог игр, запуск мини-игр. Папку профиля можно сменить аргументом запуска:
## godot … -- --profile-dir=user://demo

signal progress_changed

const DEFAULT_PROFILE_DIR := "user://profile"
const CATALOG_PATH := "res://data/minigames.json"
## Главный экран — карта города, здания — мини-игры; меню разработчика — с карты по F12.
const HUB_SCENE := "res://ui/street/city_hub.tscn"
const LAUNCHER_SCENE := "res://debug/launcher.tscn"
const HOST_SCENE := "res://ui/minigame_host.tscn"
## Точка входа: проверка сигнала и калибровка с Варежкой, потом карта города. Опытному
## с готовой калибровкой — сразу карта (checks_on_launch).
const CALIBRATION_SCENE := "res://ui/calibration/calibration.tscn"
## Бюро: мастерская Варежки и карточка мастера — значок на карте.
const BUREAU_SCENE := "res://ui/bureau/bureau_office.tscn"

var store: LocalStore
var profile: PlayerProfile
var progress: Progress
var api: ApiClient
var sync: SyncQueue
var catalog: MinigameCatalog
## Режим темпа, выбранный в меню.
var preferred_mode: Tempo.Mode = Tempo.Mode.WAIT
## Какое место карты было выбрано — к нему игрок вернётся после игры.
var hub_place := ""
## Куда вернуться из калибровки: при запуске — на карту, из мастерской — в Бюро.
## Калибровка, уходя, сбрасывает обратно на карту.
var calibration_back := HUB_SCENE
## Калибровки по ключу источника (EmgSource.get_key): {калибровка…, measured_unix}.
var calibrations := {}

var _launch := {}


func _ready() -> void:
	var profile_dir := _user_arg("profile-dir", DEFAULT_PROFILE_DIR)
	store = LocalStore.new(profile_dir)
	var saved: Variant = store.read("profile", {})
	if saved is Dictionary and not saved.is_empty():
		profile = PlayerProfile.from_dict(saved)
	else:
		profile = PlayerProfile.create(_now())
		store.write("profile", profile.to_dict())
	var progress_data: Variant = store.read("progress", {})
	progress = Progress.from_dict(progress_data if progress_data is Dictionary else {})
	var calibration_data: Variant = store.read("calibration", {})
	calibrations = calibration_data if calibration_data is Dictionary else {}
	EmgInput.source_changed.connect(_apply_calibration)
	_apply_calibration(EmgInput.source)
	api = MockApi.new(profile_dir.path_join("mock_server"))
	sync = SyncQueue.new(store, api)
	sync.flushed.connect(_on_sync_flushed)
	Log.info("app", "%s %s, профиль %s, игрок %s, журнал %s" % [
		ProjectSettings.get_setting("application/config/name"), ProjectSettings.get_setting("application/config/version", ""),
		profile_dir, profile.id, Log.LEVEL_NAMES[Log.level],
	])
	api.put_patient(profile.id, profile.to_dict(), _ignore_response)
	sync.flush()
	catalog = MinigameCatalog.load_file(CATALOG_PATH)
	if not catalog.is_valid():
		Log.error("app", "каталог мини-игр: %s" % "; ".join(PackedStringArray(catalog.errors)))


## Итог прохождения: лестница навыков, сохранение, отправка сессии.
## Возвращает изменения навыков [{skill, before, after}].
func record_run(minigame_id: String, run: RunResult, difficulty: DifficultySettings, trained: Array[String]) -> Array[Dictionary]:
	var changes := progress.apply_run(minigame_id, run, trained, _now())
	store.write("progress", progress.to_dict())
	sync.enqueue(SessionPayload.single_run(profile, minigame_id, run, difficulty, changes, calibration_snapshot()))
	sync.flush()
	progress_changed.emit()
	return changes


## Сохранённая калибровка источника; null — источник ещё не калибровали.
func calibration_for(source: EmgSource) -> EmgCalibration:
	var saved := _saved_calibration(source)
	return EmgCalibration.from_dict(saved) if not saved.is_empty() else null


## Какую калибровку проходить источнику: первичную, если её нет или пора плановой, иначе быструю.
func calibration_need(source: EmgSource) -> CalibrationFlow.Need:
	return CalibrationFlow.need(_saved_calibration(source), _now())


## Проверять сигнал и калибровать при запуске (ГДД 3.3): новичкам — да, опытным — только без
## калибровки или когда пора плановой. Источнику с нормализованным сигналом калибровка не нужна,
## но новичку проверка сигнала всё равно полезна.
func checks_on_launch() -> bool:
	if not EmgInput.needs_calibration():
		return profile.calibrates_before_play()
	return CalibrationFlow.need_on_launch(profile.calibrates_before_play(), _saved_calibration(EmgInput.source), _now()) != CalibrationFlow.Need.NONE


## Идёт запуск игры: первая сцена готовится, а кадров ещё не было. Мастерская Варежки
## открывает ту же сцену калибровки, но уже потом.
func is_starting() -> bool:
	return Engine.get_process_frames() == 0


func set_stage(stage: String) -> void:
	profile.stage = stage
	save_profile()
	Log.info("app", "стадия: %s" % PlayerProfile.STAGES[stage])


## Профиль изменился: сохранить и отправить на сервер.
func save_profile() -> void:
	store.write("profile", profile.to_dict())
	api.put_patient(profile.id, profile.to_dict(), _ignore_response)


## Новая калибровка текущего источника: сохранить и сразу применить.
func save_calibration(calibration: EmgCalibration) -> void:
	var entry := calibration.to_dict()
	entry["measured_unix"] = _now()
	calibrations[EmgInput.source.get_key()] = entry
	store.write("calibration", calibrations)
	EmgInput.set_calibration(calibration)
	Log.info("emg", "калибровка «%s»: покой %s, MVC %s, наводка %s" % [
		EmgInput.source.get_display_name(), _round_pair(calibration.rest_mean), _round_pair(calibration.mvc), _round_pair(calibration.crosstalk),
	])


## Калибровка текущего источника для сессии — тренды силы и шума покоя у специалиста (ГДД 4.6).
func calibration_snapshot() -> Dictionary:
	var saved: Variant = calibrations.get(EmgInput.source.get_key())
	if not (saved is Dictionary):
		return {}
	var snapshot: Dictionary = saved.duplicate()
	snapshot["source"] = EmgInput.source.get_key()
	return snapshot


func save_progress() -> void:
	store.write("progress", progress.to_dict())
	progress_changed.emit()


func reset_progress() -> void:
	progress = Progress.new()
	save_progress()


## Запустить мини-игру через MinigameHost. overrides — параметры сложности поверх
## кривой (например, cue_limit для прогона сцен).
func launch(minigame_id: String, mode: Tempo.Mode, overrides: Dictionary = {}) -> void:
	prepare_launch(minigame_id, mode, overrides)
	get_tree().change_scene_to_file(HOST_SCENE)


func prepare_launch(minigame_id: String, mode: Tempo.Mode, overrides: Dictionary = {}) -> void:
	_launch = {"minigame": minigame_id, "mode": mode, "overrides": overrides}


## Параметры запуска для MinigameHost; после чтения сбрасываются.
func take_launch() -> Dictionary:
	var launch_data := _launch
	_launch = {}
	return launch_data


static func _user_arg(arg_name: String, fallback: String) -> String:
	var prefix := "--%s=" % arg_name
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix)
	return fallback


static func _now() -> int:
	return int(Time.get_unix_time_from_system())


func _ignore_response(_response: ApiResponse) -> void:
	pass


func _saved_calibration(source: EmgSource) -> Dictionary:
	var saved: Variant = calibrations.get(source.get_key())
	return saved if saved is Dictionary else {}


func _apply_calibration(source: EmgSource) -> void:
	var saved := calibration_for(source)
	if saved != null:
		EmgInput.set_calibration(saved)


static func _round_pair(values: PackedFloat32Array) -> String:
	return "%.3f / %.3f" % [values[0], values[1]]


func _on_sync_flushed(sent: int, left: int) -> void:
	if sent > 0 or left > 0:
		Log.info("net", "сессии: отправлено %d, в очереди %d" % [sent, left])
