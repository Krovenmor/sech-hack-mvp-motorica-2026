class_name SyntheticEmgSource
extends EmgSource
## Сигнал SyntheticSignal в реальном времени, сценарий повторяется по кругу.

var generator: SyntheticSignal
var loop_s: float

var _start_usec := -1


func _init(p_generator: SyntheticSignal, p_loop_s: float = 0.0) -> void:
	generator = p_generator
	loop_s = p_loop_s


## Сценарий для лаборатории: тапы, удержание, слабое сокращение, коконтракция
## и обрыв связи — с шумом, наводкой и усталостью.
static func demo() -> SyntheticEmgSource:
	var gen := SyntheticSignal.new(7)
	gen.noise = 0.015
	gen.crosstalk = 0.15
	gen.fatigue_per_s = 0.01
	gen.contraction(Emg.A, 0.5, 0.2, 0.7)
	gen.contraction(Emg.B, 1.5, 0.2, 0.6)
	gen.contraction(Emg.A, 2.5, 1.5, 0.5)
	gen.contraction(Emg.B, 4.5, 1.0, 0.35, 0.3)
	gen.contraction(Emg.A, 6.0, 0.3, 0.9)
	gen.contraction(Emg.B, 6.0, 0.3, 0.8)
	gen.dropout(7.5, 0.4)
	return SyntheticEmgSource.new(gen, 9.0)


func get_display_name() -> String:
	return "Синтетика (демо-сценарий)"


func get_key() -> String:
	return "synthetic"


func default_calibration() -> EmgCalibration:
	return EmgCalibration.uniform(generator.baseline, generator.noise)


func start() -> void:
	_start_usec = -1


func poll(now_usec: int) -> void:
	if _start_usec < 0:
		_start_usec = now_usec
	var t := (now_usec - _start_usec) / 1e6
	if loop_s > 0.0:
		t = fmod(t, loop_s)
	frame_ready.emit(now_usec, generator.sample(t))
