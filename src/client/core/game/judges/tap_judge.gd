class_name TapJudge
extends CueJudge
## Короткое сокращение нужного канала.


func on_onset(ch: int, t: float, clean: bool, selectivity: float) -> void:
	if is_resolved():
		return
	if ch != cue.channel:
		# Неосновной канал коконтракции — не ошибка выбора жеста.
		if clean:
			_error(&"wrong_channel", t)
		return
	var metrics := {"selectivity": selectivity}
	var error: StringName = &"" if clean else &"coactivation"
	if is_rhythm():
		metrics["offset_s"] = t - target
		_resolve(_grade_by_offset(t - target, clean), error, metrics)
	else:
		metrics["reaction_s"] = t - target
		_resolve(_grade_wait_start(clean), error, metrics)


func update(t: float) -> void:
	if is_rhythm() and not is_resolved() and t > target + timing.good_late + timing.tap_confirmation_s:
		_resolve(MISS, &"no_input")
