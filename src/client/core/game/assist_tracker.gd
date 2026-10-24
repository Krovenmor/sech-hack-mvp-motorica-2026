class_name AssistTracker
extends RefCounted
## Страховка внутри прохождения (ГДД 4.4): если игрок раз за разом не дотягивает до
## порога, порог временно снижается. Слабая попытка — уровень поднялся выше половины
## порога и опустился, так и не включив жест, пока открыта подсказка этого канала.
## Снижение действует до конца прохождения и в лестницу навыков не идёт.

signal assisted(ch: int, threshold: float)

## Доля порога, с которой подъём уровня считается попыткой.
const ATTEMPT_FROM := 0.5
## Доля порога, ниже которой попытка закончилась.
const ATTEMPT_END := 0.25
const ATTEMPTS_TO_ASSIST := 3
const STEP := 0.9
## Порог не опускается ниже этой доли от исходного.
const FLOOR := 0.5

var _base := PackedFloat32Array([0.2, 0.2])
var _threshold := PackedFloat32Array([0.2, 0.2])
var _rising: Array[bool] = [false, false]
var _weak: Array[int] = [0, 0]


func reset(thresholds: PackedFloat32Array) -> void:
	_base = thresholds.duplicate()
	_threshold = thresholds.duplicate()
	for ch in Emg.CHANNEL_COUNT:
		_rising[ch] = false
		_weak[ch] = 0


func threshold(ch: int) -> float:
	return _threshold[ch]


## Жест включился — серия слабых попыток прервана.
func on_onset(ch: int) -> void:
	_weak[ch] = 0
	_rising[ch] = false


## cue_open[ch] — открыта ли сейчас подсказка канала ch.
func feed(levels: PackedFloat32Array, cue_open: Array[bool]) -> void:
	for ch in Emg.CHANNEL_COUNT:
		var x := levels[ch]
		var th := _threshold[ch]
		if not _rising[ch]:
			_rising[ch] = x >= th * ATTEMPT_FROM and x < th
		elif x >= th:
			_rising[ch] = false
		elif x < th * ATTEMPT_END:
			_rising[ch] = false
			if cue_open[ch]:
				_count_weak(ch)


func _count_weak(ch: int) -> void:
	_weak[ch] += 1
	if _weak[ch] < ATTEMPTS_TO_ASSIST:
		return
	_weak[ch] = 0
	var lowered := maxf(_threshold[ch] * STEP, _base[ch] * FLOOR)
	if lowered < _threshold[ch]:
		_threshold[ch] = lowered
		assisted.emit(ch, lowered)
