class_name CueResult
extends RefCounted
## Итог одной подсказки (ГДД 5.4).

enum Grade { PERFECT, GOOD, MISS }

const GRADE_KEYS := ["perfect", "good", "miss"]
const GRADE_LABELS := ["Отлично", "Хорошо", "Мимо"]
const ERROR_LABELS := {
	&"wrong_channel": "не тот жест",
	&"coactivation": "оба канала сразу",
	&"no_input": "не успел",
	&"early_release": "отпустил рано",
	&"late_release": "отпустил поздно",
	&"over_hold": "передержал",
	&"unstable": "провалы при удержании",
	&"under": "слабовато",
	&"over": "сильновато",
	&"overshoot": "перелёт",
	&"near_zone": "почти в зоне",
	&"trap": "это была ловушка",
}

var grade: Grade
## Главная причина, если не «Отлично»; пусто, если всё чисто.
var error: StringName
## Ожидание: сколько попыток не удалось до итога.
var failed_attempts: int
var metrics: Dictionary


func _init(p_grade: Grade = Grade.MISS, p_error: StringName = &"", p_failed_attempts: int = 0, p_metrics: Dictionary = {}) -> void:
	grade = p_grade
	error = p_error
	failed_attempts = p_failed_attempts
	metrics = p_metrics


func is_hit() -> bool:
	return grade != Grade.MISS


static func grade_label(value: Grade) -> String:
	return GRADE_LABELS[value]


static func error_label(value: StringName) -> String:
	return ERROR_LABELS.get(value, str(value))


## «Поздно на 0,25 с» / «Рано на 0,3 с» — жест мимо окна в Ритме.
static func offset_label(offset: float) -> String:
	return "%s на %s с" % ["Поздно" if offset > 0.0 else "Рано", ("%.2f" % absf(offset)).replace(".", ",")]


func to_dict() -> Dictionary:
	return {
		"grade": GRADE_KEYS[grade],
		"error": str(error),
		"failed_attempts": failed_attempts,
		"metrics": metrics,
	}
