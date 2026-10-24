extends TestCase

const P := CueResult.Grade.PERFECT
const G := CueResult.Grade.GOOD
const M := CueResult.Grade.MISS


func test_ladder_step_by_score() -> void:
	assert_eq(Progress.step_for(0.9), 1, "≥ 85 % — вверх")
	assert_eq(Progress.step_for(0.85), 1, "ровно 85 % — вверх")
	assert_eq(Progress.step_for(0.7), 0, "60–85 % — на месте")
	assert_eq(Progress.step_for(0.59), -1, "< 60 % — вниз")


func test_apply_run_moves_only_known_skills() -> void:
	var progress := Progress.new()
	var trained: Array[String] = ["hold", "relax", "magic"]
	var changes := progress.apply_run("cat_hugging", TestRuns.make(TestRuns.repeat(P, 10)), trained, 100)
	assert_eq(changes.size(), 2, "неизвестный навык пропущен")
	assert_eq(progress.level("hold"), 2)
	assert_eq(progress.level("relax"), 2)
	assert_eq(progress.level("isolation"), Progress.MIN_LEVEL, "нетронутый навык — на старте")
	assert_eq(changes[0], {"skill": "hold", "before": 1, "after": 2})
	assert_eq(int(progress.skills.hold.last_unix), 100)


func test_levels_are_clamped() -> void:
	var progress := Progress.new()
	var trained: Array[String] = ["speed"]
	for i in 30:
		progress.apply_run("high_five", TestRuns.make(TestRuns.repeat(P, 5)), trained, i)
	assert_eq(progress.level("speed"), Progress.MAX_LEVEL, "не выше максимума")
	for i in 40:
		progress.apply_run("high_five", TestRuns.make(TestRuns.repeat(M, 5)), trained, i)
	assert_eq(progress.level("speed"), Progress.MIN_LEVEL, "не ниже минимума")
	assert_eq(int(progress.skills.speed.runs), 70)


func test_middle_score_keeps_level() -> void:
	var progress := Progress.new()
	var trained: Array[String] = ["isolation"]
	progress.apply_run("high_five", TestRuns.make(TestRuns.repeat(P, 4) + TestRuns.repeat(G, 6)), trained, 1)
	assert_eq(progress.level("isolation"), 1, "76 % — уровень не меняется")


func test_minigame_history() -> void:
	var progress := Progress.new()
	var trained: Array[String] = []
	for i in 12:
		var grades := TestRuns.repeat(P, i) + TestRuns.repeat(M, 11 - i)
		progress.apply_run("high_five", TestRuns.make(grades), trained, i)
	var entry: Dictionary = progress.minigames.high_five
	assert_eq(progress.runs_of("high_five"), 12)
	assert_eq(entry.recent.size(), Progress.RECENT_RUNS, "хранятся последние прохождения")
	assert_near(entry.best_score, 1.0, 1e-6, "лучший счёт")
	assert_eq(entry.recent[-1].rating, "perfect")
	assert_eq(entry.recent[-1].mode, "rhythm")


func test_round_trip_through_json() -> void:
	var progress := Progress.new()
	var trained: Array[String] = ["hold"]
	progress.apply_run("cat_hugging", TestRuns.make(TestRuns.repeat(P, 3)), trained, 5)
	var restored := Progress.from_dict(JSON.parse_string(JSON.stringify(progress.to_dict())))
	assert_eq(restored.level("hold"), 2, "уровень переживает JSON (числа приходят как float)")
	assert_eq(restored.runs_of("cat_hugging"), 1)
