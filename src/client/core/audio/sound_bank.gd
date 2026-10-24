class_name SoundBank
extends RefCounted
## Звуки мини-игры: файл из assets/<игра>/…, а пока его нет — синтезированная заглушка.
## Так игра звучит до того, как голоса и эффекты появятся на диске.

var _streams := {}
var _from_assets := {}


func add(key: StringName, asset_path: String, fallback: AudioStream) -> void:
	var found := ResourceLoader.exists(asset_path)
	_streams[key] = load(asset_path) if found else fallback
	_from_assets[key] = found


func get_stream(key: StringName) -> AudioStream:
	return _streams.get(key)


## Звук взят из файла, а не синтезирован. Записанная фраза призыва играется целиком,
## синтезированная — слогами по долям.
func is_asset(key: StringName) -> bool:
	return _from_assets.get(key, false)
