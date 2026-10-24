extends TestCase
## Целостность данных игры: каталог, чарты, кривые, отзывы ссылаются друг на друга
## без ошибок. Ловит опечатки в JSON до запуска игры.


func test_all_charts_are_valid() -> void:
	var dir := DirAccess.open(Chart.CHARTS_DIR)
	assert_true(dir != null, "есть папка чартов")
	var count := 0
	for file in dir.get_files():
		if not file.ends_with(".json"):
			continue
		count += 1
		var chart := Chart.load_file(Chart.CHARTS_DIR.path_join(file))
		assert_true(chart.is_valid(), "%s: %s" % [file, chart.errors])
		assert_eq(chart.id, file.get_basename(), "%s: id совпадает с именем файла" % file)
		for skill in chart.skills:
			assert_true(Skills.is_known(skill), "%s: неизвестный навык %s" % [file, skill])
	assert_true(count >= 3, "чарты на месте")


func test_catalog_entries_are_complete() -> void:
	var catalog := MinigameCatalog.load_file("res://data/minigames.json")
	assert_true(catalog.is_valid(), "каталог корректен: %s" % [catalog.errors])
	assert_true(catalog.find("high_five") != null and catalog.find("cat_hugging") != null, "обе игры этапа 3 в каталоге")
	for entry in catalog.entries:
		assert_true(ResourceLoader.exists(entry.scene_path), "%s: есть сцена" % entry.id)
		var reviews := Reviews.load_file(entry.reviews_path)
		assert_true(reviews.is_valid(), "%s: отзывы: %s" % [entry.id, reviews.errors])
		var curve := DifficultyCurve.load_file(entry.curve_path)
		assert_true(curve.is_valid(), "%s: кривая: %s" % [entry.id, curve.errors])
		for level in range(Progress.MIN_LEVEL, Progress.MAX_LEVEL + 1):
			var settings := curve.settings_for(level)
			var chart_id := settings.chart_id if settings.chart_id != "" else entry.default_chart
			var chart := Chart.load_file(Chart.path_for(chart_id))
			assert_true(chart.is_valid(), "%s, уровень %d: чарт %s" % [entry.id, level, chart_id])
			assert_eq(chart.minigame, entry.id, "%s: чарт %s от этой игры" % [entry.id, chart_id])
			assert_true(curve.skill in chart.skills, "%s: навык кривой %s тренируется чартом %s" % [entry.id, curve.skill, chart_id])
			assert_true(Timing.new().apply_overrides(settings.timing).is_empty(), "%s, уровень %d: поля Timing" % [entry.id, level])
