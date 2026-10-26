class_name RunResult
extends RefCounted
## Итог прохождения: оценки подсказок, ошибки, сводные метрики (ГДД 5.4).

enum Rating { TRY_AGAIN, OK, SUPERB, PERFECT }

const RATING_LABELS := ["Ещё разок?", "Норм", "Супер", "Идеально"]
const RATING_KEYS := ["try_again", "ok", "superb", "perfect"]
## Вклад «Хорошо» в счёт относительно «Отлично».
const GOOD_WEIGHT := 0.6
const OK_FROM := 0.6
const SUPERB_FROM := 0.85

var chart_id: String
var minigame: String
var mode: Tempo.Mode
## {index, gesture, channel, result: CueResult} по порядку подсказок.
var entries: Array[Dictionary] = []
## Чистые жесты вне подсказок: фальстарты и срабатывания в покое.
var false_activations := 0
## Отменённые подсказки: не судились и в счёт не входят.
var skipped := 0
## Страховка снижала порог: [{t, channel, threshold}] (ГДД 4.4).
var assists: Array[Dictionary] = []
## События сигнала за прохождение (ГДД 3.5): проблемы качества по каналам, паузы при обрыве.
var signal_events: Array[Dictionary] = []
var started_unix := 0
var duration_s := 0.0


func _init(p_chart_id: String = "", p_minigame: String = "", p_mode: Tempo.Mode = Tempo.Mode.WAIT) -> void:
	chart_id = p_chart_id
	minigame = p_minigame
	mode = p_mode


func add(index: int, cue: Cue, result: CueResult) -> void:
	entries.append({"index": index, "gesture": cue.gesture, "channel": cue.channel, "result": result})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.index < b.index)


func count(grade: CueResult.Grade) -> int:
	var n := 0
	for entry in entries:
		if (entry.result as CueResult).grade == grade:
			n += 1
	return n


## (Отлично + 0.6 · Хорошо) / число подсказок.
func score() -> float:
	if entries.is_empty():
		return 0.0
	return (count(CueResult.Grade.PERFECT) + GOOD_WEIGHT * count(CueResult.Grade.GOOD)) / entries.size()


func rating() -> Rating:
	if not entries.is_empty() and count(CueResult.Grade.PERFECT) == entries.size():
		return Rating.PERFECT
	var value := score()
	if value >= SUPERB_FROM:
		return Rating.SUPERB
	if value >= OK_FROM:
		return Rating.OK
	return Rating.TRY_AGAIN


static func rating_label(value: Rating) -> String:
	return RATING_LABELS[value]


func error_counts() -> Dictionary:
	var counts := {}
	for entry in entries:
		var error: StringName = (entry.result as CueResult).error
		if error != &"":
			counts[error] = counts.get(error, 0) + 1
	return counts


## Медиана метрики по подсказкам, где она есть; NAN, если нигде нет.
## absolute — медиана модулей (точность без знака «рано / поздно»).
func median_metric(key: String, absolute: bool = false) -> float:
	var values: Array[float] = []
	for entry in entries:
		var metrics: Dictionary = (entry.result as CueResult).metrics
		if metrics.has(key):
			var value := float(metrics[key])
			values.append(absf(value) if absolute else value)
	if values.is_empty():
		return NAN
	values.sort()
	@warning_ignore("integer_division")
	var mid := values.size() / 2
	if values.size() % 2 == 1:
		return values[mid]
	return (values[mid - 1] + values[mid]) / 2.0


func to_dict() -> Dictionary:
	var cues := []
	for entry in entries:
		var row: Dictionary = (entry.result as CueResult).to_dict()
		row["index"] = entry.index
		row["gesture"] = entry.gesture
		row["channel"] = entry.channel
		cues.append(row)
	return {
		"chart_id": chart_id,
		"minigame": minigame,
		"mode": Tempo.mode_key(mode),
		"started_unix": started_unix,
		"duration_s": duration_s,
		"score": score(),
		"rating": RATING_KEYS[rating()],
		"false_activations": false_activations,
		"skipped": skipped,
		"assists": assists,
		"signal_events": signal_events,
		"cues": cues,
	}
