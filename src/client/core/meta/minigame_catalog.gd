class_name MinigameCatalog
extends RefCounted
## Каталог мини-игр: что есть в игре и где лежат сцена, кривая сложности и отзывы.

const REQUIRED := ["id", "title", "scene", "curve", "reviews", "chart"]

var entries: Array[MinigameEntry] = []
var errors: Array[String] = []


func is_valid() -> bool:
	return errors.is_empty()


func find(id: String) -> MinigameEntry:
	for entry in entries:
		if entry.id == id:
			return entry
	return null


static func from_dict(data: Dictionary) -> MinigameCatalog:
	var catalog := MinigameCatalog.new()
	var items: Variant = data.get("minigames")
	if not (items is Array):
		catalog.errors.append("нет списка minigames")
		return catalog
	for i in items.size():
		var item: Variant = items[i]
		if not (item is Dictionary):
			catalog.errors.append("minigames[%d]: ожидался объект" % i)
			continue
		var missing := REQUIRED.filter(func(key: String) -> bool: return str(item.get(key, "")) == "")
		if not missing.is_empty():
			catalog.errors.append("minigames[%d]: нет полей %s" % [i, missing])
			continue
		var entry := MinigameEntry.new()
		entry.id = item.id
		entry.title = item.title
		entry.scene_path = item.scene
		entry.curve_path = item.curve
		entry.reviews_path = item.reviews
		entry.default_chart = item.chart
		if catalog.find(entry.id) != null:
			catalog.errors.append("minigames[%d]: id «%s» повторяется" % [i, entry.id])
		catalog.entries.append(entry)
	return catalog


static func load_file(path: String) -> MinigameCatalog:
	var data: Variant = null
	if FileAccess.file_exists(path):
		data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (data is Dictionary):
		var broken := MinigameCatalog.new()
		broken.errors.append("%s: не удалось прочитать JSON" % path)
		return broken
	return from_dict(data)
