class_name GradeJudge
extends CueJudge
## Градация: довести уровень канала до зоны и удержать grade_dwell, не выходя из неё.
## Перелёт выше зоны — «Хорошо»; удержание в пределах полуширины от зоны — «Хорошо».

var _attempt := false
var _attempt_start := 0.0
var _onset_grade: CueResult.Grade = PERFECT
var _clean := true
var _selectivity := 0.0
var _zone_since := -1.0
var _near_since := -1.0
var _near_ok := false
var _overshoot := false
var _max := 0.0
var _sum := 0.0
var _samples := 0


func is_attempting() -> bool:
	return _attempt and not is_resolved()


func accepts_onset(ch: int, t: float) -> bool:
	return not _attempt and super.accepts_onset(ch, t)


func wants_release(ch: int) -> bool:
	return is_attempting() and ch == cue.channel


func on_onset(ch: int, t: float, clean: bool, selectivity: float) -> void:
	if is_resolved():
		return
	if ch != cue.channel:
		if clean:
			_error(&"wrong_channel", t)
		return
	_attempt = true
	_attempt_start = t
	_clean = clean
	_selectivity = selectivity
	_zone_since = -1.0
	_near_since = -1.0
	_near_ok = false
	_overshoot = false
	_max = 0.0
	_sum = 0.0
	_samples = 0
	_onset_grade = _grade_by_offset(t - target, clean) if is_rhythm() else _grade_wait_start(clean)


func on_levels(t: float, levels: PackedFloat32Array) -> void:
	if not is_attempting():
		return
	var x := levels[cue.channel]
	_max = maxf(_max, x)
	_sum += x
	_samples += 1
	var lo := cue.zone.x
	var hi := cue.zone.y
	var half := (hi - lo) * 0.5
	if x >= lo and x <= hi:
		if _zone_since < 0.0:
			_zone_since = t
		if t - _zone_since >= timing.grade_dwell:
			_succeed(t)
			return
	else:
		_zone_since = -1.0
		if x > hi + timing.grade_overshoot:
			_overshoot = true
	if x >= lo - half and x <= hi + half:
		if _near_since < 0.0:
			_near_since = t
		if t - _near_since >= timing.grade_dwell:
			_near_ok = true
	else:
		_near_since = -1.0


func on_release(_ch: int, t: float, _duration: float, _peak: float) -> void:
	_end_attempt(t)


func update(t: float) -> void:
	if is_resolved():
		return
	if not _attempt:
		if is_rhythm() and t > target + timing.good_late:
			_resolve(MISS, &"no_input")
		return
	var limit := timing.grade_settle + timing.grade_dwell if is_rhythm() else timing.grade_attempt_s
	if t - _attempt_start > limit:
		_end_attempt(t)


func _succeed(t: float) -> void:
	var grade := _onset_grade
	var error: StringName = &"" if _clean else &"coactivation"
	if _overshoot:
		grade = GOOD
		if error == &"":
			error = &"overshoot"
	_resolve(grade, error, _metrics(t))


## Попытка кончилась без удержания в зоне: рядом с зоной — «Хорошо», иначе ошибка.
func _end_attempt(t: float) -> void:
	if not is_attempting():
		return
	_attempt = false
	if _near_ok:
		_resolve(GOOD, &"near_zone", _metrics(t))
		return
	_error(_miss_reason(), t, _metrics(t))


func _miss_reason() -> StringName:
	if _max < cue.zone.x:
		return &"under"
	if _samples > 0 and _sum / _samples > cue.zone.y:
		return &"over"
	return &"unstable"


func _metrics(t: float) -> Dictionary:
	var mean := _sum / _samples if _samples > 0 else 0.0
	var timing_key := "offset_s" if is_rhythm() else "reaction_s"
	return {
		timing_key: _attempt_start - target,
		"mean_level": mean,
		"max_level": _max,
		"zone_error": mean - (cue.zone.x + cue.zone.y) * 0.5,
		"selectivity": _selectivity,
		"attempt_s": t - _attempt_start,
	}
