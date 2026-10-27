extends TestCase

const REST := 0.05
const SQUEEZE := 0.85
const OPEN := 0.5
## Сколько B поднимается, когда жмёшь A.
const LEAK := 0.08

var _rng := RandomNumberGenerator.new()


## Игрок делает, что просят, но первые lazy попыток сжать A пропускает.
func _run(flow: CalibrationFlow, lazy: int = 0) -> void:
	_rng.seed = 3
	var attempts := [0]
	flow.step_started.connect(func(_index: int) -> void:
		if flow.step().kind == CalibrationFlow.Kind.HOLD and flow.step().ch == Emg.A:
			attempts[0] += 1
	)
	var t := 0.0
	while not flow.is_done() and t < 120.0:
		var step := flow.step()
		var values := PackedFloat32Array([REST + _rng.randfn(0.0, 0.004), REST + _rng.randfn(0.0, 0.004)])
		var skipping: bool = step.ch == Emg.A and attempts[0] <= lazy
		if step.kind == CalibrationFlow.Kind.HOLD and not skipping and flow.progress(t) > 0.1:
			values[step.ch] = SQUEEZE if step.ch == Emg.A else OPEN
			if step.ch == Emg.A:
				values[Emg.B] += LEAK
		flow.feed(t, values)
		t += 0.01


func test_quick_calibration_builds_from_steps() -> void:
	var previous := EmgCalibration.uniform(REST, 0.004, 0.8)
	var flow := CalibrationFlow.new(previous)
	assert_true(not flow.primary, "есть прошлая — быстрая")
	assert_eq(flow.steps.size(), 1 + 2 * 2 * 2 - 1, "покой, по 2 сжатия и разжатия с отдыхом между")
	var results := []
	flow.finished.connect(func(cal: EmgCalibration) -> void: results.append(cal))
	_run(flow)
	assert_eq(results.size(), 1, "калибровка закончилась")
	var cal := flow.calibration
	assert_near(cal.rest_mean[Emg.A], REST, 0.003, "покой A")
	assert_near(cal.mvc[Emg.A], SQUEEZE, 0.01, "MVC A")
	assert_near(cal.mvc[Emg.B], OPEN, 0.01, "MVC B — по раскрытию, не по наводке")
	assert_near(cal.crosstalk[Emg.A], LEAK / (OPEN - REST), 0.03, "наводка A → B — доля размаха B")
	assert_near(cal.crosstalk[Emg.B], 0.0, 0.02, "B на A не наводит")
	assert_near(flow.change(Emg.A), (SQUEEZE - REST) / 0.8 - 1.0, 0.02, "сравнение с прошлым разом")
	assert_items(flow.changed_channels(), [Emg.B], "B ослаб больше чем на 30 % (0,8 → 0,45)")


func test_primary_calibration_is_longer() -> void:
	var flow := CalibrationFlow.new()
	assert_true(flow.primary, "прошлой нет — первичная")
	assert_eq(flow.steps[0].duration, CalibrationFlow.REST_S[true])
	assert_eq(flow.steps.size(), 1 + 2 * 3 * 2 - 1, "по 3 повтора")
	_run(flow)
	assert_true(flow.calibration != null)
	assert_true(is_nan(flow.change(Emg.A)), "сравнить не с чем")


func test_missed_squeeze_is_retried() -> void:
	var flow := CalibrationFlow.new(EmgCalibration.uniform(REST, 0.004, 0.8))
	var retried := []
	flow.step_retried.connect(func(index: int) -> void: retried.append(index))
	_run(flow, 1)
	assert_items(retried, [1], "первое сжатие A повторили")
	assert_true(flow.calibration != null, "после повтора калибровка закончилась")


func test_fails_after_retries() -> void:
	var flow := CalibrationFlow.new(EmgCalibration.uniform(REST, 0.004, 0.8))
	var failed := []
	flow.failed.connect(func(index: int) -> void: failed.append(index))
	_run(flow, CalibrationFlow.MAX_RETRIES + 1)
	assert_items(failed, [1], "сдались на первом сжатии")
	assert_true(flow.is_done() and flow.calibration == null)


func test_calibration_keeps_crosstalk() -> void:
	var cal := EmgCalibration.uniform(0.1, 0.01)
	cal.crosstalk = PackedFloat32Array([0.2, 0.05])
	var copy := EmgCalibration.from_dict(cal.to_dict())
	assert_near(copy.crosstalk[Emg.A], 0.2, 1e-6)
	assert_near(EmgCalibration.from_dict({}).crosstalk[Emg.B], 0.0, 1e-6, "старые записи без наводки")


## Плановая перекалибровка: первичная по длине, но с прошлой — для сравнения силы.
func test_planned_calibration_is_primary_with_previous() -> void:
	var previous := EmgCalibration.uniform(REST, 0.004, 0.8)
	var flow := CalibrationFlow.new(previous, true)
	assert_true(flow.primary, "плановая — первичная по шагам")
	assert_eq(flow.steps.size(), CalibrationFlow.new().steps.size())
	_run(flow)
	assert_true(not is_nan(flow.change(Emg.A)), "сила сравнивается с прошлым разом")


func test_need_by_stage_and_age() -> void:
	var now := 1_000_000_000
	var fresh := {"measured_unix": now - 10 * 86400}
	var old := {"measured_unix": now - (CalibrationFlow.RECALIBRATE_DAYS + 1) * 86400}
	assert_eq(CalibrationFlow.need({}, now), CalibrationFlow.Need.PRIMARY, "калибровки нет — первичная")
	assert_eq(CalibrationFlow.need(fresh, now), CalibrationFlow.Need.QUICK)
	assert_eq(CalibrationFlow.need(old, now), CalibrationFlow.Need.PRIMARY, "пора плановой")
	assert_eq(CalibrationFlow.need({"mvc": [0.8, 0.8]}, now), CalibrationFlow.Need.QUICK, "без отметки времени возраст неизвестен")
	assert_eq(CalibrationFlow.need_on_launch(true, fresh, now), CalibrationFlow.Need.QUICK, "новичку — быстрая при запуске")
	assert_eq(CalibrationFlow.need_on_launch(false, fresh, now), CalibrationFlow.Need.NONE, "опытному с готовой — сразу карта")
	assert_eq(CalibrationFlow.need_on_launch(false, {}, now), CalibrationFlow.Need.PRIMARY, "опытному без калибровки — первичная")
	assert_eq(CalibrationFlow.need_on_launch(false, old, now), CalibrationFlow.Need.PRIMARY, "и когда пора плановой")
