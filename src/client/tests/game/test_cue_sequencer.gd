extends TestCase

var announced: Array[int] = []
var prompted: Array[int] = []
var resolved: Array[int] = []
var cue_events: Array[StringName] = []
var finished_run: RunResult
var skipped: Array[int] = []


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
	seq.cue_skipped.connect(func(i: int) -> void: skipped.append(i))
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
	_advance(seq, 0.0, 0.85)
	assert_eq(announced.size(), 0, "анонс за lead_beats (и чуть раньше — под первый слог) до подсказки")
	_advance(seq, 0.86, 2.0)
	assert_items(announced, [0])
	assert_items(prompted, [0], "судья открыт к окну")
	seq.on_onset(Emg.A, 2.02, true, 0.9)
	_advance(seq, 2.01, 4.05)
	seq.on_onset(Emg.B, 4.2, true, 0.9)
	seq.on_onset(Emg.A, 5.0, true, 0.9)
	seq.on_onset(Emg.B, 5.1, false, 0.3)
	_advance(seq, 4.06, 6.5)
	assert_items(resolved, [0, 1, 2], "все подсказки решены по порядку")
	assert_true(seq.is_finished(), "прохождение закончено")
	assert_true(finished_run != null, "итог отдан")
	assert_eq(finished_run.count(CueResult.Grade.PERFECT), 2, "тап A и ловушка")
	assert_eq(finished_run.count(CueResult.Grade.GOOD), 1, "тап B на 200 мс позже — ещё «Хорошо»")
	assert_eq(finished_run.false_activations, 1, "лишний чистый жест считается, наводка — нет")


func test_music_chart_beat_is_call_start() -> void:
	var chart := Chart.from_dict({"id": "seq", "minigame": "test", "bpm": 60, "offset_s": 0.5, "sync": "music",
		"cues": [{"beat": 2, "gesture": "tap", "ch": "A"}]})
	var seq := CueSequencer.new(chart, Tempo.Mode.RHYTHM, Timing.new())
	seq.call_lead_s = 0.8
	assert_near(seq.cue_time(0), 3.5, 1e-6, "призыв с доли 2 (2,5 с) длиной 0,8 с — жест на ближайшей доле, 3")
	seq.call_lead_s = 1.6
	assert_near(seq.cue_time(0), 4.5, 1e-6, "призыв 1,6 с — жест через 2 доли")
	chart.sync = Chart.SYNC_CUES
	assert_near(seq.cue_time(0), 2.5, 1e-6, "по подсказкам ответ — на доле")


func test_rhythm_stray_is_early_or_late_for_nearest_cue() -> void:
	var seq := _sequencer([
		{"beat": 2, "gesture": "tap", "ch": "A"},
		{"beat": 5, "gesture": "tap", "ch": "A"},
		{"beat": 8, "gesture": "tap", "ch": "A"},
	], Tempo.Mode.RHYTHM)
	var offsets: Array[float] = []
	seq.stray_onset.connect(func(_ch: int, _t: float, _clean: bool, offset: float) -> void: offsets.append(offset))
	seq.start(0.0)
	_advance(seq, 0.0, 2.5)
	seq.on_onset(Emg.A, 2.45, true, 0.9)  # окно первой уже закрылось
	_advance(seq, 2.5, 4.5)
	seq.on_onset(Emg.A, 4.6, true, 0.9)  # вторая ещё не открыта
	_advance(seq, 4.6, 8.0)
	seq.on_onset(Emg.A, 8.0, true, 0.9)
	seq.on_onset(Emg.A, 8.4, true, 0.9)  # третья уже отвечена
	_advance(seq, 8.0, 9.0)
	assert_eq(offsets.size(), 3)
	assert_near(offsets[0], 0.45, 1e-6, "поздно")
	assert_near(offsets[1], -0.4, 1e-6, "рано")
	assert_true(is_nan(offsets[2]), "после ответа — просто лишний жест")
	var stray := seq.run.entries.map(func(entry: Dictionary) -> float: return entry.result.metrics.get("stray_offset_s", INF))
	assert_near(stray[0], 0.45, 1e-6, "поздний жест записан в промах")
	assert_near(stray[1], -0.4, 1e-6, "ранний жест записан в промах")
	assert_eq(stray[2], INF, "у попадания нет")


func test_rhythm_long_call_is_announced_earlier() -> void:
	var seq := _sequencer([{"beat": 4, "gesture": "tap", "ch": "A"}], Tempo.Mode.RHYTHM)
	seq.call_lead_s = 2.5  # записанный призыв длиннее lead_beats (1 с)
	assert_near(seq.call_lead(), 2.5, 1e-6)
	seq.start(0.0)
	_advance(seq, 0.0, 1.35)
	assert_eq(announced.size(), 0)
	_advance(seq, 1.36, 1.45)
	assert_items(announced, [0], "анонс за call_lead_s и запас до доли")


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


