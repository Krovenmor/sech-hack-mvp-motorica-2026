class_name Assets
extends RefCounted
## Где лежат ассеты игр (папка assets/ до релиза в git не попадает):
##   assets/visuals/<игра>/…              — листы спрайтов, SpriteFrames, фоны;
##   assets/audio/<игра>/background/<луп> — фоновая музыка;
##   assets/audio/<игра>/cues/<призыв>    — призывы и сигналы, от которых зависит тайминг;
##                                          рядом <призыв>.json с ключом timing (CallPhrase);
##   assets/audio/<игра>/sfx/<звук>       — эффекты и реакции.
## Звук ищется в любом из форматов AUDIO_FORMATS, расширение в коде не указывается.

const ROOT := "res://assets"
const AUDIO_FORMATS := ["ogg", "mp3", "wav"]


static func visual(game: String, relative: String) -> String:
	return ROOT.path_join("visuals").path_join(game).path_join(relative)


## Есть ли арт этой папки (assets/visuals/<name>) — ассеты до релиза лежат не в git.
static func exists_visual(name: String) -> bool:
	return DirAccess.dir_exists_absolute(ROOT.path_join("visuals").path_join(name))


## Первый существующий файл звука name в assets/audio/<game>/<kind>/; пусто, если нет.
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
