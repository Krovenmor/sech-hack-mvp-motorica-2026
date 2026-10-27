class_name SyntheticEmgSource
extends EmgSource
## Сигнал SyntheticSignal в реальном времени, сценарий повторяется по кругу. С rate_hz —
## сырым сигналом (наводка, дрейф, шум вместо огибающей), чтобы видеть работу фильтров.

var generator: SyntheticSignal
var loop_s: float

var _start_usec := -1
## Сырой: номер следующего отсчёта с начала.
var _next := 0


func _init(p_generator: SyntheticSignal, p_loop_s: float = 0.0, p_rate_hz: float = 0.0) -> void:
	generator = p_generator
	loop_s = p_loop_s
	if p_rate_hz > 0.0:
		kind = Kind.RAW
		sample_rate_hz = p_rate_hz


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


## Тот же сценарий сырым сигналом 2 кГц: сетевая наводка в пять раз сильнее шума покоя
## и дрейф — после фильтров огибающая как у demo.
static func demo_raw() -> SyntheticEmgSource:
	var source := demo()
	source.generator.mains = 0.1
	source.generator.drift = 0.5
	return SyntheticEmgSource.new(source.generator, source.loop_s, 2000.0)


func get_display_name() -> String:
	if kind == Kind.RAW:
		return "Синтетика: сырой сигнал %d Гц" % roundi(sample_rate_hz)
	return "Синтетика (демо-сценарий)"


func get_key() -> String:
	return "synthetic_raw" if kind == Kind.RAW else "synthetic"


func default_calibration() -> EmgCalibration:
	return EmgCalibration.uniform(generator.baseline, generator.noise)


func start() -> void:
	_start_usec = -1
	_next = 0


func poll(now_usec: int) -> void:
	if _start_usec < 0:
		_start_usec = now_usec
	if kind == Kind.RAW:
		var due := int((now_usec - _start_usec) * sample_rate_hz / 1e6)
		if due > _next:
			var t0 := _next / sample_rate_hz
			samples_ready.emit(_start_usec + roundi(t0 * 1e6), generator.raw_block(fmod(t0, loop_s) if loop_s > 0.0 else t0, due - _next, sample_rate_hz))
			_next = due
		return
	var t := (now_usec - _start_usec) / 1e6
	if loop_s > 0.0:
		t = fmod(t, loop_s)
	frame_ready.emit(now_usec, generator.sample(t))
