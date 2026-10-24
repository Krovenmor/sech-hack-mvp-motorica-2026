class_name GestureRecognizer
extends RefCounted
## Автомат жестов по каждому каналу (ГДД 3.2): порог включения с подтверждением
## по длительности, гистерезис на выключение, отметка коконтракции.
## Время начала жеста — кадр пересечения порога, а не момент подтверждения.
## Новый жест возможен только после спада ниже порога выключения («перевзвод»).

signal onset(ch: int, t_usec: int, clean: bool, selectivity: float)
signal release(ch: int, t_usec: int, duration_usec: int, peak: float)

enum State { IDLE, PENDING, ACTIVE }

## Порог выключения как доля порога включения.
var off_ratio := 0.6
## Короче этого — всплеск, а не жест.
var min_duration_usec := 50_000
## Жест «чистый», если канал сильнее соседнего хотя бы во столько раз.
var selectivity_k := 1.5

var _on_threshold := PackedFloat32Array([0.2, 0.2])
var _state: Array[int] = [State.IDLE, State.IDLE]
var _cross_usec: Array[int] = [0, 0]
var _peak := PackedFloat32Array([0.0, 0.0])
var _levels := PackedFloat32Array([0.0, 0.0])


func on_threshold(ch: int) -> float:
	return _on_threshold[ch]


func off_threshold(ch: int) -> float:
	return _on_threshold[ch] * off_ratio


func set_on_threshold(ch: int, value: float) -> void:
	_on_threshold[ch] = clampf(value, 0.01, 1.0)


func state(ch: int) -> State:
	return _state[ch] as State


func is_active(ch: int) -> bool:
	return _state[ch] == State.ACTIVE


func reset() -> void:
	for ch in Emg.CHANNEL_COUNT:
		_state[ch] = State.IDLE
		_peak[ch] = 0.0
		_levels[ch] = 0.0


func feed(t_usec: int, levels: PackedFloat32Array) -> void:
	_levels = levels
	for ch in Emg.CHANNEL_COUNT:
		_step(ch, t_usec, levels[ch])


func _step(ch: int, t_usec: int, x: float) -> void:
	match _state[ch]:
		State.IDLE:
			if x >= _on_threshold[ch]:
				_state[ch] = State.PENDING
				_cross_usec[ch] = t_usec
				_peak[ch] = x
				if min_duration_usec <= 0:
					_activate(ch)
		State.PENDING:
			if x < _on_threshold[ch]:
				_state[ch] = State.IDLE
			else:
				_peak[ch] = maxf(_peak[ch], x)
				if t_usec - _cross_usec[ch] >= min_duration_usec:
					_activate(ch)
		State.ACTIVE:
			_peak[ch] = maxf(_peak[ch], x)
			if x < off_threshold(ch):
				_state[ch] = State.IDLE
				release.emit(ch, t_usec, t_usec - _cross_usec[ch], _peak[ch])


func _activate(ch: int) -> void:
	_state[ch] = State.ACTIVE
	var other_ch := Emg.other(ch)
	var mine := _levels[ch]
	var other := _levels[other_ch]
	var selectivity := mine / (mine + other) if mine + other > 0.0 else 1.0
	var clean := other < _on_threshold[other_ch] or mine >= other * selectivity_k
	onset.emit(ch, _cross_usec[ch], clean, selectivity)
