class_name HoldJudge
extends CueJudge
## Удержание: начать по подсказке, держать hold_s, отпустить по сигналу.
## Ритм: сигнал отпустить — через hold_s после момента подсказки.
## Ожидание: через hold_s после начала жеста, оценивается реакция на сигнал.

enum Phase { WAIT_ONSET, HOLDING }

var hold_s: float

var _phase := Phase.WAIT_ONSET
var _start := 0.0
var _release_at := 0.0
var _release_signaled := false
var _start_grade: CueResult.Grade = PERFECT
var _start_clean := true
var _selectivity := 0.0
var _dips := 0
var _below := false
var _peak := 0.0


func _init(p_cue: Cue, p_mode: Tempo.Mode, p_timing: Timing, p_target: float, p_hold_s: float) -> void:
	super(p_cue, p_mode, p_timing, p_target)
	hold_s = p_hold_s


func is_holding() -> bool:
	return _phase == Phase.HOLDING and not is_resolved()


## Доля пройденного удержания 0…1.
func hold_progress(t: float) -> float:
	if not is_holding() or _release_at <= _start:
		return 0.0
	return clampf((t - _start) / (_release_at - _start), 0.0, 1.0)


## Когда держат: окно отпускания без ошибки (from, to) — для отладочного таймлайна, повторяет
## _judge_release. Раньше from — «рано», позже to — «поздно», после over_hold_at — передержка.
func release_window() -> Vector2:
	if is_rhythm():
		return Vector2(_release_at - timing.good, _release_at + timing.good_late)
	return Vector2(_release_at - timing.wait_release_early, _release_at + timing.wait_release_good)


func release_perfect_window() -> Vector2:
	if is_rhythm():
		return Vector2(_release_at - timing.perfect, _release_at + timing.perfect_late)
	return Vector2(_release_at - timing.wait_release_early, _release_at + timing.wait_release_perfect)


func release_at() -> float:
	return _release_at


func over_hold_at() -> float:
	return _release_at + _over_hold_after()


## После этого момента отпускание уже запаздывает — можно показать нетерпение.
func late_after() -> float:
	return _release_at + (timing.good_late if is_rhythm() else timing.wait_release_perfect)


func accepts_onset(ch: int, t: float) -> bool:
	return _phase == Phase.WAIT_ONSET and super.accepts_onset(ch, t)


func wants_release(ch: int) -> bool:
	return is_holding() and ch == cue.channel


func on_onset(ch: int, t: float, clean: bool, selectivity: float) -> void:
	if is_resolved():
		return
	if ch != cue.channel:
		if clean:
			_error(&"wrong_channel", t)
		return
	_phase = Phase.HOLDING
	_start = t
	_start_clean = clean
	_selectivity = selectivity
	_dips = 0
	_below = false
	_peak = 0.0
	_release_signaled = false
	if is_rhythm():
		_start_grade = _grade_by_offset(t - target, clean)
		_release_at = target + hold_s
	else:
		_start_grade = _grade_wait_start(clean)
		_release_at = t + hold_s
	feedback.emit(&"hold_started", {"t": t, "release_at": _release_at})


func on_levels(t: float, levels: PackedFloat32Array) -> void:
	if not is_holding():
		return
	var x := levels[cue.channel]
	_peak = maxf(_peak, x)
	# Провал — уровень упал ниже порога и снова поднялся. Считаем на подъёме: спад при самом
	# отпускании проходит тот же порог раньше, чем распознаватель увидит отпускание.
	var below := x < timing.dip_levels[cue.channel]
	if _below and not below:
		_dips += 1
		feedback.emit(&"dip", {"t": t})
	_below = below


func on_release(_ch: int, t: float, _duration: float, peak: float) -> void:
	var offset := t - _release_at
	var metrics := {
		"hold_s": t - _start,
		"release_offset_s": offset,
		"dips": _dips,
		"peak": maxf(_peak, peak),
		"selectivity": _selectivity,
	}
	if is_rhythm():
		metrics["offset_s"] = _start - target
		_judge_release(offset, Vector2(timing.perfect, timing.perfect_late), Vector2(timing.good, timing.good_late), metrics)
		return
	if offset < -timing.wait_release_early:
		_phase = Phase.WAIT_ONSET
		_error(&"early_release", t, metrics)
		return
	metrics["reaction_s"] = offset
	_judge_release(offset, Vector2.ONE * timing.wait_release_perfect, Vector2.ONE * timing.wait_release_good, metrics)


func update(t: float) -> void:
	if is_resolved():
		return
	if _phase == Phase.WAIT_ONSET:
		if is_rhythm() and t > target + timing.good_late:
			_resolve(MISS, &"no_input")
		return
	if not _release_signaled and t >= _release_at:
		_release_signaled = true
		feedback.emit(&"release_now", {"t": _release_at})
	if t > _release_at + _over_hold_after():
		_phase = Phase.WAIT_ONSET
		_error(&"over_hold", t)


## Оценка отпускания по смещению от сигнала: рано (Ритм) — мимо,
## в окне perfect без провалов — оценка старта, иначе «Хорошо».
## Окна — Vector2(раньше, позже) сигнала.
func _judge_release(offset: float, perfect_range: Vector2, good_range: Vector2, metrics: Dictionary) -> void:
	if offset < -good_range.x:
		_resolve(MISS, &"early_release", metrics)
		return
	var grade := _start_grade
	var error: StringName = &"" if _start_clean else &"coactivation"
	if offset > good_range.y:
		grade = GOOD
		error = &"late_release"
	elif offset < -perfect_range.x or offset > perfect_range.y or _dips > 0:
		grade = GOOD
	if _dips > 0 and error == &"":
		error = &"unstable"
	_resolve(grade, error, metrics)


func _over_hold_after() -> float:
	if is_rhythm():
		return timing.good_late + timing.late_release
	return timing.wait_release_good + timing.over_hold_grace
