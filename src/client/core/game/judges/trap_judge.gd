class_name TrapJudge
extends CueJudge
## Ловушка: на эту подсказку жест делать не нужно. Любой жест в окне — «Мимо».


func matches_channel(_ch: int) -> bool:
	return true


func input_window() -> Vector2:
	return Vector2(_window_start(), _window_end())


## «Отлично» у ловушки — ничего не сделать, по времени его нет.
func perfect_window() -> Vector2:
	return Vector2(NAN, NAN)


func accepts_onset(_ch: int, t: float) -> bool:
	return not is_resolved() and t >= _window_start() and t <= _window_end()


func on_onset(ch: int, t: float, _clean: bool, _selectivity: float) -> void:
	if not is_resolved():
		_resolve(MISS, &"trap", {"channel": ch, "offset_s": t - target})


func update(t: float) -> void:
	if not is_resolved() and t > _window_end():
		_resolve(PERFECT)


func _window_start() -> float:
	return target - timing.good if is_rhythm() else target


func _window_end() -> float:
	return target + (timing.good_late if is_rhythm() else timing.trap_s)
