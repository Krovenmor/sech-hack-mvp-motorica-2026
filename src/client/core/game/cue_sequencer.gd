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
## Отменённая подсказка дошла до своего анонса — вместо cue_announced.
signal cue_skipped(index: int)
## Жест, который не достался ни одному судье. offset — в Ритме смещение от доли подсказки,
## мимо которой он пришёл («рано» / «поздно»); NAN — жест ни к какой подсказке не относится.
signal stray_onset(ch: int, t: float, clean: bool, offset: float)
signal finished(run: RunResult)

enum WaitPhase { ANNOUNCE, PROMPT, REST }

## Ритм: судью открываем чуть раньше окна, чтобы не потерять ранний жест.
const OPEN_MARGIN_S := 0.05
## Ритм: анонс чуть раньше призыва, чтобы его звук успел запуститься с поправкой на задержку
## вывода, а не начинался уже срезанным.
const ANNOUNCE_AHEAD_S := 0.1
## Ритм: жест мимо окна ближе этого к доле подсказки считается ранним или поздним ответом на неё.
const STRAY_NEAR_S := 1.0

var chart: Chart
var mode: Tempo.Mode
var timing: Timing
var run: RunResult
## Ритм: сколько звучит записанный призыв до жеста (CallPhrase.lead). Анонс — не позже
## max(lead_beats, call_lead_s) до доли, чтобы призыв успел прозвучать целиком.
var call_lead_s := 0.0
## Optional absolute response times and timing windows supplied by the scene.
## Used when a musical grid marks whole phrases, with different recorded accents.
var cue_time_overrides := {}
var cue_timings := {}
## WAIT: presentation/audio of the previous answer must finish before the next cue.
var wait_rest_until := -INF

## Индекс подсказки → открытый, ещё не решённый судья.
var _judges := {}
var _resolved := {}
## Отменённые подсказки: не анонсируются, не судятся, в итог не идут.
var _skipped := {}
var _resolved_count := 0
var _started := false
var _finished := false
# Ритм
var _next_announce := 0
var _next_open := 0
## Индекс подсказки → смещение жеста мимо её окна, пришедшего до её итога (обычно раннего);
## попадёт в итог, если ответа так и не было.
var _early_strays := {}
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


## Ритм: за сколько до доли начинается призыв.
func call_lead() -> float:
	return maxf(chart.lead_beats * chart.seconds_per_beat(), call_lead_s)


## Момент ответа на подсказку. По подсказкам — её доля. По музыке — через response_delay
## после доли чарта.
func cue_time(index: int) -> float:
	return float(cue_time_overrides.get(index, chart.time_of(chart.cues[index].beat) + response_delay()))


## По музыке доля чарта — начало призыва, а жест (timing записанной фразы) — на доле сетки,
## ближайшей к концу призыва (call_lead_s): фраза, записанная в темпе трека, ложится слогами
## на доли, а её акцент — точно на долю. По подсказкам — 0.
func response_delay() -> float:
	if chart.sync != Chart.SYNC_MUSIC:
		return 0.0
	return roundf(call_lead_s / chart.seconds_per_beat()) * chart.seconds_per_beat()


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


## Отменить подсказку: персонажа нет на месте (например, кот ещё бегает). Она не
## анонсируется и не судится, в счёт не идёт — только в run.skipped. cue_skipped
## придёт в момент её анонса, а если анонс уже был — сразу.
func skip(index: int) -> void:
	if _finished or index < 0 or index >= chart.cues.size() or _resolved.has(index):
		return
	_skipped[index] = true
	_resolved[index] = true
	_resolved_count += 1
	_judges.erase(index)
	run.skipped += 1
	var announced := index < _next_announce if mode == Tempo.Mode.RHYTHM else index <= _current
	if announced:
		cue_skipped.emit(index)


func is_cue_skipped(index: int) -> bool:
	return _skipped.has(index)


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
		stray_onset.emit(ch, t, clean, _note_stray(ch, t))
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
	var lead := call_lead() + ANNOUNCE_AHEAD_S
	while _next_announce < count and t >= cue_time(_next_announce) - lead:
		if _skipped.has(_next_announce):
			cue_skipped.emit(_next_announce)
		else:
			cue_announced.emit(_next_announce)
		_next_announce += 1
	while _next_open < _next_announce:
		var next_timing: Timing = cue_timings.get(_next_open, timing)
		if t < cue_time(_next_open) - next_timing.good - OPEN_MARGIN_S:
			break
		if not _skipped.has(_next_open):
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
			if _skipped.has(_current):
				_phase = WaitPhase.REST
				_phase_start = t
			elif t - _phase_start >= timing.announce_s:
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
			if t - _phase_start >= timing.rest_s and t >= wait_rest_until:
				var next := _current + 1
				while next < chart.cues.size() and _skipped.has(next):
					cue_skipped.emit(next)
					next += 1
				if next >= chart.cues.size():
					_finish()
				else:
					_announce_wait(next, t)


func _announce_wait(index: int, t: float) -> void:
	wait_rest_until = -INF
	_current = index
	_phase = WaitPhase.ANNOUNCE
	_phase_start = t
	cue_announced.emit(index)


func _open(index: int, target: float) -> void:
	var cue_timing: Timing = cue_timings.get(index, timing)
	var opened := JudgeFactory.create(chart.cues[index], mode, cue_timing, target, chart.seconds_per_beat())
	# Метод, а не лямбда: лямбда держала бы секвенсор, и пара секвенсор ↔ судья
	# не освобождалась бы при прерванном прохождении.
	opened.feedback.connect(_on_judge_feedback.bind(index))
	_judges[index] = opened
	cue_prompted.emit(index)


func _on_judge_feedback(event_name: StringName, data: Dictionary, index: int) -> void:
	cue_event.emit(index, event_name, data)


## Ритм: смещение жеста мимо окна от доли ближайшей подсказки его канала, которая ещё ждёт
## ответа или осталась без него (NAN — такой нет). Оно же уходит в метрику stray_offset_s промаха:
## по ней видно, рано или поздно жмёт игрок.
func _note_stray(ch: int, t: float) -> float:
	if mode != Tempo.Mode.RHYTHM:
		return NAN
	var nearest := -1
	for index in chart.cues.size():
		if chart.cues[index].channel != ch or _skipped.has(index):
			continue
		var distance := absf(t - cue_time(index))
		if distance <= STRAY_NEAR_S and (nearest < 0 or distance < absf(t - cue_time(nearest))):
			nearest = index
	if nearest < 0:
		return NAN
	var offset := t - cue_time(nearest)
	var result := _result_of(nearest)
	if result == null:
		_early_strays[nearest] = offset
	elif result.error == &"no_input":
		if not result.metrics.has("stray_offset_s"):
			result.metrics["stray_offset_s"] = offset
	else:
		return NAN  # подсказка уже отвечена — это просто лишний жест
	return offset


func _result_of(index: int) -> CueResult:
	for entry: Dictionary in run.entries:
		if entry.index == index:
			return entry.result
	return null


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
		if open.result.error == &"no_input" and _early_strays.has(index):
			open.result.metrics["stray_offset_s"] = _early_strays[index]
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
