extends TestCase

const RHYTHM := Tempo.Mode.RHYTHM
const WAIT := Tempo.Mode.WAIT
const PERFECT := CueResult.Grade.PERFECT
const GOOD := CueResult.Grade.GOOD
const MISS := CueResult.Grade.MISS

var events: Array[StringName] = []


func _cue(data: Dictionary) -> Cue:
	var errors: Array[String] = []
	var full := {"beat": 0}
	full.merge(data)
	var cue := Cue.from_dict(full, errors, "test")
	assert_true(errors.is_empty(), "подсказка корректна: %s" % [errors])
	return cue


func _judge(data: Dictionary, mode: Tempo.Mode, target: float = 10.0) -> CueJudge:
	events.clear()
	var judge := JudgeFactory.create(_cue(data), mode, Timing.new(), target, 0.6)
	judge.feedback.connect(func(event_name: StringName, _data: Dictionary) -> void: events.append(event_name))
	return judge


func _levels(ch: int, value: float) -> PackedFloat32Array:
	var levels := PackedFloat32Array([0.0, 0.0])
	levels[ch] = value
	return levels


## Подаёт уровень канала кадрами по 10 мс на отрезке [from, to).
func _hold_level(judge: CueJudge, ch: int, value: float, from: float, to: float) -> void:
	var t := from
	while t < to and not judge.is_resolved():
		judge.on_levels(t, _levels(ch, value))
		t += 0.01


func _check(judge: CueJudge, grade: CueResult.Grade, error: StringName = &"") -> void:
	assert_true(judge.is_resolved(), "подсказка решена")
	if judge.is_resolved():
		assert_eq(judge.result.grade, grade, "оценка")
		assert_eq(judge.result.error, error, "причина")


# --- Тап ---

func test_tap_rhythm_grades_by_offset() -> void:
	var perfect := _judge({"gesture": "tap", "ch": "A"}, RHYTHM)
	perfect.on_onset(Emg.A, 10.05, true, 0.9)
	_check(perfect, PERFECT)
	assert_near(perfect.result.metrics.offset_s, 0.05, 1e-6, "отклонение записано")
	var good := _judge({"gesture": "tap", "ch": "A"}, RHYTHM)
	good.on_onset(Emg.A, 9.85, true, 0.9)
	_check(good, GOOD)


func test_tap_rhythm_late_side_is_wider() -> void:
	var timing := Timing.new()
	assert_true(timing.perfect_late > timing.perfect and timing.good_late > timing.good, "на звук жмут позже — позднее окно шире")
	var slightly_late := _judge({"gesture": "tap", "ch": "A"}, RHYTHM)
	slightly_late.on_onset(Emg.A, 10.0 + timing.perfect_late - 0.01, true, 0.9)
	_check(slightly_late, PERFECT)
	var late := _judge({"gesture": "tap", "ch": "A"}, RHYTHM)
	assert_true(late.accepts_onset(Emg.A, 10.0 + timing.good_late - 0.01), "позднее окно")
	assert_true(not late.accepts_onset(Emg.A, 10.0 - timing.good - 0.01), "раннее окно уже")
	late.on_onset(Emg.A, 10.0 + timing.good_late - 0.01, true, 0.9)
	_check(late, GOOD)


func test_tap_rhythm_misses() -> void:
	var wrong := _judge({"gesture": "tap", "ch": "A"}, RHYTHM)
	wrong.on_onset(Emg.B, 10.0, true, 0.9)
	_check(wrong, MISS, &"wrong_channel")
	var late := _judge({"gesture": "tap", "ch": "A"}, RHYTHM)
	assert_true(not late.accepts_onset(Emg.A, 10.35), "вне окна жест не принимается")
	late.update(10.31)
	_check(late, MISS, &"no_input")


func test_tap_coactivation_is_good_and_side_channel_ignored() -> void:
	var judge := _judge({"gesture": "tap", "ch": "A"}, RHYTHM)
	judge.on_onset(Emg.B, 10.0, false, 0.4)
	assert_true(not judge.is_resolved(), "неосновной канал коконтракции — не ошибка")
	judge.on_onset(Emg.A, 10.0, false, 0.6)
	_check(judge, GOOD, &"coactivation")


func test_tap_wait_first_clean_try_is_perfect() -> void:
	var judge := _judge({"gesture": "tap", "ch": "B"}, WAIT)
	judge.on_onset(Emg.B, 13.5, true, 0.9)
	_check(judge, PERFECT)
	assert_near(judge.result.metrics.reaction_s, 3.5, 1e-6, "реакция записана, но не штрафуется")


func test_tap_wait_retry_after_wrong_gesture() -> void:
	var judge := _judge({"gesture": "tap", "ch": "B"}, WAIT)
	judge.on_onset(Emg.A, 11.0, true, 0.9)
	assert_true(not judge.is_resolved(), "в Ожидании ошибка — повод попробовать ещё")
	assert_items(events, [&"attempt_failed"])
	judge.on_onset(Emg.B, 12.0, true, 0.9)
	_check(judge, GOOD, &"wrong_channel")
	assert_eq(judge.result.failed_attempts, 1)


