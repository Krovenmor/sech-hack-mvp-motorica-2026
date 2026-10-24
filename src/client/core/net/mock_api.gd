class_name MockApi
extends ApiClient
## Заглушка сервера: те же контракты, что у будущего HttpApi (ГДД 14.4), данные — JSON
## в папке. Отвечает сразу. offline = true имитирует недоступный сервер.

var store: LocalStore
var offline := false


func _init(root: String) -> void:
	store = LocalStore.new(root)


func put_patient(patient_id: String, profile: Dictionary, done: Callable) -> void:
	if _unreachable(done):
		return
	store.write("patients/" + patient_id, profile)
	done.call(ApiResponse.success(profile))


func post_calibration(patient_id: String, calibration: Dictionary, done: Callable) -> void:
	if _unreachable(done):
		return
	var key := "calibrations/" + patient_id
	var history: Array = store.read(key, [])
	history.append(calibration)
	store.write(key, history)
	done.call(ApiResponse.success(null, 201))


func get_plan_config(patient_id: String, done: Callable) -> void:
	if _unreachable(done):
		return
	done.call(ApiResponse.success(store.read("plan_config/" + patient_id, {})))


func post_session(patient_id: String, session: Dictionary, done: Callable) -> void:
	if _unreachable(done):
		return
	var session_id := str(session.get("session_id", ""))
	if session_id == "" or not (session.get("runs") is Array):
		done.call(ApiResponse.failure("нужны session_id и runs", 400))
		return
	var key := "sessions/%s/%s" % [patient_id, session_id]
	if store.has(key):
		done.call(ApiResponse.success({"duplicate": true}))
		return
	store.write(key, session)
	_update_progress(patient_id, session)
	done.call(ApiResponse.success({"stored": true}, 201))


func get_progress(patient_id: String, done: Callable) -> void:
	if _unreachable(done):
		return
	done.call(ApiResponse.success(store.read("progress/" + patient_id, {"skills": {}, "sessions": 0})))


func get_manifest(done: Callable) -> void:
	if _unreachable(done):
		return
	done.call(ApiResponse.success({"packs": []}))


## Сколько сессий пациента принято (для прогона сцен и тестов).
func session_count(patient_id: String) -> int:
	return store.list("sessions/" + patient_id).size()


func _update_progress(patient_id: String, session: Dictionary) -> void:
	var key := "progress/" + patient_id
	var progress: Dictionary = store.read(key, {"skills": {}, "sessions": 0})
	var skills: Dictionary = progress.get("skills", {})
	for run: Dictionary in session.runs:
		for change: Dictionary in run.get("skill_changes", []):
			skills[change.skill] = change.after
	progress.skills = skills
	progress.sessions = int(progress.get("sessions", 0)) + 1
	progress.last_session_unix = session.get("finished_unix", 0)
	store.write(key, progress)


func _unreachable(done: Callable) -> bool:
	if offline:
		done.call(ApiResponse.failure("сервер недоступен"))
	return offline
