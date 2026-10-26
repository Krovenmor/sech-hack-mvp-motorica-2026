class_name EmulatorEmgSource
extends EmgSource
## Эмулятор датчиков без железа.
## Клавиатура: три силы на канал, физические клавиши (раскладка не важна).
## Геймпад: левый курок — канал A, правый — канал B, полностью аналогово.

## [клавиша, уровень] для каждого канала, от слабого к сильному.
const KEYS: Array = [
	[[KEY_S, 0.35], [KEY_D, 0.6], [KEY_F, 0.95]],
	[[KEY_L, 0.35], [KEY_K, 0.6], [KEY_J, 0.95]],
]
const TRIGGER_AXES: Array = [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]

## Скорость нарастания и спада уровня от клавиш, долей шкалы в секунду. Быстрые, чтобы
## клавиатура не добавляла к жесту задержку: при 5/с отпускание доходило до порога
## выключения на 0,17 с позже клавиши.
var rise_per_s := 15.0
var fall_per_s := 20.0
var baseline := 0.02
var noise := 0.006

var _key_level := PackedFloat32Array([0.0, 0.0])
var _last_usec := 0
var _rng := RandomNumberGenerator.new()


func get_display_name() -> String:
	return "Эмулятор (клавиатура / геймпад)"


func get_key() -> String:
	return "emulator"


func default_calibration() -> EmgCalibration:
	return EmgCalibration.uniform(baseline, noise)


func start() -> void:
	_last_usec = 0
	_key_level = PackedFloat32Array([0.0, 0.0])


func poll(now_usec: int) -> void:
	var dt := 0.0 if _last_usec == 0 else (now_usec - _last_usec) / 1e6
	_last_usec = now_usec
	var values := PackedFloat32Array()
	values.resize(Emg.CHANNEL_COUNT)
	for ch in Emg.CHANNEL_COUNT:
		var target := _key_target(ch)
		if target > _key_level[ch]:
			_key_level[ch] = minf(target, _key_level[ch] + rise_per_s * dt)
		else:
			_key_level[ch] = maxf(target, _key_level[ch] - fall_per_s * dt)
		var level := maxf(_key_level[ch], _trigger(ch))
		values[ch] = maxf(0.0, baseline + level + _rng.randfn(0.0, noise))
	frame_ready.emit(now_usec, values)


## Клавиша канала, дающая уровень внутри [lo, hi], или KEY_NONE.
static func key_for_level(ch: int, lo: float, hi: float) -> Key:
	for entry: Array in KEYS[ch]:
		if entry[1] >= lo and entry[1] <= hi:
			return entry[0]
	return KEY_NONE


static func strongest_key(ch: int) -> Key:
	return KEYS[ch][-1][0]


func _key_target(ch: int) -> float:
	var target := 0.0
	for entry: Array in KEYS[ch]:
		if Input.is_physical_key_pressed(entry[0]):
			target = maxf(target, entry[1])
	return target


func _trigger(ch: int) -> float:
	var value := 0.0
	for device in Input.get_connected_joypads():
		value = maxf(value, Input.get_joy_axis(device, TRIGGER_AXES[ch]))
	return value
