extends TestCase

var responses: Array[ApiResponse] = []


func _collect(response: ApiResponse) -> void:
	responses.append(response)


func _session(session_id: String, changes: Array = []) -> Dictionary:
	return {"session_id": session_id, "patient_id": "p1", "finished_unix": 10, "runs": [{"skill_changes": changes}]}


func test_local_store() -> void:
	var store := LocalStore.new(temp_dir())
	assert_eq(store.read("missing", {"x": 1}), {"x": 1}, "нет файла — запасное значение")
	assert_true(store.write("sessions/a", {"n": 1}), "запись с подпапкой")
	assert_true(store.has("sessions/a"))
	assert_eq(store.read("sessions/a").get("n"), 1.0)
	store.write("sessions/b", [1, 2])
	var keys := store.list("sessions")
	keys.sort()
	assert_items(Array(keys), ["sessions/a", "sessions/b"])


func test_mock_api_sessions_are_idempotent() -> void:
	var api := MockApi.new(temp_dir())
	api.post_session("p1", _session("s1", [{"skill": "hold", "before": 1, "after": 2}]), _collect)
	api.post_session("p1", _session("s1"), _collect)
	api.post_session("p1", {"runs": []}, _collect)
	assert_eq(responses.size(), 3, "ответ приходит сразу")
	assert_eq(responses[0].status, 201)
	assert_eq(responses[1].data.get("duplicate"), true, "повтор той же сессии не дублируется")
	assert_eq(responses[2].status, 400, "без session_id — ошибка")
	assert_eq(api.session_count("p1"), 1)
	responses.clear()
	api.get_progress("p1", _collect)
	assert_eq(responses[0].data.skills.get("hold"), 2.0, "прогресс сервера по изменениям навыков")
	assert_eq(responses[0].data.get("sessions"), 1.0)


func test_mock_api_offline() -> void:
	var api := MockApi.new(temp_dir())
	api.offline = true
	api.post_session("p1", _session("s1"), _collect)
	assert_true(not responses[0].ok)
	assert_eq(responses[0].status, 0, "сервер недоступен — статус 0")
	assert_eq(api.session_count("p1"), 0)


func test_sync_queue_survives_offline() -> void:
	var dir := temp_dir()
	var store := LocalStore.new(dir)
	var api := MockApi.new(dir.path_join("server"))
	api.offline = true
	var queue := SyncQueue.new(store, api)
	queue.enqueue(_session("s1"))
	queue.enqueue(_session("s2"))
	queue.flush()
	assert_eq(queue.size(), 2, "без сети сессии остаются в очереди")
	var reloaded := SyncQueue.new(store, api)
	assert_eq(reloaded.size(), 2, "очередь сохранена на диск")
	api.offline = false
	var flushed := []
	reloaded.flushed.connect(func(sent: int, left: int) -> void: flushed.append([sent, left]))
	reloaded.flush()
	assert_eq(reloaded.size(), 0, "появилась сеть — очередь ушла")
	assert_eq(api.session_count("p1"), 2)
	assert_eq(flushed, [[2, 0]])
	assert_eq(SyncQueue.new(store, api).size(), 0, "пустая очередь тоже сохранена")


func test_session_payload() -> void:
	var profile := PlayerProfile.create(1)
	var run := TestRuns.make([CueResult.Grade.PERFECT, CueResult.Grade.MISS], Tempo.Mode.WAIT)
	run.started_unix = 1000
	run.duration_s = 61.6
	var difficulty := DifficultySettings.new()
	difficulty.level = 3
	var payload := SessionPayload.single_run(profile, "high_five", run, difficulty, [{"skill": "isolation", "before": 3, "after": 2}])
	assert_eq(payload.patient_id, profile.id)
	assert_eq(payload.kind, SessionPayload.KIND_FREE_PLAY)
	assert_eq(payload.finished_unix, 1062)
	assert_eq(payload.session_id.length(), 36, "session_id — UUID")
	var entry: Dictionary = payload.runs[0]
	assert_eq(entry.minigame, "high_five")
	assert_eq(entry.mode, "wait")
	assert_eq(entry.rating, "try_again")
	assert_eq(entry.skill_level, 3)
	assert_eq(entry.cues.size(), 2)
	assert_eq(entry.skill_changes[0].after, 2)
	var parsed: Variant = JSON.parse_string(JSON.stringify(payload))
	assert_true(parsed is Dictionary, "payload сериализуется в JSON")
