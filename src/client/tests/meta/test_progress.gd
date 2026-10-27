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


func test_experience_counts_runs_repetitions_and_first_of_day() -> void:
	var run := TestRuns.make(TestRuns.repeat(M, 10))
	run.skipped = 2
	assert_eq(MasterRanks.xp_for(run, false), MasterRanks.RUN_XP + 8 * MasterRanks.REPETITION_XP, "за повторения, а не за очки — и за неудачные тоже")
	assert_eq(MasterRanks.xp_for(run, true), MasterRanks.xp_for(run, false) + MasterRanks.FIRST_OF_DAY_XP)
	var progress := Progress.new()
	var trained: Array[String] = ["hold"]
	var day := 1_000_000_000
	progress.apply_run("cat_hugging", TestRuns.make(TestRuns.repeat(P, 5)), trained, day)
	progress.apply_run("cat_hugging", TestRuns.make(TestRuns.repeat(P, 5)), trained, day + 60)
	progress.apply_run("cat_hugging", TestRuns.make(TestRuns.repeat(P, 5)), trained, day + 2 * 86400)
	var per_run := MasterRanks.RUN_XP + 5 * MasterRanks.REPETITION_XP
	assert_eq(progress.xp, 3 * per_run + 2 * MasterRanks.FIRST_OF_DAY_XP, "прибавка — только за первую игру дня")
	var restored := Progress.from_dict(JSON.parse_string(JSON.stringify(progress.to_dict())))
	assert_eq(restored.xp, progress.xp)
	assert_eq(restored.last_day, progress.last_day)


func test_ranks() -> void:
	assert_eq(MasterRanks.name_of(0), "Стажёр")
	assert_eq(MasterRanks.name_of(MasterRanks.FROM[1] - 1), "Стажёр")
	assert_eq(MasterRanks.name_of(MasterRanks.FROM[1]), "Подмастерье")
	assert_eq(MasterRanks.name_of(1_000_000), "Легенда Бюро")
	assert_eq(MasterRanks.progress_text(64), "Стажёр · 64 / 100 опыта")
	assert_near(MasterRanks.rank_share(64), 0.64, 1e-6)
	assert_near(MasterRanks.rank_share(300), 0.5, 1e-6, "Подмастерье: 100 → 500")
	assert_eq(MasterRanks.rank_share(1_000_000), 1.0, "последний разряд — полоска полная")
	assert_eq(MasterRanks.award_lines(90, 112), PackedStringArray(["+22 опыта · Подмастерье · 112 / 500 опыта", "Новый разряд: Подмастерье!"]))
	assert_eq(MasterRanks.award_lines(10, 32).size(), 1, "разряд тот же — одна строка")


## Три прохождения подряд в Ожидании с успехом от 85 % и быстрой реакцией — «Попробуем под
## музыку?»; отказ — не предлагать ещё три прохождения.
func test_next_mode_offer() -> void:
	var progress := Progress.new()
	var trained: Array[String] = ["speed"]
	var quick := func(reaction: float) -> RunResult:
		var metrics := []
		for i in 4:
			metrics.append({"reaction_s": reaction})
		return TestRuns.make(TestRuns.repeat(P, 4), Tempo.Mode.WAIT, metrics)
	for i in 2:
		progress.apply_run("high_five", quick.call(0.9), trained, i)
	assert_true(not progress.offers_next_mode("high_five", Tempo.Mode.WAIT), "два прохождения — рано")
	progress.apply_run("high_five", TestRuns.make(TestRuns.repeat(P, 4), Tempo.Mode.RHYTHM), trained, 3)
	progress.apply_run("high_five", quick.call(0.9), trained, 4)
	assert_true(progress.offers_next_mode("high_five", Tempo.Mode.WAIT), "три в Ожидании, Ритм между ними не мешает")
	assert_true(not progress.offers_next_mode("high_five", Tempo.Mode.RHYTHM), "после Ритма предлагать нечего")
	progress.decline_next_mode("high_five")
	for i in 2:
		progress.apply_run("high_five", quick.call(0.9), trained, 5 + i)
	assert_true(not progress.offers_next_mode("high_five", Tempo.Mode.WAIT), "отказался — пока не предлагаем")
	progress.apply_run("high_five", quick.call(0.9), trained, 8)
	assert_true(progress.offers_next_mode("high_five", Tempo.Mode.WAIT), "через три прохождения — снова")
	progress.apply_run("cat_hugging", quick.call(1.5), trained, 9)
	progress.apply_run("cat_hugging", quick.call(1.5), trained, 10)
	progress.apply_run("cat_hugging", quick.call(1.5), trained, 11)
	assert_true(not progress.offers_next_mode("cat_hugging", Tempo.Mode.WAIT), "медленная реакция — рано под музыку")
	assert_eq(progress.last_run("high_five", "rhythm").unix, 3)
	assert_true(progress.last_run("high_five", "maestro").is_empty())
