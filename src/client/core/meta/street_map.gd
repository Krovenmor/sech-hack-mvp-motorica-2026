class_name StreetMap
extends RefCounted
## Места на карте города — хаб (ГДД 10.1), в порядке выбора жестами. У места с мини-игрой
## minigame — её id в каталоге; scene — место-экран без мини-игры (Бюро: мастерская Варежки
## и карточка мастера). Без того и другого место пока закрыто, soon — подпись («Скоро: …»).
## node — здание места в сцене карты (ui/street/city_map.tscn), description — что там делать (у места-экрана — подпись на значке).

const PATH := "res://data/street.json"
const REQUIRED := ["id", "title"]

## {id, title, minigame, scene, soon, node, description}
var places: Array[Dictionary] = []
var errors: Array[String] = []


func is_valid() -> bool:
	return errors.is_empty()


func is_open(index: int) -> bool:
	return str(places[index].minigame) != "" or str(places[index].scene) != ""


## Места, куда можно зайти, — по порядку.
func open_indices() -> Array[int]:
	var result: Array[int] = []
	for i in places.size():
		if is_open(i):
			result.append(i)
	return result


func index_of(id: String) -> int:
	for i in places.size():
		if places[i].id == id:
			return i
	return -1


static func from_dict(data: Dictionary, catalog: MinigameCatalog) -> StreetMap:
	var street := StreetMap.new()
	var items: Variant = data.get("places")
	if not (items is Array) or items.is_empty():
		street.errors.append("нет списка places")
		return street
	for i in items.size():
		var item: Variant = items[i]
		if not (item is Dictionary):
			street.errors.append("places[%d]: ожидался объект" % i)
			continue
		var missing := REQUIRED.filter(func(key: String) -> bool: return str(item.get(key, "")) == "")
		if not missing.is_empty():
			street.errors.append("places[%d]: нет полей %s" % [i, missing])
			continue
		var place := {
			"id": str(item.id),
			"title": str(item.title),
			"minigame": str(item.get("minigame", "")),
			"scene": str(item.get("scene", "")),
			"soon": str(item.get("soon", "")),
			"node": str(item.get("node", "")),
			"description": str(item.get("description", "")),
		}
		if street.index_of(place.id) >= 0:
			street.errors.append("places[%d]: id «%s» повторяется" % [i, place.id])
		if place.minigame != "" and catalog.find(place.minigame) == null:
			street.errors.append("places[%d]: нет мини-игры «%s» в каталоге" % [i, place.minigame])
		if place.scene != "" and not ResourceLoader.exists(place.scene):
			street.errors.append("places[%d]: нет сцены %s" % [i, place.scene])
		if place.minigame != "" and place.scene != "":
			street.errors.append("places[%d]: и мини-игра, и сцена — нужно что-то одно" % i)
		street.places.append(place)
	if street.open_indices().is_empty():
		street.errors.append("ни одного открытого места")
	return street


static func load_file(path: String, catalog: MinigameCatalog) -> StreetMap:
	var data: Variant = null
	if FileAccess.file_exists(path):
		data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (data is Dictionary):
		var broken := StreetMap.new()
		broken.errors.append("%s: не удалось прочитать JSON" % path)
		return broken
	return from_dict(data, catalog)
