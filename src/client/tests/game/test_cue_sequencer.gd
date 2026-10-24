extends TestCase

var announced: Array[int] = []
var prompted: Array[int] = []
var resolved: Array[int] = []
var cue_events: Array[StringName] = []
var finished_run: RunResult


## 60 BPM: доля = секунда, время подсказки = её beat.
func _sequencer(cues: Array, mode: Tempo.Mode) -> CueSequencer:
	var chart := Chart.from_dict({"id": "seq", "minigame": "test", "bpm": 60, "lead_beats": 1, "cues": cues})
	assert_true(chart.is_valid(), "чарт корректен: %s" % [chart.errors])
	var seq := CueSequencer.new(chart, mode, Timing.new())
	seq.cue_announced.connect(func(i: int) -> void: announced.append(i))
	seq.cue_prompted.connect(func(i: int) -> void: prompted.append(i))
	seq.cue_resolved.connect(func(i: int, _r: CueResult) -> void: resolved.append(i))
	seq.cue_event.connect(func(_i: int, event_name: StringName, _d: Dictionary) -> void: cue_events.append(event_name))
	seq.finished.connect(func(run: RunResult) -> void: finished_run = run)
	return seq


func _advance(seq: CueSequencer, from: float, to: float) -> void:
	var t := from
	while t <= to:
		seq.update(t)
		t += 0.01


func test_rhythm_run() -> void:
	var seq := _sequencer([
		{"beat": 2, "gesture": "tap", "ch": "A"},
		{"beat": 4, "gesture": "tap", "ch": "B"},
		{"beat": 6, "gesture": "none"},
	], Tempo.Mode.RHYTHM)
	seq.start(0.0)
	_advance(seq, 0.0, 0.95)
	assert_eq(announced.size(), 0, "анонс за lead_beats до подсказки")
	_advance(seq, 0.96, 2.0)
	assert_items(announced, [0])
	assert_items(prompted, [0], "судья открыт к окну")
	seq.on_onset(Emg.A, 2.02, true, 0.9)
	_advance(seq, 2.01, 4.05)
	seq.on_onset(Emg.B, 4.1, true, 0.9)
	seq.on_onset(Emg.A, 5.0, true, 0.9)
	seq.on_onset(Emg.B, 5.1, false, 0.3)
	_advance(seq, 4.06, 6.5)
	assert_items(resolved, [0, 1, 2], "все подсказки решены по порядку")
	assert_true(seq.is_finished(), "прохождение закончено")
	assert_true(finished_run != null, "итог отдан")
	assert_eq(finished_run.count(CueResult.Grade.PERFECT), 2, "тап A и ловушка")
	assert_eq(finished_run.count(CueResult.Grade.GOOD), 1, "тап B на 100 мс позже")
	assert_eq(finished_run.false_activations, 1, "лишний чистый жест считается, наводка — нет")


func test_rhythm_missed_cue_is_resolved_by_time() -> void:
	var seq := _sequencer([{"beat": 2, "gesture": "tap", "ch": "A"}], Tempo.Mode.RHYTHM)
	seq.start(0.0)
	_advance(seq, 0.0, 2.5)
	assert_true(seq.is_finished())
	assert_eq(finished_run.count(CueResult.Grade.MISS), 1)


func test_wait_run_is_sequential() -> void:
	var seq := _sequencer([
		{"beat": 0, "gesture": "tap", "ch": "A"},
		{"beat": 1, "gesture": "tap", "ch": "B"},
	], Tempo.Mode.WAIT)
	var timing := Timing.new()
	seq.start(0.0)
	assert_items(announced, [0], "первая подсказка анонсирована сразу")
	_advance(seq, 0.0, timing.announce_s - 0.05)
	assert_eq(prompted.size(), 0, "до конца анонса подсказка закрыта")
	seq.on_onset(Emg.A, 0.3, true, 0.9)
	assert_eq(seq.run.false_activations, 1, "жест во время анонса — фальстарт")
	_advance(seq, timing.announce_s - 0.04, 5.0)
	assert_items(prompted, [0], "игра ждёт жест сколько нужно")
	seq.on_onset(Emg.A, 5.0, true, 0.9)
	assert_items(resolved, [0])
	_advance(seq, 5.0, 5.0 + timing.rest_s + timing.announce_s + 0.05)
	assert_items(announced, [0, 1], "после отдыха — следующая подсказка")
	assert_items(prompted, [0, 1])
	seq.on_onset(Emg.B, 7.0, true, 0.9)
	_advance(seq, 7.0, 7.0 + timing.rest_s + 0.05)
	assert_true(seq.is_finished(), "после последней подсказки и отдыха — конец")
	assert_eq(finished_run.count(CueResult.Grade.PERFECT), 2)


func test_awaiting_prompt() -> void:
	var wait := _sequencer([{"beat": 0, "gesture": "tap", "ch": "A"}], Tempo.Mode.WAIT)
	assert_true(not wait.awaiting_prompt(), "до старта — нет")
	wait.start(0.0)
	assert_true(wait.awaiting_prompt(), "Ожидание: анонс идёт, подсказка закрыта")
	_advance(wait, 0.0, Timing.new().announce_s + 0.02)
	assert_true(not wait.awaiting_prompt(), "подсказка открылась")
	var rhythm := _sequencer([{"beat": 2, "gesture": "tap", "ch": "A"}], Tempo.Mode.RHYTHM)
	rhythm.start(0.0)
	_advance(rhythm, 0.0, 1.5)
	assert_true(rhythm.awaiting_prompt(), "Ритм: призыв звучит, окно ещё не открыто")
	_advance(rhythm, 1.5, 1.9)
	assert_true(not rhythm.awaiting_prompt(), "окно открыто")


func test_wait_hint_after_long_idle() -> void:
	var seq := _sequencer([{"beat": 0, "gesture": "tap", "ch": "A"}], Tempo.Mode.WAIT)
	var timing := Timing.new()
	seq.start(0.0)
	_advance(seq, 0.0, timing.announce_s + timing.hint_after_s + 0.1)
	assert_true(&"hint" in cue_events, "после долгого ожидания — подсказка")
	assert_true(not seq.is_finished(), "но подсказка всё ещё ждёт")
