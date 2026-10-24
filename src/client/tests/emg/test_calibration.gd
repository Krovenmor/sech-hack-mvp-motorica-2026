extends TestCase


func test_envelope_is_normalized_by_calibration() -> void:
	var processor := SignalProcessor.new()
	processor.calibration = EmgCalibration.uniform(0.1, 0.01, 0.5)
	var levels := processor.process(EmgSource.Kind.ENVELOPE, PackedFloat32Array([0.35, 0.6]))
	assert_near(levels[Emg.A], 0.5, 1e-5, "середина между покоем и MVC")
	assert_near(levels[Emg.B], 1.0, 1e-5, "MVC — 100 %")


func test_levels_are_clamped() -> void:
	var processor := SignalProcessor.new()
	processor.calibration = EmgCalibration.uniform(0.1, 0.01, 0.5)
	var levels := processor.process(EmgSource.Kind.ENVELOPE, PackedFloat32Array([0.0, 5.0]))
	assert_eq(levels[Emg.A], 0.0, "ниже покоя — ноль")
	assert_near(levels[Emg.B], EmgCalibration.MAX_LEVEL, 1e-5, "выше MVC — потолок")


func test_normalized_source_passes_through() -> void:
	var processor := SignalProcessor.new()
	processor.calibration = EmgCalibration.uniform(0.3, 0.0, 0.1)
	var levels := processor.process(EmgSource.Kind.NORMALIZED, PackedFloat32Array([0.42, 2.0]))
	assert_near(levels[Emg.A], 0.42, 1e-5, "калибровка не применяется")
	assert_near(levels[Emg.B], EmgCalibration.MAX_LEVEL, 1e-5)


func test_builder_uses_rest_mean_and_robust_mvc() -> void:
	var builder := CalibrationBuilder.new()
	for i in 100:
		builder.add_rest(PackedFloat32Array([0.05 + (i % 3) * 0.01, 0.04]))
	for i in 100:
		builder.add_contraction(Emg.A, i / 100.0)
		builder.add_contraction(Emg.B, 0.5)
	builder.add_contraction(Emg.A, 50.0)
	assert_true(builder.is_complete(), "все фазы записаны")
	var cal := builder.build()
	assert_near(cal.rest_mean[Emg.A], 0.06, 0.002, "покой A")
	assert_near(cal.rest_mean[Emg.B], 0.04, 1e-5, "покой B")
	assert_near(cal.mvc[Emg.A], 0.9, 0.02, "MVC — 90-й перцентиль, выброс не влияет")
	assert_near(cal.mvc[Emg.B], 0.5, 1e-5)


func test_builder_without_contraction_keeps_default_mvc() -> void:
	var builder := CalibrationBuilder.new()
	builder.add_rest(PackedFloat32Array([0.1, 0.1]))
	assert_true(not builder.is_complete(), "без сокращений калибровка неполная")
	assert_near(builder.build().mvc[Emg.A], 1.0, 1e-5)


func test_calibration_round_trip() -> void:
	var cal := EmgCalibration.uniform(0.05, 0.01, 0.8)
	var restored := EmgCalibration.from_dict(cal.to_dict())
	assert_near(restored.rest_mean[Emg.B], 0.05, 1e-5)
	assert_near(restored.rest_std[Emg.A], 0.01, 1e-5)
	assert_near(restored.mvc[Emg.A], 0.85, 1e-5)
