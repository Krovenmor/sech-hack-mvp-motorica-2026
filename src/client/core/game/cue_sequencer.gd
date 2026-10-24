class_name CueSequencer
extends RefCounted
## Ведёт прохождение чарта: анонсирует и открывает подсказки, отдаёт жесты
## судьям, собирает RunResult. Время — секунды таймлайна прохождения:
## в Ритме это время трека, в Ожидании — время с начала прохождения.
## Часы задаёт владелец (MiniGameBase), здесь только логика — её легко тестировать.

signal cue_announced(index: int)
signal cue_prompted(index: int)
signal cue_event(index: int, event_name: StringName, data: Dictionary)
signal cue_resolved(index: int, result: CueResult)
signal stray_onset(ch: int, t: float, clean: bool)
signal finished(run: RunResult)

enum WaitPhase { ANNOUNCE, PROMPT, REST }

## Ритм: судью открываем чуть раньше окна, чтобы не потерять ранний жест.
const OPEN_MARGIN_S := 0.05

var chart: Chart
var mode: Tempo.Mode
var timing: Timing
var run: RunResult

## Индекс подсказки → открытый, ещё не решённый судья.
var _judges := {}
var _resolved := {}
var _resolved_count := 0
var _started := false
var _finished := false
# Ритм
var _next_announce := 0
var _next_open := 0
# Ожидание
var _current := 0
var _phase := WaitPhase.ANNOUNCE
var _phase_start := 0.0
var _hinted := false


func _init(p_chart: Chart, p_mode: Tempo.Mode, p_timing: Timing) -> void:
	chart = p_chart
	mode = p_mode
	timing = p_timing
	run = RunResult.new(chart.id, chart.minigame, mode)


func start(t: float) -> void:
	_started = true
	if chart.cues.is_empty():
		_finish()
	elif mode == Tempo.Mode.WAIT:
		_announce_wait(0, t)
	else:
		update(t)


func is_finished() -> bool:
	return _finished


func cue_time(index: int) -> float:
	return chart.time_of(chart.cues[index].beat)


## Открытый судья подсказки или null.
func judge(index: int) -> CueJudge:
	return _judges.get(index)


func open_indices() -> Array:
	return _judges.keys()


## Ожидание: подсказка, которая сейчас анонсирована или открыта.
func current_index() -> int:
	return _current


func is_cue_resolved(index: int) -> bool:
	return _resolved.has(index)


## Подсказка уже анонсирована, но ещё не открыта: жест сейчас был бы ранним.
func awaiting_prompt() -> bool:
	if not _started or _finished:
		return false
	if mode == Tempo.Mode.WAIT:
		return _phase == WaitPhase.ANNOUNCE
	return _next_open < _next_announce


func update(t: float) -> void:
	if not _started or _finished:
		return
	if mode == Tempo.Mode.RHYTHM:
		_update_rhythm(t)
	else:
		_update_wait(t)


func on_onset(ch: int, t: float, clean: bool, selectivity: float) -> void:
	if not _started or _finished:
		return
	var chosen := _pick_judge(ch, t)
	if chosen == null:
		if clean:
			run.false_activations += 1
		stray_onset.emit(ch, t, clean)
		return
	chosen.on_onset(ch, t, clean, selectivity)
	_collect(t)


func on_release(ch: int, t: float, duration: float, peak: float) -> void:
	if not _started or _finished:
		return
	for open: CueJudge in _judges.values():
		if open.wants_release(ch):
			open.on_release(ch, t, duration, peak)
	_collect(t)


func on_levels(t: float, levels: PackedFloat32Array) -> void:
	if not _started or _finished:
		return
	for open: CueJudge in _judges.values():
		open.observe(levels)
		open.on_levels(t, levels)
	_collect(t)


func _update_rhythm(t: float) -> void:
	var count := chart.cues.size()
	var lead := chart.lead_beats * chart.seconds_per_beat()
	while _next_announce < count and t >= cue_time(_next_announce) - lead:
		cue_announced.emit(_next_announce)
		_next_announce += 1
	while _next_open < _next_announce and t >= cue_time(_next_open) - timing.good - OPEN_MARGIN_S:
		_open(_next_open, cue_time(_next_open))
		_next_open += 1
	for open: CueJudge in _judges.values():
		open.update(t)
	_collect(t)
	if _resolved_count == count:
		_finish()


func _update_wait(t: float) -> void:
	match _phase:
		WaitPhase.ANNOUNCE:
			if t - _phase_start >= timing.announce_s:
				_phase = WaitPhase.PROMPT
				_hinted = false
				_open(_current, t)
		WaitPhase.PROMPT:
			var open: CueJudge = _judges.get(_current)
			if open != null:
				open.update(t)
				if not _hinted and not open.is_resolved() and t - open.target >= timing.hint_after_s:
					_hinted = true
					cue_event.emit(_current, &"hint", {})
			_collect(t)
		WaitPhase.REST:
			if t - _phase_start >= timing.rest_s:
				if _current + 1 >= chart.cues.size():
					_finish()
				else:
					_announce_wait(_current + 1, t)


func _announce_wait(index: int, t: float) -> void:
	_current = index
	_phase = WaitPhase.ANNOUNCE
	_phase_start = t
	cue_announced.emit(index)


func _open(index: int, target: float) -> void:
	var opened := JudgeFactory.create(chart.cues[index], mode, timing, target, chart.seconds_per_beat())
	# Метод, а не лямбда: лямбда держала бы секвенсор, и пара секвенсор ↔ судья
	# не освобождалась бы при прерванном прохождении.
	opened.feedback.connect(_on_judge_feedback.bind(index))
	_judges[index] = opened
	cue_prompted.emit(index)


func _on_judge_feedback(event_name: StringName, data: Dictionary, index: int) -> void:
	cue_event.emit(index, event_name, data)


## Жест достаётся судье, которому он подходит: сначала по каналу, потом по близости
## к моменту подсказки.
func _pick_judge(ch: int, t: float) -> CueJudge:
	var best: CueJudge = null
	var best_score := INF
	for open: CueJudge in _judges.values():
		if not open.accepts_onset(ch, t):
			continue
		var score := absf(t - open.target) + (0.0 if open.matches_channel(ch) else 10.0)
		if score < best_score:
			best = open
			best_score = score
	return best


func _collect(t: float) -> void:
	for index: int in _judges.keys():
		var open: CueJudge = _judges[index]
		if not open.is_resolved():
			continue
		_judges.erase(index)
		_resolved[index] = true
		_resolved_count += 1
		run.add(index, chart.cues[index], open.result)
		cue_resolved.emit(index, open.result)
		if mode == Tempo.Mode.WAIT and index == _current:
			_phase = WaitPhase.REST
			_phase_start = t


func _finish() -> void:
	if _finished:
		return
	_finished = true
	finished.emit(run)
