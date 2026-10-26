class_name SoundBank
extends RefCounted
## Звуки мини-игры: файл из assets/audio/<игра>/… (путь — Assets.audio), а пока его
## нет — синтезированная заглушка.
## Так игра звучит до того, как голоса и эффекты появятся на диске.

var _streams := {}
var _from_assets := {}
var _phrases := {}


func add(key: StringName, asset_path: String, fallback: AudioStream) -> void:
	var found := asset_path != "" and ResourceLoader.exists(asset_path)
	if not found and fallback != null:
		fallback.resource_name = "%s (синт)" % key  # имя в журнале и на отладочном таймлайне
	_streams[key] = load(asset_path) if found else fallback
	_from_assets[key] = found


## Призыв: у записанной фразы тайминг жеста — из <имя>.json рядом с файлом (CallPhrase),
## заглушка повторяется по долям.
func add_call(key: StringName, asset_path: String, fallback: AudioStream) -> void:
	add(key, asset_path, fallback)
	if is_asset(key):
		_phrases[key] = CallPhrase.recorded(_streams[key], CallPhrase.timing_for(asset_path))
	else:
		_phrases[key] = CallPhrase.repeated(_streams[key])


## Ритм: сколько звучит самый длинный записанный призыв до жеста.
func call_lead() -> float:
	var longest := 0.0
	for phrase: CallPhrase in _phrases.values():
		longest = maxf(longest, phrase.lead())
	return longest


func get_stream(key: StringName) -> AudioStream:
	return _streams.get(key)


func call_phrase(key: StringName) -> CallPhrase:
	return _phrases.get(key)


## Звук взят из файла, а не синтезирован.
func is_asset(key: StringName) -> bool:
	return _from_assets.get(key, false)