func test_rhythm_skipped_cue_is_not_judged() -> void:
	var seq := _sequencer([
		{"beat": 2, "gesture": "tap", "ch": "A"},
		{"beat": 4, "gesture": "tap", "ch": "B"},
		{"beat": 6, "gesture": "tap", "ch": "A"},
	], Tempo.Mode.RHYTHM)
	seq.start(0.0)
	_advance(seq, 0.0, 1.9)
	seq.skip(1)
	assert_true(seq.is_cue_skipped(1) and seq.is_cue_resolved(1), "отменённая — решена и помечена")
	seq.on_onset(Emg.A, 2.0, true, 0.9)
	_advance(seq, 1.91, 5.5)
	assert_items(skipped, [1], "отмена доходит до момента анонса")
	assert_items(announced, [0, 2], "отменённая не анонсируется")
	assert_true(seq.judge(1) == null, "и не открывается")
	_advance(seq, 5.51, 5.99)
	seq.on_onset(Emg.A, 6.0, true, 0.9)
	_advance(seq, 6.0, 6.5)
	assert_true(seq.is_finished(), "прохождение заканчивается без отменённой")
	assert_eq(finished_run.entries.size(), 2, "в итоге только судимые подсказки")
	assert_eq(finished_run.skipped, 1)
	assert_eq(finished_run.rating(), RunResult.Rating.PERFECT, "отмена не портит оценку")


func test_skip_after_announce_reports_immediately() -> void:
	var seq := _sequencer([
		{"beat": 2, "gesture": "tap", "ch": "A"},
		{"beat": 3, "gesture": "tap", "ch": "B"},
	], Tempo.Mode.RHYTHM)
	seq.start(0.0)
	_advance(seq, 0.0, 2.05)
	assert_items(announced, [0, 1], "вторая уже анонсирована")
	seq.skip(1)
	assert_items(skipped, [1], "отмена уже анонсированной — сразу")
	_advance(seq, 2.06, 3.5)
	assert_true(seq.judge(1) == null, "окно отменённой не открывается")


func test_wait_skipped_cue_is_passed_over() -> void:
	var seq := _sequencer([
		{"beat": 0, "gesture": "tap", "ch": "A"},
		{"beat": 1, "gesture": "tap", "ch": "B"},
		{"beat": 2, "gesture": "tap", "ch": "A"},
	], Tempo.Mode.WAIT)
	var timing := Timing.new()
	seq.start(0.0)
	_advance(seq, 0.0, timing.announce_s + 0.02)
	seq.skip(1)
	seq.on_onset(Emg.A, 1.0, true, 0.9)
	_advance(seq, 1.0, 1.0 + timing.rest_s + 0.02)
	assert_items(skipped, [1], "после отдыха — отмена вместо анонса")
	assert_items(announced, [0, 2], "сразу следующая подсказка")
	_advance(seq, 1.0 + timing.rest_s + 0.03, 1.0 + timing.rest_s + timing.announce_s + 0.1)
	seq.on_onset(Emg.A, 3.0, true, 0.9)
	_advance(seq, 3.0, 3.0 + timing.rest_s + 0.05)
	assert_true(seq.is_finished())
	assert_eq(finished_run.entries.size(), 2)
	assert_eq(finished_run.skipped, 1)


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


func test_recorded_phrase_response_preserves_full_late_window() -> void:
	var seq := _sequencer([
		{"beat": 2, "gesture": "tap", "ch": "A"},
		{"beat": 7, "gesture": "tap", "ch": "B"},
		{"beat": 12, "gesture": "tap", "ch": "A"},
	], Tempo.Mode.RHYTHM)
	seq.cue_time_overrides = {0: 3.8, 1: 8.6, 2: 13.4}
	for index in 3:
		var window := Timing.new()
		window.tap_confirmation_s = 0.067
		seq.cue_timings[index] = window
	seq.start(0.0)
	_advance(seq, 0.0, 3.86)
	seq.on_onset(Emg.A, 3.8, true, 1.0)
	assert_eq(seq.run.count(CueResult.Grade.PERFECT), 1, "on the note stays perfect after confirmation")
	_advance(seq, 3.86, 8.86)
	seq.on_onset(Emg.B, 8.8, true, 1.0)
	assert_eq(seq.run.count(CueResult.Grade.GOOD), 1, "+200 ms is inside the full late window")
	_advance(seq, 8.86, 13.74)
	assert_true(seq.judge(2) != null, "no-input decision waits for recognition confirmation")
	seq.update(13.78)
	assert_eq(seq.run.count(CueResult.Grade.MISS), 1, "no input fails once after the complete window")


func test_wait_next_cue_waits_for_presentation() -> void:
	var seq := _sequencer([
		{"beat": 2, "gesture": "tap", "ch": "A"},
		{"beat": 4, "gesture": "tap", "ch": "B"},
	], Tempo.Mode.WAIT)
	seq.start(0.0)
	seq.update(0.7)
	seq.wait_rest_until = 5.0
	seq.on_onset(Emg.A, 0.8, true, 1.0)
	_advance(seq, 0.8, 4.9)
	assert_items(announced, [0], "the outgoing character and ending get time to finish")
	seq.update(5.0)
	assert_items(announced, [0, 1])


func test_tap_confirmation_after_onset_window() -> void:
	var seq := _sequencer([{"beat": 2, "gesture": "tap", "ch": "A"}], Tempo.Mode.RHYTHM)
	var window := Timing.new()
	window.good = 0.4
	window.good_late = 0.02
	window.tap_confirmation_s = 0.05
	seq.cue_timings[0] = window
	seq.start(0.0)
	seq.update(1.61)
	assert_true(seq.judge(0) != null, "per-cue early window opens in full")
	seq.update(2.06)
	assert_true(seq.judge(0) != null, "wait for confirmation of an onset inside the window")
	seq.on_onset(Emg.A, 2.01, true, 1.0)
	assert_eq(seq.run.count(CueResult.Grade.PERFECT), 1, "judge uses onset time, not confirmation time")
