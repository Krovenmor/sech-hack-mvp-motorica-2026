extends TestCase


func _run(grades: Array, metric: Array = []) -> RunResult:
	var run := RunResult.new("t", "test", Tempo.Mode.RHYTHM)
	var cue := Cue.new()
	for i in grades.size():
		var metrics := {"offset_s": metric[i]} if i < metric.size() else {}
		var error: StringName = &"" if grades[i] == CueResult.Grade.PERFECT else &"no_input"
		run.add(grades.size() - 1 - i, cue, CueResult.new(grades[i], error, 0, metrics))
	return run


func _repeat(grade: CueResult.Grade, n: int) -> Array:
	var out := []
	for i in n:
		out.append(grade)
	return out


func test_ratings() -> void:
	var p := CueResult.Grade.PERFECT
	var g := CueResult.Grade.GOOD
	var m := CueResult.Grade.MISS
	assert_eq(_run(_repeat(p, 10)).rating(), RunResult.Rating.PERFECT, "все «Отлично»")
	assert_eq(_run(_repeat(p, 9) + _repeat(g, 1)).rating(), RunResult.Rating.SUPERB, "96 %")
	assert_eq(_run(_repeat(p, 4) + _repeat(g, 6)).rating(), RunResult.Rating.OK, "76 %")
	assert_eq(_run(_repeat(p, 5) + _repeat(m, 5)).rating(), RunResult.Rating.TRY_AGAIN, "50 %")
	assert_near(_run(_repeat(p, 4) + _repeat(g, 6)).score(), 0.76, 1e-6)


func test_entries_sorted_by_cue_index() -> void:
	var run := _run(_repeat(CueResult.Grade.PERFECT, 3))
	assert_eq(run.entries[0].index, 0)
	assert_eq(run.entries[2].index, 2)


func test_median_and_errors() -> void:
	var run := _run(_repeat(CueResult.Grade.GOOD, 4), [0.1, -0.05, 0.02, 0.3])
	assert_near(run.median_metric("offset_s"), 0.06, 1e-6, "медиана чётного числа значений")
	assert_true(is_nan(run.median_metric("reaction_s")), "нет метрики — NAN")
	assert_eq(run.error_counts().get(&"no_input"), 4)
