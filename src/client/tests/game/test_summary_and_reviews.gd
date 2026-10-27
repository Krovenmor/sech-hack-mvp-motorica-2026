extends TestCase

const P := CueResult.Grade.PERFECT
const G := CueResult.Grade.GOOD
const M := CueResult.Grade.MISS


func _reviews() -> Reviews:
	return Reviews.from_dict({
		"rating": {"try_again": ["плохо"], "ok": ["норм"], "superb": ["супер"], "perfect": ["идеально"]},
		"error": {"trap": ["ловушка"]},
	})


func test_wait_metrics() -> void:
	var run := TestRuns.make([P, G, M], Tempo.Mode.WAIT, [{"reaction_s": 0.8}, {"reaction_s": 1.2}, {}])
	run.false_activations = 2
	run.skipped = 1
	var lines := RunSummary.metric_lines(run)
	assert_eq(lines[0], "Получилось: 2 из 3")
	assert_true("Реакция: 1,0 с" in lines, "медиана реакции с запятой: %s" % [lines])
	assert_true("Лишних движений: 2" in lines)
	assert_true("Пропущено подсказок: 1" in lines)


func test_rhythm_metrics_use_absolute_offset() -> void:
	var run := TestRuns.make([P, P, G], Tempo.Mode.RHYTHM, [{"offset_s": -0.05}, {"offset_s": 0.03}, {"offset_s": -0.12}])
	run.assists.append({"t": 1.0, "channel": 0, "threshold": 0.18})
	var lines := RunSummary.metric_lines(run)
	assert_true("Точность: ±50 мс" in lines, "медиана модулей отклонения: %s" % [lines])
	assert_true("Лишних движений не было" in lines)
	assert_true("Игра снижала порог: 1 раз" in lines)


func test_change_lines() -> void:
	var lines := RunSummary.change_lines([
		{"skill": "hold", "before": 3, "after": 4},
		{"skill": "relax", "before": 2, "after": 2},
		{"skill": "speed", "before": 5.0, "after": 4.0},
	])
	assert_eq(lines[0], "Удержание: уровень 3 → 4 ▲")
	assert_eq(lines[1], "Покой и сдержанность: уровень 2, без изменений")
	assert_eq(lines[2], "Скорость: уровень 5 → 4 ▼")


func test_plural() -> void:
	for sample in [[1, "раз"], [2, "раза"], [5, "раз"], [11, "раз"], [21, "раз"], [23, "раза"]]:
		assert_eq(RunSummary.plural(sample[0], "раз", "раза", "раз"), sample[1], "%d" % sample[0])


func test_review_by_rating_and_by_error() -> void:
	var reviews := _reviews()
	assert_true(reviews.is_valid(), "отзывы корректны: %s" % [reviews.errors])
	var rng := RandomNumberGenerator.new()
	assert_eq(reviews.pick(TestRuns.make(TestRuns.repeat(P, 5)), rng), "идеально")
	var trapped := TestRuns.make([P, M, M, M], Tempo.Mode.WAIT, [], [&"", &"trap", &"trap", &"no_input"])
	assert_eq(reviews.pick(trapped, rng), "ловушка", "неудачное прохождение — отзыв про частую ошибку")
	var once := TestRuns.make([M, M, M], Tempo.Mode.WAIT, [], [&"trap", &"no_input", &"wrong_channel"])
	assert_eq(reviews.pick(once, rng), "плохо", "ошибка не повторялась — отзыв по оценке")


func test_reviews_validation() -> void:
	var broken := Reviews.from_dict({"rating": {"ok": ["x"]}, "error": {"teleport": ["y"]}})
	var text := "\n".join(PackedStringArray(broken.errors))
	for fragment in ["try_again", "perfect", "teleport"]:
		assert_true(text.contains(fragment), "есть ошибка про «%s»: %s" % [fragment, text])


func test_compare_with_previous_run() -> void:
	var run := TestRuns.make([P, P, G, M], Tempo.Mode.WAIT, [{"reaction_s": 0.9, "hold_s": 5.0}, {"reaction_s": 1.0, "hold_s": 5.0}, {"reaction_s": 1.1, "hold_s": 4.8}])
	run.false_activations = 1
	assert_true(RunSummary.compare_lines(run, {}).is_empty(), "первый раз — сравнивать не с чем")
	var lines := RunSummary.compare_lines(run, {"hits": 1, "cues": 4, "hold_s": 4.0, "reaction_s": 1.4, "false_activations": 3, "score": 0.25})
	assert_eq(lines.size(), RunSummary.MAX_COMPARE, "не больше трёх строк: %s" % [lines])
	assert_eq(lines[0], "Получается чаще: 3 из 4, а было 1 из 4")
	assert_eq(lines[1], "Держишь дольше: 4,0 → 5,0 с")
	assert_eq(lines[2], "Отвечаешь быстрее: 1,4 → 1,0 с")
	var same := RunSummary.compare_lines(run, {"hits": 3, "cues": 4, "hold_s": 5.0, "reaction_s": 1.0, "false_activations": 1, "score": run.score()})
	assert_eq(same, PackedStringArray(["Ровно, как в прошлый раз"]))
	var worse := RunSummary.compare_lines(run, {"hits": 4, "cues": 4, "false_activations": 0, "score": 1.0})
	assert_eq(worse, PackedStringArray(["Сегодня тяжелее, чем в прошлый раз, — так бывает"]), "хуже — без драмы и без перечня")
	var rhythm := TestRuns.make([P, P], Tempo.Mode.RHYTHM, [{"offset_s": -0.04}, {"offset_s": 0.06}])
	assert_eq(RunSummary.compare_lines(rhythm, {"hits": 2, "cues": 2, "offset_s": 0.12, "score": 1.0})[0], "Точнее в такт: ±120 → ±50 мс")
	# Запись из профиля до сравнения с прошлым разом: только режим, счёт, оценка, время.
	var old := {"mode": "wait", "score": 0.3, "rating": "try_again", "unix": 5.0}
	assert_eq(RunSummary.compare_lines(run, old), PackedStringArray(["Ровно, как в прошлый раз"]), "старая запись — без ошибок")
