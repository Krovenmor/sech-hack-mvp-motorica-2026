class_name CalibrationBuilder
extends RefCounted
## Собирает калибровку из записанных фаз: покой (оба канала сразу)
## и максимальные сокращения каждого канала по отдельности, а по соседнему каналу во время
## сокращения — перекрёстную наводку.

## MVC — 90-й перцентиль сокращения: устойчиво к единичным всплескам.
const MVC_PERCENTILE := 0.9

var _rest: Array = [[], []]
var _contraction: Array = [[], []]
## Соседний канал, пока жмут этот.
var _leak: Array = [[], []]


func add_rest(values: PackedFloat32Array) -> void:
	for ch in Emg.CHANNEL_COUNT:
		_rest[ch].append(values[ch])


func add_contraction(ch: int, value: float) -> void:
	_contraction[ch].append(value)


## Значение соседнего канала, пока жмут ch.
func add_leak(ch: int, other_value: float) -> void:
	_leak[ch].append(other_value)


func is_complete() -> bool:
	for ch in Emg.CHANNEL_COUNT:
		if _rest[ch].is_empty() or _contraction[ch].is_empty():
			return false
	return true


## Каналы без записанной фазы сохраняют значения по умолчанию.
func build() -> EmgCalibration:
	var cal := EmgCalibration.new()
	var rest_mean := cal.rest_mean
	var rest_std := cal.rest_std
	var mvc := cal.mvc
	for ch in Emg.CHANNEL_COUNT:
		var rest: Array = _rest[ch]
		if not rest.is_empty():
			rest_mean[ch] = mean(rest)
			rest_std[ch] = std(rest, rest_mean[ch])
		var contraction: Array = _contraction[ch]
		if not contraction.is_empty():
			mvc[ch] = maxf(percentile(contraction, MVC_PERCENTILE), rest_mean[ch] + 1e-3)
	cal.rest_mean = rest_mean
	cal.rest_std = rest_std
	cal.mvc = mvc
	# Наводка: насколько соседний канал поднимается, когда жмёшь этот, — доля его размаха.
	var crosstalk := cal.crosstalk
	for ch in Emg.CHANNEL_COUNT:
		var other := Emg.other(ch)
		var span := mvc[other] - rest_mean[other]
		if span > 1e-6 and not _leak[ch].is_empty():
			var rise := percentile(_leak[ch], MVC_PERCENTILE) - rest_mean[other]
			crosstalk[ch] = clampf(rise / span, 0.0, 1.0)
	cal.crosstalk = crosstalk
	return cal


## Статистика по значениям — нужна и мастеру калибровки (CalibrationFlow).
static func mean(values: Array) -> float:
	var total := 0.0
	for v: float in values:
		total += v
	return total / values.size()


static func std(values: Array, average: float) -> float:
	var total := 0.0
	for v: float in values:
		total += (v - average) * (v - average)
	return sqrt(total / values.size())


static func percentile(values: Array, p: float) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[roundi(p * (sorted.size() - 1))]
