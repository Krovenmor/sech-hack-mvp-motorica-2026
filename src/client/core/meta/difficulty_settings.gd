class_name DifficultySettings
extends RefCounted
## Параметры прохождения для уровня навыка — результат кривой сложности.

var level := 1
## Какой чарт играть; пусто — чарт мини-игры по умолчанию.
var chart_id := ""
var on_threshold := 0.2
var bpm_scale := 1.0
var hold_scale := 1.0
## Сколько подсказок чарта играть; 0 — все.
var cue_limit := 0
## Перекрытия числовых полей Timing.
var timing := {}


## Записывает параметр кривой; ключи, которых нет среди своих полей, уходят в timing.
func set_param(key: String, value: Variant) -> void:
	match key:
		"chart":
			chart_id = str(value)
		"on_threshold":
			on_threshold = float(value)
		"bpm_scale":
			bpm_scale = float(value)
		"hold_scale":
			hold_scale = float(value)
		"cue_limit":
			cue_limit = roundi(float(value))
		_:
			timing[key] = float(value)


func to_dict() -> Dictionary:
	return {
		"level": level,
		"chart_id": chart_id,
		"on_threshold": on_threshold,
		"bpm_scale": bpm_scale,
		"hold_scale": hold_scale,
		"cue_limit": cue_limit,
		"timing": timing,
	}
