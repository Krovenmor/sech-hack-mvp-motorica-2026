extends TestCase

const OK := SignalQuality.Status.OK
const WARN := SignalQuality.Status.WARN
const BAD := SignalQuality.Status.BAD
const DT := 0.01

var _rng := RandomNumberGenerator.new()
var _t := 0.0


## Кадры с шагом DT на duration: уровни и «в жесте» по каналам, сырое — с шумом (не замерло).
func _feed(quality: SignalQuality, duration: float, levels: Array, active: Array = [false, false], flat: bool = false) -> void:
	var end := _t + duration
	while _t < end:
		var raw := PackedFloat32Array([0.0, 0.0]) if flat else PackedFloat32Array([0.02 + _rng.randf() * 0.01, 0.02 + _rng.randf() * 0.01])
		var on: Array[bool] = [active[0], active[1]]
		quality.feed(_t, raw, PackedFloat32Array(levels), on, true)
		_t += DT


func test_clean_signal_is_ok() -> void:
	var quality := SignalQuality.new()
	_feed(quality, 3.0, [0.02, 0.01])
	_feed(quality, 1.0, [0.8, 0.05], [true, false])
	assert_eq(quality.status(Emg.A), OK)
	assert_eq(quality.status(Emg.B), OK)
	assert_eq(quality.advice(), "")


func test_flat_signal_is_dropout_and_recovers() -> void:
	var quality := SignalQuality.new()
	var connections := []
	quality.connection_changed.connect(func(connected: bool) -> void: connections.append(connected))
	_feed(quality, 0.5, [0.02, 0.02])
	_feed(quality, SignalQuality.DROPOUT_S + 0.05, [0.0, 0.0], [false, false], true)
	assert_items(connections, [false], "сигнал замер — связи нет")
	assert_eq(quality.status(Emg.A), BAD)
	assert_eq(quality.problem(Emg.B), &"dropout")
	assert_true(quality.advice().contains("связи"), "совет про подключение")
	_feed(quality, SignalQuality.RECOVER_S + 0.05, [0.02, 0.02])
	assert_items(connections, [false, true], "сигнал снова идёт — связь вернулась")
	assert_eq(quality.status(Emg.A), OK)


func test_missing_frames_are_dropout() -> void:
	var quality := SignalQuality.new()
	_feed(quality, 0.5, [0.02, 0.02])
	quality.tick(_t + SignalQuality.DROPOUT_S - 0.05)
	assert_true(quality.is_connected_now(), "короткая пауза кадров — ещё не обрыв")
	quality.tick(_t + SignalQuality.DROPOUT_S + 0.05)
	assert_true(not quality.is_connected_now(), "кадров нет дольше DROPOUT_S")


func test_normalized_zero_is_not_dropout() -> void:
	var quality := SignalQuality.new()
	var on: Array[bool] = [false, false]
	for i in 100:
		quality.feed(i * DT, PackedFloat32Array([0.0, 0.0]), PackedFloat32Array([0.0, 0.0]), on, false)
	assert_true(quality.is_connected_now(), "нормализованный ноль в покое — нормально")


func test_saturation_noise_and_crosstalk_warn() -> void:
	var saturated := SignalQuality.new()
	_feed(saturated, 0.5, [EmgCalibration.MAX_LEVEL, 0.0], [true, false])
	assert_eq(saturated.status(Emg.A), WARN)
	assert_eq(saturated.problem(Emg.A), &"saturation")
	var noisy := SignalQuality.new()
	_feed(noisy, SignalQuality.REST_WINDOW_S + 0.2, [0.12, 0.01])
	assert_eq(noisy.problem(Emg.A), &"noise", "в покое уровень выше 8 % MVC")
	assert_eq(noisy.status(Emg.B), OK)
	var leaking := SignalQuality.new()
	_feed(leaking, 0.5, [0.6, 0.4], [true, false])
	assert_eq(leaking.problem(Emg.B), &"crosstalk", "жмут A, а B поднимается больше чем на половину")
	assert_eq(leaking.status(Emg.A), OK)
	var strong_leak := SignalQuality.new()
	_feed(strong_leak, 0.5, [0.6, 0.4], [true, true])
	assert_eq(strong_leak.problem(Emg.B), &"crosstalk", "наводка сама «включила» B — всё равно наводка")
	var both := SignalQuality.new()
	_feed(both, 0.5, [0.6, 0.7], [true, true])
	assert_eq(both.status(Emg.A), OK, "каналы почти вровень — сознательная коконтракция, не наводка")
	assert_eq(both.status(Emg.B), OK)


## Регрессия: пока канал долго в жесте, окно покоя устаревало, и в нём оставались только
## кадры начала жеста — выходил ложный «шум в покое».
func test_long_gesture_is_not_rest_noise() -> void:
	var quality := SignalQuality.new()
	_feed(quality, 2.0, [0.01, 0.01])
	_feed(quality, 0.05, [0.9, 0.01])
	_feed(quality, 3.0, [0.9, 0.01], [true, false])
	_feed(quality, 2.0, [0.01, 0.01])
	assert_eq(quality.status(Emg.A), OK)


func test_warning_holds_then_clears() -> void:
	var quality := SignalQuality.new()
	_feed(quality, 0.5, [EmgCalibration.MAX_LEVEL, 0.0], [true, false])
	_feed(quality, SignalQuality.HOLD_S * 0.5, [0.5, 0.0], [true, false])
	assert_eq(quality.status(Emg.A), WARN, "не гаснет сразу — не мигает")
	_feed(quality, SignalQuality.HOLD_S, [0.5, 0.0], [true, false])
	assert_eq(quality.status(Emg.A), OK)
