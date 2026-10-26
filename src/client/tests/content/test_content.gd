extends TestCase
## Целостность данных игры: каталог, чарты, кривые, отзывы ссылаются друг на друга
## без ошибок. Ловит опечатки в JSON до запуска игры.

## Окна Ритма — сложность, у игр каталога задаются кривой явно.
const RHYTHM_WINDOWS := ["perfect", "perfect_late", "good", "good_late"]


func test_street_has_every_game() -> void:
	var catalog := MinigameCatalog.load_file(App.CATALOG_PATH)
	var street := StreetMap.load_file(StreetMap.PATH, catalog)
	assert_true(street.is_valid(), "карта: %s" % [street.errors])
	for entry in catalog.entries:
		var found := street.places.any(func(place: Dictionary) -> bool: return place.minigame == entry.id)
		assert_true(found, "%s: есть место на карте (data/street.json)" % entry.id)
	# Здания мест — в сцене карты (её арт — в assets, без него проверять нечего).
	var map_path := "res://ui/street/city_map.tscn"
	var packed: PackedScene = load(map_path) if Assets.exists_visual("city_map") else null
	if packed == null:
		return
	var map := packed.instantiate()
	for place: Dictionary in street.places:
		if place.node != "":
			assert_true(map.get_node_or_null(place.node) != null, "%s: здание %s есть в %s" % [place.id, place.node, map_path])
	map.free()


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
			for key: String in RHYTHM_WINDOWS:
				assert_true(settings.timing.has(key), "%s, уровень %d: окно %s задано в кривой, а не по умолчанию" % [entry.id, level, key])
			var timing := Timing.new()
			timing.apply_overrides(settings.timing)
			assert_true(timing.perfect <= timing.good and timing.perfect_late <= timing.good_late, "%s, уровень %d: «Отлично» внутри «Хорошо»" % [entry.id, level])