func test_tap_wait_misses_after_max_attempts() -> void:
	var judge := _judge({"gesture": "tap", "ch": "B"}, WAIT)
	for i in Timing.new().max_attempts:
		judge.on_onset(Emg.A, 11.0 + i, true, 0.9)
	_check(judge, MISS, &"wrong_channel")


# --- Удержание ---

func test_hold_rhythm_release_on_signal_is_perfect() -> void:
	var judge := _judge({"gesture": "hold", "ch": "A", "hold_beats": 2}, RHYTHM)
	judge.on_onset(Emg.A, 10.0, true, 0.9)
	_hold_level(judge, Emg.A, 0.6, 10.0, 11.2)
	judge.update(11.2)
	assert_true(&"release_now" in events, "сигнал отпустить через 2 доли")
	judge.on_release(Emg.A, 11.25, 1.25, 0.6)
	_check(judge, PERFECT)


func test_hold_rhythm_early_and_late_release() -> void:
	var early := _judge({"gesture": "hold", "ch": "A", "hold_beats": 2}, RHYTHM)
	early.on_onset(Emg.A, 10.0, true, 0.9)
	early.on_release(Emg.A, 10.5, 0.5, 0.6)
	_check(early, MISS, &"early_release")
	var late := _judge({"gesture": "hold", "ch": "A", "hold_beats": 2}, RHYTHM)
	late.on_onset(Emg.A, 10.0, true, 0.9)
	late.on_release(Emg.A, 11.6, 1.6, 0.6)
	_check(late, GOOD, &"late_release")


func test_hold_rhythm_over_hold_misses() -> void:
	var judge := _judge({"gesture": "hold", "ch": "A", "hold_beats": 2}, RHYTHM)
	judge.on_onset(Emg.A, 10.0, true, 0.9)
	var timing := Timing.new()
	judge.update(11.2 + timing.good_late + timing.late_release + 0.01)
	_check(judge, MISS, &"over_hold")


func test_hold_dip_downgrades_to_good() -> void:
	var judge := _judge({"gesture": "hold", "ch": "A", "hold_beats": 2}, RHYTHM)
	judge.on_onset(Emg.A, 10.0, true, 0.9)
	_hold_level(judge, Emg.A, 0.6, 10.0, 10.5)
	_hold_level(judge, Emg.A, 0.15, 10.5, 10.6)
	_hold_level(judge, Emg.A, 0.6, 10.6, 11.2)
	assert_true(&"dip" in events, "провал замечен")
	judge.on_release(Emg.A, 11.2, 1.2, 0.6)
	_check(judge, GOOD, &"unstable")


func test_hold_release_fall_is_not_dip() -> void:
	var judge := _judge({"gesture": "hold", "ch": "A", "hold_beats": 2}, RHYTHM)
	judge.on_onset(Emg.A, 10.0, true, 0.9)
	_hold_level(judge, Emg.A, 0.6, 10.0, 11.2)
	# Уровень при отпускании проходит порог удержания раньше порога выключения.
	_hold_level(judge, Emg.A, 0.15, 11.2, 11.23)
	judge.on_release(Emg.A, 11.23, 1.23, 0.6)
	assert_true(not (&"dip" in events), "спад при отпускании — не провал")
	_check(judge, PERFECT)


func test_hold_wait_reacts_to_release_signal() -> void:
	var judge := _judge({"gesture": "hold", "ch": "A", "hold_s": 1.0}, WAIT)
	judge.on_onset(Emg.A, 12.0, true, 0.9)
	judge.update(13.0)
	assert_true(&"release_now" in events, "сигнал отпустить через hold_s после начала")
	judge.on_release(Emg.A, 13.3, 1.3, 0.6)
	_check(judge, PERFECT)
	assert_near(judge.result.metrics.reaction_s, 0.3, 1e-6, "реакция на сигнал")


func test_hold_late_after_marks_end_of_perfect_release() -> void:
	var timing := Timing.new()
	var wait := _judge({"gesture": "hold", "ch": "A", "hold_s": 1.0}, WAIT) as HoldJudge
	wait.on_onset(Emg.A, 12.0, true, 0.9)
	assert_near(wait.late_after(), 13.0 + timing.wait_release_perfect, 1e-6, "Ожидание: сигнал + окно «Отлично»")
	var rhythm := _judge({"gesture": "hold", "ch": "A", "hold_beats": 2}, RHYTHM) as HoldJudge
	rhythm.on_onset(Emg.A, 10.0, true, 0.9)
	assert_near(rhythm.late_after(), 11.2 + timing.good_late, 1e-6, "Ритм: доля отпускания + позднее окно «Хорошо»")
	rhythm.on_release(Emg.A, 11.2 + timing.good_late + 0.3, 1.5, 0.6)
	_check(rhythm, GOOD, &"late_release")


