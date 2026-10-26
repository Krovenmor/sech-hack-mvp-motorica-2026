extends TestCase


func _catalog() -> MinigameCatalog:
	return MinigameCatalog.from_dict({"minigames": [
		{"id": "cat", "title": "Кот", "scene": "x", "curve": "x", "reviews": "x", "chart": "x"},
	]})


func test_open_places_and_lookup() -> void:
	var street := StreetMap.from_dict({"places": [
		{"id": "home", "title": "Дом", "minigame": "cat"},
		{"id": "hall", "title": "Мэрия", "soon": "Скоро"},
	]}, _catalog())
	assert_true(street.is_valid(), "места карты корректны: %s" % [street.errors])
	assert_items(street.open_indices(), [0], "закрытое место — без мини-игры")
	assert_eq(street.index_of("hall"), 1)
	assert_eq(street.index_of("нет"), -1)
	assert_eq(street.places[1].soon, "Скоро")


func test_errors() -> void:
	var unknown := StreetMap.from_dict({"places": [{"id": "a", "title": "А", "minigame": "dog"}]}, _catalog())
	assert_true(not unknown.is_valid(), "мини-игры нет в каталоге")
	var twice := StreetMap.from_dict({"places": [
		{"id": "a", "title": "А", "minigame": "cat"}, {"id": "a", "title": "Б"},
	]}, _catalog())
	assert_true(not twice.is_valid(), "повтор id")
	var closed := StreetMap.from_dict({"places": [{"id": "a", "title": "А"}]}, _catalog())
	assert_true(not closed.is_valid(), "зайти некуда")
