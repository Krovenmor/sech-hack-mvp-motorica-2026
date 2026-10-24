extends TestCase


func _curve(levels: Dictionary, skill: String = "hold") -> DifficultyCurve:
	var curve := DifficultyCurve.from_dict({"id": "test", "skill": skill, "levels": levels})
	assert_true(curve.is_valid(), "кривая корректна: %s" % [curve.errors])
	return curve


func test_numbers_are_interpolated_and_clamped() -> void:
	var curve := _curve({"1": {"on_threshold": 0.1}, "11": {"on_threshold": 0.3}})
	assert_near(curve.settings_for(6).on_threshold, 0.2, 1e-6, "середина между опорными уровнями")
	assert_near(curve.settings_for(1).on_threshold, 0.1, 1e-6)
	assert_near(curve.settings_for(20).on_threshold, 0.3, 1e-6, "выше последней точки — её значение")
	assert_eq(curve.settings_for(7).level, 7)


func test_chart_switches_by_step() -> void:
	var curve := _curve({"1": {"chart": "a"}, "11": {"chart": "b"}})
	assert_eq(curve.settings_for(10).chart_id, "a", "строка — от ближайшей нижней точки")
	assert_eq(curve.settings_for(11).chart_id, "b")
	assert_eq(curve.settings_for(20).chart_id, "b")


func test_param_uses_only_anchors_that_define_it() -> void:
	var curve := _curve({
		"1": {"rest_s": 1.0, "chart": "a"},
		"11": {"chart": "b"},
		"21": {"rest_s": 3.0},
	})
	var settings := curve.settings_for(11)
	assert_near(settings.timing.rest_s, 2.0, 1e-6, "rest_s интерполируется между 1 и 21, точка 11 его не задаёт")
	assert_eq(settings.chart_id, "b")


func test_cue_limit_is_integer() -> void:
	var curve := _curve({"1": {"cue_limit": 8}, "3": {"cue_limit": 11}})
	assert_eq(curve.settings_for(2).cue_limit, 10, "9.5 округляется до 10")


func test_reports_bad_curves() -> void:
	var curve := DifficultyCurve.from_dict({"skill": "flying", "levels": {"x": {}, "2": {"warp": 1}}})
	var text := "\n".join(PackedStringArray(curve.errors))
	for fragment in ["flying", "«x»", "warp"]:
		assert_true(text.contains(fragment), "есть ошибка про «%s»: %s" % [fragment, text])
	assert_true(not DifficultyCurve.from_dict({"skill": "hold"}).is_valid(), "без уровней некорректна")


func test_timing_overrides() -> void:
	var timing := Timing.new()
	var unknown := timing.apply_overrides({"good": 0.25, "max_attempts": 4.6, "warp": 1.0, "dip_levels": 0.3})
	assert_near(timing.good, 0.25, 1e-6)
	assert_eq(timing.max_attempts, 5, "целое поле округляется")
	assert_items(unknown, ["warp", "dip_levels"], "неизвестные и нечисловые поля не применяются")
	assert_true(Timing.is_tunable("rest_s"))
	assert_true(not Timing.is_tunable("dip_levels"))


func test_settings_route_timing_keys() -> void:
	var settings := DifficultySettings.new()
	settings.set_param("hold_scale", 1.5)
	settings.set_param("perfect", 0.1)
	assert_near(settings.hold_scale, 1.5, 1e-6)
	assert_near(settings.timing.perfect, 0.1, 1e-6, "поля Timing уходят в timing")


func test_chart_derive() -> void:
	var chart := Chart.from_dict({"id": "c", "bpm": 100, "skills": ["hold"], "cues": [
		{"beat": 4, "gesture": "hold", "ch": "A", "hold_beats": 2, "hold_s": 1.0},
		{"beat": 8, "gesture": "tap", "ch": "B"},
		{"beat": 10, "gesture": "tap", "ch": "A"},
	]})
	var derived := chart.derive(1.2, 1.5, 2)
	assert_near(derived.bpm, 120.0, 1e-6, "темп ×1.2")
	assert_eq(derived.cues.size(), 2, "первые cue_limit подсказок")
	assert_near(derived.cues[0].hold_beats, 3.0, 1e-6, "удержание ×1.5")
	assert_near(derived.cues[0].hold_s, 1.5, 1e-6)
	assert_near(derived.cues[1].beat, 9.0, 1e-6, "следующая подсказка сдвинута на удлинение удержания")
	assert_items(derived.skills, ["hold"])
	assert_near(chart.cues[0].hold_beats, 2.0, 1e-6, "исходный чарт не меняется")
	assert_eq(chart.derive().cues.size(), 3, "без ограничений — все подсказки")