func test_hold_wait_early_release_retries() -> void:
	var judge := _judge({"gesture": "hold", "ch": "A", "hold_s": 1.0}, WAIT)
	judge.on_onset(Emg.A, 12.0, true, 0.9)
	judge.on_release(Emg.A, 12.4, 0.4, 0.6)
	assert_true(not judge.is_resolved(), "рано отпустил — новая попытка")
	assert_true(judge.accepts_onset(Emg.A, 13.0), "ждём нового начала")
	judge.on_onset(Emg.A, 13.0, true, 0.9)
	judge.on_release(Emg.A, 14.1, 1.1, 0.6)
	_check(judge, GOOD, &"early_release")


func test_hold_wait_over_hold_is_failed_attempt() -> void:
	var judge := _judge({"gesture": "hold", "ch": "A", "hold_s": 1.0}, WAIT)
	judge.on_onset(Emg.A, 12.0, true, 0.9)
	var timing := Timing.new()
	judge.update(13.0 + timing.wait_release_good + timing.over_hold_grace + 0.01)
	assert_true(not judge.is_resolved(), "передержал — ещё не конец")
	assert_true(&"attempt_failed" in events, "передержка — неудачная попытка")
	assert_true(not judge.wants_release(Emg.A), "отпускание после передержки не судится")


# --- Градация ---

func test_grade_dwell_in_zone_is_perfect() -> void:
	var judge := _judge({"gesture": "grade", "ch": "B", "zone": [0.45, 0.75]}, RHYTHM)
	judge.on_onset(Emg.B, 10.02, true, 0.9)
	_hold_level(judge, Emg.B, 0.6, 10.02, 10.6)
	_check(judge, PERFECT)
	assert_near(judge.result.metrics.mean_level, 0.6, 1e-4, "средний уровень записан")


func test_grade_overshoot_is_good() -> void:
	var judge := _judge({"gesture": "grade", "ch": "A", "zone": [0.45, 0.75]}, RHYTHM)
	judge.on_onset(Emg.A, 10.0, true, 0.9)
	_hold_level(judge, Emg.A, 0.9, 10.0, 10.1)
	_hold_level(judge, Emg.A, 0.6, 10.1, 10.8)
	_check(judge, GOOD, &"overshoot")


func test_grade_near_zone_is_good_far_is_miss() -> void:
	var near := _judge({"gesture": "grade", "ch": "A", "zone": [0.45, 0.75]}, RHYTHM)
	near.on_onset(Emg.A, 10.0, true, 0.9)
	_hold_level(near, Emg.A, 0.35, 10.0, 10.6)
	near.on_release(Emg.A, 10.6, 0.6, 0.35)
	_check(near, GOOD, &"near_zone")
	var under := _judge({"gesture": "grade", "ch": "A", "zone": [0.45, 0.75]}, RHYTHM)
	under.on_onset(Emg.A, 10.0, true, 0.9)
	_hold_level(under, Emg.A, 0.25, 10.0, 10.6)
	under.on_release(Emg.A, 10.6, 0.6, 0.25)
	_check(under, MISS, &"under")


func test_grade_rhythm_times_out() -> void:
	var judge := _judge({"gesture": "grade", "ch": "A", "zone": [0.45, 0.75]}, RHYTHM)
	judge.on_onset(Emg.A, 10.0, true, 0.9)
	_hold_level(judge, Emg.A, 1.0, 10.0, 10.5)
	judge.update(11.1)
	_check(judge, MISS, &"over")


func test_grade_wait_retry_then_success() -> void:
	var judge := _judge({"gesture": "grade", "ch": "A", "zone": [0.2, 0.45]}, WAIT)
	judge.on_onset(Emg.A, 11.0, true, 0.9)
	_hold_level(judge, Emg.A, 0.95, 11.0, 11.5)
	judge.on_release(Emg.A, 11.5, 0.5, 0.95)
	assert_true(not judge.is_resolved(), "мимо зоны — новая попытка")
	judge.on_onset(Emg.A, 12.0, true, 0.9)
	_hold_level(judge, Emg.A, 0.35, 12.0, 12.6)
	_check(judge, GOOD, &"over")


func test_window_peak_is_recorded() -> void:
	var judge := _judge({"gesture": "tap", "ch": "A"}, RHYTHM)
	judge.observe(PackedFloat32Array([0.15, 0.4]))
	judge.observe(PackedFloat32Array([0.12, 0.0]))
	judge.update(10.31)
	_check(judge, MISS, &"no_input")
	assert_near(judge.result.metrics.window_peak, 0.15, 1e-6, "пик своего канала, пока подсказка открыта")


# --- Ловушка ---

func test_trap_rhythm() -> void:
	var quiet := _judge({"gesture": "none"}, RHYTHM)
	quiet.update(10.31)
	_check(quiet, PERFECT)
	var caught := _judge({"gesture": "none"}, RHYTHM)
	assert_true(caught.accepts_onset(Emg.B, 10.1), "ловушка ловит любой канал")
	caught.on_onset(Emg.B, 10.1, true, 0.9)
	_check(caught, MISS, &"trap")


func test_trap_wait_lasts_trap_s() -> void:
	var judge := _judge({"gesture": "none"}, WAIT)
	judge.update(11.0)
	assert_true(not judge.is_resolved(), "ловушка ещё идёт")
	judge.update(11.6)
	_check(judge, PERFECT)
