class_name Assets
extends RefCounted
## Пути к арту и звуку в assets/. Расширение аудио не указывается: перебираются
## AUDIO_FORMATS, а описание тайминга лежит рядом в <имя>.json.

const ROOT := "res://assets"
const AUDIO_FORMATS := ["ogg", "mp3", "wav"]


static func visual(game: String, relative: String) -> String:
	return ROOT.path_join("visuals").path_join(game).path_join(relative)


static func exists_visual(name: String) -> bool:
	return DirAccess.dir_exists_absolute(ROOT.path_join("visuals").path_join(name))


static func audio(game: String, kind: String, name: String) -> String:
	var base := ROOT.path_join("audio").path_join(game).path_join(kind).path_join(name)
	for format: String in AUDIO_FORMATS:
		var path := "%s.%s" % [base, format]
		if ResourceLoader.exists(path):
			return path
	return ""


## Описание ассета — <имя>.json рядом с файлом (meow.mp3 → meow.json).
static func meta_path(asset_path: String) -> String:
	return asset_path.get_basename() + ".json"


## Содержимое описания; пусто, если файла нет или он не читается.
static func meta(asset_path: String) -> Dictionary:
	var path := meta_path(asset_path)
	if not FileAccess.file_exists(path):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}
