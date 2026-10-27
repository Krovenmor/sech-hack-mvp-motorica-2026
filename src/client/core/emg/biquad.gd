class_name Biquad
extends RefCounted
## Цифровой фильтр второго порядка (формулы RBJ Audio EQ Cookbook), прямая форма II
## транспонированная. Из таких звеньев SignalProcessor собирает полосу и режекцию.

## Добротность Баттерворта второго порядка — ровная полоса пропускания.
const BUTTERWORTH_Q := 0.70710678

var _b0 := 1.0
var _b1 := 0.0
var _b2 := 0.0
var _a1 := 0.0
var _a2 := 0.0
var _z1 := 0.0
var _z2 := 0.0


static func high_pass(rate_hz: float, cutoff_hz: float, q: float = BUTTERWORTH_Q) -> Biquad:
	var w := TAU * cutoff_hz / rate_hz
	var alpha := sin(w) / (2.0 * q)
	var c := cos(w)
	return Biquad.new()._with((1.0 + c) / 2.0, -(1.0 + c), (1.0 + c) / 2.0, 1.0 + alpha, -2.0 * c, 1.0 - alpha)


static func low_pass(rate_hz: float, cutoff_hz: float, q: float = BUTTERWORTH_Q) -> Biquad:
	var w := TAU * cutoff_hz / rate_hz
	var alpha := sin(w) / (2.0 * q)
	var c := cos(w)
	return Biquad.new()._with((1.0 - c) / 2.0, 1.0 - c, (1.0 - c) / 2.0, 1.0 + alpha, -2.0 * c, 1.0 - alpha)


## Режекция узкой полосы вокруг center_hz; чем выше q, тем уже вырез.
static func notch(rate_hz: float, center_hz: float, q: float) -> Biquad:
	var w := TAU * center_hz / rate_hz
	var alpha := sin(w) / (2.0 * q)
	var c := cos(w)
	return Biquad.new()._with(1.0, -2.0 * c, 1.0, 1.0 + alpha, -2.0 * c, 1.0 - alpha)


func step(x: float) -> float:
	var y := _b0 * x + _z1
	_z1 = _b1 * x - _a1 * y + _z2
	_z2 = _b2 * x - _a2 * y
	return y


func _with(b0: float, b1: float, b2: float, a0: float, a1: float, a2: float) -> Biquad:
	_b0 = b0 / a0
	_b1 = b1 / a0
	_b2 = b2 / a0
	_a1 = a1 / a0
	_a2 = a2 / a0
	return self
