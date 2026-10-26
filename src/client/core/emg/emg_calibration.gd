class_name EmgCalibration
extends RefCounted
## Калибровка каналов: уровень покоя и MVC в единицах источника.

const MAX_LEVEL := 1.2

var rest_mean := PackedFloat32Array([0.0, 0.0])
var rest_std := PackedFloat32Array([0.0, 0.0])
var mvc := PackedFloat32Array([1.0, 1.0])
## Перекрёстная наводка: насколько соседний канал поднимается, когда жмёшь этот, — доля
## размаха соседа (CalibrationFlow). 0 — не мерили или наводки нет.
var crosstalk := PackedFloat32Array([0.0, 0.0])


## Калибровка для источника с известными покоем и шумом и MVC = покой + span.
static func uniform(rest: float, noise: float, span: float = 1.0) -> EmgCalibration:
	var cal := EmgCalibration.new()
	cal.rest_mean = PackedFloat32Array([rest, rest])
	cal.rest_std = PackedFloat32Array([noise, noise])
	cal.mvc = PackedFloat32Array([rest + span, rest + span])
	return cal


## Значение источника → доля от MVC, ограниченная 0…MAX_LEVEL.
func normalize(ch: int, value: float) -> float:
	var span := mvc[ch] - rest_mean[ch]
	if span <= 1e-6:
		return 0.0
	return clampf((value - rest_mean[ch]) / span, 0.0, MAX_LEVEL)


func to_dict() -> Dictionary:
	return {
		"rest_mean": Array(rest_mean),
		"rest_std": Array(rest_std),
		"mvc": Array(mvc),
		"crosstalk": Array(crosstalk),
	}


static func from_dict(data: Dictionary) -> EmgCalibration:
	var cal := EmgCalibration.new()
	cal.rest_mean = PackedFloat32Array(data.get("rest_mean", [0.0, 0.0]))
	cal.rest_std = PackedFloat32Array(data.get("rest_std", [0.0, 0.0]))
	cal.mvc = PackedFloat32Array(data.get("mvc", [1.0, 1.0]))
	cal.crosstalk = PackedFloat32Array(data.get("crosstalk", [0.0, 0.0]))
	return cal
