extends Node
## Состояние игрока (autoload App): профиль, прогресс, связь с сервером, каталог игр,
## запуск мини-игр. Папку профиля можно сменить аргументом запуска:
## godot … -- --profile-dir=user://demo

signal progress_changed

const DEFAULT_PROFILE_DIR := "user://profile"
const CATALOG_PATH := "res://data/minigames.json"
const LAUNCHER_SCENE := "res://debug/launcher.tscn"
const HOST_SCENE := "res://ui/minigame_host.tscn"

var store: LocalStore
var profile: PlayerProfile
var progress: Progress
var api: ApiClient
var sync: SyncQueue
var catalog: MinigameCatalog
## Режим темпа, выбранный в меню.
var preferred_mode: Tempo.Mode = Tempo.Mode.WAIT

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
	sync.enqueue(SessionPayload.single_run(profile, minigame_id, run, difficulty, changes))
	sync.flush()
	progress_changed.emit()
	return changes


func reset_progress() -> void:
	progress = Progress.new()
	store.write("progress", progress.to_dict())
	progress_changed.emit()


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


func _on_sync_flushed(sent: int, left: int) -> void:
	if sent > 0 or left > 0:
		Log.info("net", "сессии: отправлено %d, в очереди %d" % [sent, left])
