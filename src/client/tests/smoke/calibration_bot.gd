class_name CalibrationBot
extends EmgSource
## Источник для прогона калибровки: огибающая в «единицах устройства», не доли MVC, —
## калибровка ей нужна. Значения выставляет SmokeRunner по шагу калибровки.

const REST := 0.02
const SQUEEZE := 0.8
const OPEN := 0.6
## Настоящий сигнал не стоит на месте; ровный — признак обрыва (SignalQuality).
const NOISE := 0.003

var values := PackedFloat32Array([REST, REST])
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	kind = Kind.ENVELOPE


func get_display_name() -> String:
	return "Бот калибровки"


func get_key() -> String:
	return "calibration_bot"


func poll(now_usec: int) -> void:
	var noisy := values.duplicate()
	for ch in noisy.size():
		noisy[ch] = maxf(0.0, noisy[ch] + _rng.randfn(0.0, NOISE))
	frame_ready.emit(now_usec, noisy)
