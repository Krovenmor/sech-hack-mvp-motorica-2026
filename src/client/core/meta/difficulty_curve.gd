class_name DifficultyCurve
extends RefCounted
## Кривая сложности (ГДД 4.3, 14.2): опорные уровни навыка → параметры прохождения.
## Параметр не обязан быть в каждой опорной точке: значение берётся по точкам, где он
## задан. Числа между ними интерполируются, строки (чарт) — от ближайшей нижней точки.

const OWN_KEYS := ["chart", "on_threshold", "bpm_scale", "hold_scale", "cue_limit"]

var id := ""
## Навык, по уровню которого выбирается сложность.
var skill := ""
## [{level: int, params: Dictionary}] по возрастанию level.
var anchors: Array[Dictionary] = []
var errors: Array[String] = []


func is_valid() -> bool:
	return errors.is_empty()


static func from_dict(data: Dictionary) -> DifficultyCurve:
	var curve := DifficultyCurve.new()
	curve.id = str(data.get("id", ""))
	curve.skill = str(data.get("skill", ""))
	if not Skills.is_known(curve.skill):
		curve.errors.append("неизвестный навык «%s»" % curve.skill)
	var levels: Variant = data.get("levels")
	if not (levels is Dictionary) or levels.is_empty():
		curve.errors.append("нет опорных уровней")
		return curve
	for key: String in levels:
		if not key.is_valid_int():
			curve.errors.append("уровень «%s» должен быть числом" % key)
			continue
		var params: Variant = levels[key]
		if not (params is Dictionary):
			curve.errors.append("уровень %s: ожидался объект" % key)
			continue
		for param: String in params:
			if not (param in OWN_KEYS or Timing.is_tunable(param)):
				curve.errors.append("уровень %s: неизвестный параметр «%s»" % [key, param])
		curve.anchors.append({"level": int(key), "params": params})
	curve.anchors.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.level < b.level)
	return curve


static func load_file(path: String) -> DifficultyCurve:
	var data: Variant = null
	if FileAccess.file_exists(path):
		data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (data is Dictionary):
		var broken := DifficultyCurve.new()
		broken.errors.append("%s: не удалось прочитать JSON" % path)
		return broken
	return from_dict(data)


func settings_for(level: int) -> DifficultySettings:
	var settings := DifficultySettings.new()
	settings.level = level
	for key in _keys():
		settings.set_param(key, _value_at(key, level))
	return settings


func _keys() -> Array[String]:
	var keys: Array[String] = []
	for anchor in anchors:
		for key: String in anchor.params:
			if not key in keys:
				keys.append(key)
	return keys


func _value_at(key: String, level: int) -> Variant:
	var defined := anchors.filter(func(a: Dictionary) -> bool: return a.params.has(key))
	var lower: Dictionary = defined[0]
	var upper: Dictionary = defined[-1]
	for anchor: Dictionary in defined:
		if anchor.level <= level:
			lower = anchor
	for i in range(defined.size() - 1, -1, -1):
		if defined[i].level >= level:
			upper = defined[i]
	var a: Variant = lower.params[key]
	var b: Variant = upper.params[key]
	if not (_is_number(a) and _is_number(b)) or upper.level == lower.level:
		return a
	var t := clampf(float(level - lower.level) / float(upper.level - lower.level), 0.0, 1.0)
	return lerpf(float(a), float(b), t)


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT
