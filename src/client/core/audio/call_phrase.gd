class_name CallPhrase
extends RefCounted
## Призыв. Записанная фраза играется целиком, как записана. Рядом с файлом лежит
## <имя>.json с ключом timing — секунда файла, на которую приходится жест: это доля ответа,
## вокруг неё окно ввода. Её можно поставить куда угодно — на начало слога, на гласную,
## на середину длинного слога или после фразы («Эй — дай — пять!» и хлопок).
## В Ритме фраза запускается так, чтобы timing совпал с долей ответа, — её внутренний темп
## остаётся записанным. В Ожидании фраза звучит с открытия подсказки.
## Заглушка (синтезированный слог) повторяется на каждой доле призыва.

const META_KEY := "timing"

var stream: AudioStream
## Секунда файла, на которую приходится жест; NAN — заглушка.
var timing := NAN


static func recorded(p_stream: AudioStream, p_timing: float) -> CallPhrase:
	var phrase := CallPhrase.new()
	phrase.stream = p_stream
	phrase.timing = p_timing
	return phrase


static func repeated(p_stream: AudioStream) -> CallPhrase:
	var phrase := CallPhrase.new()
	phrase.stream = p_stream
	return phrase


## Тайминг записанного призыва из файла рядом со звуком (Assets.meta). Нет или неверный —
## ошибка в журнале и 0: жест придётся на начало файла, это сразу слышно.
static func timing_for(asset_path: String) -> float:
	var value: Variant = Assets.meta(asset_path).get(META_KEY)
	if not (value is float or value is int) or float(value) < 0.0:
		Log.error("audio", "%s: в %s нет ключа %s ≥ 0 (секунда файла, на которую жест)" % [
			asset_path.get_file(), Assets.meta_path(asset_path).get_file(), META_KEY,
		])
		return 0.0
	return float(value)


func is_recorded() -> bool:
	return not is_nan(timing)


## Сколько фраза звучит до жеста — столько нужно на призыв в Ритме.
func lead() -> float:
	return timing if is_recorded() else 0.0


## Когда запустить записанную фразу: в Ритме — относительно доли ответа (timing ложится на неё),
## в Ожидании — относительно открытия подсказки.
func start_offset(mode: Tempo.Mode) -> float:
	return -timing if mode == Tempo.Mode.RHYTHM else 0.0


## Заглушка: когда звучат слоги — в Ритме относительно доли ответа (на долях перед ней),
## в Ожидании — относительно открытия подсказки.
func beats(mode: Tempo.Mode, seconds_per_beat: float, lead_beats: float) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	for k in maxi(1, roundi(lead_beats)):
		result.append((k - lead_beats) * seconds_per_beat if mode == Tempo.Mode.RHYTHM else k * seconds_per_beat)
	return result
