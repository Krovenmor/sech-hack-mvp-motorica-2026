class_name Cue
extends RefCounted
## Одна подсказка чарта.

enum Gesture { TAP, HOLD, GRADE, NONE }

const GESTURES := {"tap": Gesture.TAP, "hold": Gesture.HOLD, "grade": Gesture.GRADE, "none": Gesture.NONE}
const KNOWN_KEYS := ["beat", "gesture", "ch", "hold_beats", "hold_s", "zone"]

## Позиция в долях от начала чарта.
var beat := 0.0
var gesture: Gesture = Gesture.TAP
## Emg.A / Emg.B; у NONE — -1.
var channel := -1
## Длительность удержания в долях.
var hold_beats := 0.0
## Длительность удержания в Ожидании, с; 0 — считать по hold_beats.
var hold_s := 0.0
## Целевая зона градации: x — нижняя граница, y — верхняя, доля от MVC.
var zone := Vector2.ZERO
## Данные конкретной мини-игры: персонаж, подмена жеста и т. п.
var extra := {}


func copy() -> Cue:
	var cue := Cue.new()
	cue.beat = beat
	cue.gesture = gesture
	cue.channel = channel
	cue.hold_beats = hold_beats
	cue.hold_s = hold_s
	cue.zone = zone
	cue.extra = extra.duplicate(true)
	return cue


func hold_seconds(mode: Tempo.Mode, seconds_per_beat: float) -> float:
	if mode == Tempo.Mode.WAIT and hold_s > 0.0:
		return hold_s
	return hold_beats * seconds_per_beat


## Разбирает подсказку из JSON; ошибки дописывает в errors.
static func from_dict(data: Dictionary, errors: Array[String], where: String) -> Cue:
	var cue := Cue.new()
	cue.beat = float(data.get("beat", -1.0))
	if cue.beat < 0.0:
		errors.append("%s: нет beat" % where)
	var gesture_name := str(data.get("gesture", ""))
	if not GESTURES.has(gesture_name):
		errors.append("%s: неизвестный gesture «%s»" % [where, gesture_name])
		return cue
	cue.gesture = GESTURES[gesture_name]
	if cue.gesture != Gesture.NONE:
		cue.channel = Emg.parse_channel(str(data.get("ch", "")))
		if cue.channel < 0:
			errors.append("%s: ch должен быть A или B" % where)
	match cue.gesture:
		Gesture.HOLD:
			cue.hold_beats = float(data.get("hold_beats", 0.0))
			cue.hold_s = float(data.get("hold_s", 0.0))
			if cue.hold_beats <= 0.0 and cue.hold_s <= 0.0:
				errors.append("%s: у hold нужен hold_beats или hold_s" % where)
		Gesture.GRADE:
			var zone_data: Variant = data.get("zone")
			if zone_data is Array and zone_data.size() == 2 and float(zone_data[0]) < float(zone_data[1]):
				cue.zone = Vector2(float(zone_data[0]), float(zone_data[1]))
			else:
				errors.append("%s: zone должна быть [нижняя, верхняя]" % where)
	for key: String in data:
		if not key in KNOWN_KEYS:
			cue.extra[key] = data[key]
	return cue
