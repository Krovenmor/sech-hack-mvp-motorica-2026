class_name LocalStore
extends RefCounted
## JSON-файлы в папке: состояние клиента (профиль, прогресс, очередь) или данные MockApi.
## Ключ — путь без расширения, можно с подпапками: «sessions/<id>».

var root: String


func _init(p_root: String = "user://") -> void:
	root = p_root
	DirAccess.make_dir_recursive_absolute(root)


func path_of(key: String) -> String:
	return root.path_join(key + ".json")


func has(key: String) -> bool:
	return FileAccess.file_exists(path_of(key))


func read(key: String, fallback: Variant = {}) -> Variant:
	var path := path_of(key)
	if not FileAccess.file_exists(path):
		return fallback
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return fallback if data == null else data


func write(key: String, data: Variant) -> bool:
	var path := path_of(key)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		Log.error("app", "не удалось записать %s: %s" % [path, error_string(FileAccess.get_open_error())])
		return false
	file.store_string(JSON.stringify(data, "\t"))
	return true


## Ключи файлов в подпапке, без расширения.
func list(dir_key: String) -> PackedStringArray:
	var keys := PackedStringArray()
	var dir := DirAccess.open(root.path_join(dir_key))
	if dir == null:
		return keys
	for file in dir.get_files():
		if file.ends_with(".json"):
			keys.append(dir_key.path_join(file.get_basename()))
	return keys


## Удаляет папку со всем содержимым (тесты, прогон сцен).
static func remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		remove_dir(path.path_join(sub))
	for file in dir.get_files():
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
