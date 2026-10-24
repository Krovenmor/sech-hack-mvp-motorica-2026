class_name Progress
extends RefCounted
## Прогресс игрока: лестница навыков (ГДД 4.4) и история мини-игр.
## Лестница держит игрока в зоне 60–85 % успеха: выше — навык растёт, ниже — снижается.

const MIN_LEVEL := 1
const MAX_LEVEL := 20
const UP_FROM := 0.85
const DOWN_BELOW := 0.6
const RECENT_RUNS := 10

## навык → {level, runs, last_unix}
var skills := {}
## мини-игра → {runs, best_score, recent: [{mode, score, rating, unix}]}
var minigames := {}


func level(skill: String) -> int:
	var entry: Dictionary = skills.get(skill, {})
	return int(entry.get("level", MIN_LEVEL))


func runs_of(minigame: String) -> int:
	var entry: Dictionary = minigames.get(minigame, {})
	return int(entry.get("runs", 0))


## Шаг лестницы по счёту прохождения: +1, 0 или −1.
static func step_for(score: float) -> int:
	if score >= UP_FROM:
		return 1
	if score < DOWN_BELOW:
		return -1
	return 0


## Двигает натренированные навыки по лестнице. Возвращает [{skill, before, after}].
func apply_run(minigame: String, run: RunResult, trained: Array[String], now_unix: int) -> Array[Dictionary]:
	var step := step_for(run.score())
	var changes: Array[Dictionary] = []
	for skill in trained:
		if not Skills.is_known(skill):
			continue
		var entry: Dictionary = skills.get(skill, {"level": MIN_LEVEL, "runs": 0})
		var before := int(entry.level)
		var after := clampi(before + step, MIN_LEVEL, MAX_LEVEL)
		skills[skill] = {"level": after, "runs": int(entry.runs) + 1, "last_unix": now_unix}
		changes.append({"skill": skill, "before": before, "after": after})
	_record_minigame(minigame, run, now_unix)
	return changes


func to_dict() -> Dictionary:
	return {"skills": skills.duplicate(true), "minigames": minigames.duplicate(true)}


static func from_dict(data: Dictionary) -> Progress:
	var progress := Progress.new()
	var skills_data: Variant = data.get("skills", {})
	var minigames_data: Variant = data.get("minigames", {})
	progress.skills = skills_data.duplicate(true) if skills_data is Dictionary else {}
	progress.minigames = minigames_data.duplicate(true) if minigames_data is Dictionary else {}
	return progress


func _record_minigame(minigame: String, run: RunResult, now_unix: int) -> void:
	var entry: Dictionary = minigames.get(minigame, {"runs": 0, "best_score": 0.0, "recent": []})
	var recent: Array = entry.recent
	recent.append({
		"mode": Tempo.mode_key(run.mode),
		"score": run.score(),
		"rating": RunResult.RATING_KEYS[run.rating()],
		"unix": now_unix,
	})
	while recent.size() > RECENT_RUNS:
		recent.pop_front()
	minigames[minigame] = {
		"runs": int(entry.runs) + 1,
		"best_score": maxf(float(entry.best_score), run.score()),
		"recent": recent,
	}
