class_name Progress
extends RefCounted
## Прогресс игрока: лестница навыков (ГДД 4.4), история мини-игр, опыт мастера (ГДД 8).
## Лестница держит игрока в зоне 60–85 % успеха: выше — навык растёт, ниже — снижается.
## По истории — сравнение с прошлым разом и предложение следующего режима темпа (ГДД 4.2).

const MIN_LEVEL := 1
const MAX_LEVEL := 20
const UP_FROM := 0.85
const DOWN_BELOW := 0.6
const RECENT_RUNS := 10
## Предложить следующий режим темпа (ГДД 4.2): столько последних прохождений в режиме
## с успехом от OFFER_SCORE, в Ожидании ещё и медианная реакция не дольше OFFER_REACTION_S.
## Отказался — снова предложим через OFFER_RUNS прохождений.
const OFFER_RUNS := 3
const OFFER_SCORE := 0.85
const OFFER_REACTION_S := 1.2

## навык → {level, runs, last_unix}
var skills := {}
## мини-игра → {runs, best_score, recent: [{mode, score, rating, unix, hits, cues, false_activations,
## reaction_s?, offset_s?, hold_s?}], offer_declined_at?}
var minigames := {}
## Опыт мастера (MasterRanks) и день последнего прохождения по местному времени.
var xp := 0
var last_day := ""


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
	var day := local_day(now_unix)
	xp += MasterRanks.xp_for(run, day != last_day)
	last_day = day
	return changes


## Последнее прохождение мини-игры в режиме mode_key (Tempo.mode_key); пусто — не было.
func last_run(minigame: String, mode_key: String) -> Dictionary:
	var recent: Array = minigames.get(minigame, {}).get("recent", [])
	for i in range(recent.size() - 1, -1, -1):
		if recent[i].get("mode") == mode_key:
			return recent[i]
	return {}


## Пора предложить следующий режим темпа: из Ожидания — Ритм («Попробуем под музыку?»).
func offers_next_mode(minigame: String, mode: Tempo.Mode) -> bool:
	if mode != Tempo.Mode.WAIT:
		return false
	var entry: Dictionary = minigames.get(minigame, {})
	if entry.has("offer_declined_at") and int(entry.runs) - int(entry.offer_declined_at) < OFFER_RUNS:
		return false
	var mode_key := Tempo.mode_key(mode)
	var runs: Array = entry.get("recent", []).filter(func(run: Dictionary) -> bool: return run.get("mode") == mode_key)
	if runs.size() < OFFER_RUNS:
		return false
	for run: Dictionary in runs.slice(runs.size() - OFFER_RUNS):
		if float(run.score) < OFFER_SCORE or float(run.get("reaction_s", INF)) > OFFER_REACTION_S:
			return false
	return true


## Игрок отказался от следующего режима — не предлагать ещё OFFER_RUNS прохождений.
func decline_next_mode(minigame: String) -> void:
	if minigames.has(minigame):
		minigames[minigame]["offer_declined_at"] = int(minigames[minigame].runs)


## Дата по местному времени: первая игра дня — с прибавкой опыта.
static func local_day(unix: int) -> String:
	return Time.get_date_string_from_unix_time(unix + int(Time.get_time_zone_from_system().get("bias", 0)) * 60)


func to_dict() -> Dictionary:
	return {"skills": skills.duplicate(true), "minigames": minigames.duplicate(true), "xp": xp, "last_day": last_day}


static func from_dict(data: Dictionary) -> Progress:
	var progress := Progress.new()
	var skills_data: Variant = data.get("skills", {})
	var minigames_data: Variant = data.get("minigames", {})
	progress.skills = skills_data.duplicate(true) if skills_data is Dictionary else {}
	progress.minigames = minigames_data.duplicate(true) if minigames_data is Dictionary else {}
	progress.xp = int(data.get("xp", 0))
	progress.last_day = str(data.get("last_day", ""))
	return progress


func _record_minigame(minigame: String, run: RunResult, now_unix: int) -> void:
	var entry: Dictionary = minigames.get(minigame, {"runs": 0, "best_score": 0.0, "recent": []})
	var recent: Array = entry.recent
	var record := {
		"mode": Tempo.mode_key(run.mode),
		"score": run.score(),
		"rating": RunResult.RATING_KEYS[run.rating()],
		"unix": now_unix,
		"hits": run.count(CueResult.Grade.PERFECT) + run.count(CueResult.Grade.GOOD),
		"cues": run.entries.size(),
		"false_activations": run.false_activations,
	}
	# Медианы метрик — для сравнения с прошлым разом (RunSummary.compare_lines).
	for key: String in ["reaction_s", "hold_s"]:
		var value := run.median_metric(key)
		if not is_nan(value):
			record[key] = value
	var offset := run.median_metric("offset_s", true)
	if not is_nan(offset):
		record["offset_s"] = offset
	recent.append(record)
	while recent.size() > RECENT_RUNS:
		recent.pop_front()
	entry["runs"] = int(entry.runs) + 1
	entry["best_score"] = maxf(float(entry.best_score), run.score())
	entry["recent"] = recent
	minigames[minigame] = entry
