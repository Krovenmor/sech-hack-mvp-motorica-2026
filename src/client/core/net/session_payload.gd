class_name SessionPayload
extends RefCounted
## Тело POST /v1/patients/{id}/sessions (ГДД 14.4). Свободная игра — сессия из одного
## прохождения; «Заказы дня» (этап 4) соберут в сессию несколько.

const KIND_FREE_PLAY := "free_play"


## calibration — калибровка источника на момент сессии (App.calibration_snapshot), может быть пусто.
static func single_run(profile: PlayerProfile, minigame_id: String, run: RunResult, difficulty: DifficultySettings, skill_changes: Array, calibration: Dictionary = {}) -> Dictionary:
	return {
		"session_id": PlayerProfile.new_uuid(),
		"patient_id": profile.id,
		"kind": KIND_FREE_PLAY,
		"client_version": str(ProjectSettings.get_setting("application/config/version", "")),
		"started_unix": run.started_unix,
		"finished_unix": run.started_unix + roundi(run.duration_s),
		"runs": [run_entry(minigame_id, run, difficulty, skill_changes)],
		"calibration": calibration,
	}


static func run_entry(minigame_id: String, run: RunResult, difficulty: DifficultySettings, skill_changes: Array) -> Dictionary:
	var entry := run.to_dict()
	entry["minigame"] = minigame_id
	entry["skill_level"] = difficulty.level
	entry["difficulty"] = difficulty.to_dict()
	entry["skill_changes"] = skill_changes
	return entry
