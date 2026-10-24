class_name Chart
extends RefCounted
## Чарт мини-игры: темп и подсказки в долях. Один чарт играется во всех режимах
## темпа (ГДД 4.2), формат — ГДД 14.2.

var id := ""
var minigame := ""
var version := 1
var bpm := 0.0
## Время доли 0 от начала трека, с.
var offset_s := 0.0
var music := ""
## За сколько долей до подсказки игра её анонсирует (персонаж выходит на сцену).
var lead_beats := 1.0
var skills: Array[String] = []
var cues: Array[Cue] = []
var errors: Array[String] = []


func is_valid() -> bool:
	return errors.is_empty()


func seconds_per_beat() -> float:
	return 60.0 / bpm


func time_of(beat: float) -> float:
	return offset_s + beat * seconds_per_beat()


static func from_dict(data: Dictionary) -> Chart:
	var chart := Chart.new()
	chart.id = str(data.get("id", ""))
	chart.minigame = str(data.get("minigame", ""))
	chart.version = int(data.get("version", 1))
	chart.bpm = float(data.get("bpm", 0.0))
	chart.offset_s = float(data.get("offset_s", 0.0))
	chart.music = str(data.get("music", ""))
	chart.lead_beats = float(data.get("lead_beats", 1.0))
	for skill: Variant in data.get("skills", []):
		chart.skills.append(str(skill))
	if chart.id == "":
		chart.errors.append("нет id")
	if chart.bpm <= 0.0:
		chart.errors.append("bpm должен быть больше 0")
	var cue_list: Variant = data.get("cues")
	if not (cue_list is Array) or cue_list.is_empty():
		chart.errors.append("нет подсказок")
		return chart
	var last_beat := -INF
	for i in cue_list.size():
		var where := "cues[%d]" % i
		if not (cue_list[i] is Dictionary):
			chart.errors.append("%s: ожидался объект" % where)
			continue
		var cue := Cue.from_dict(cue_list[i], chart.errors, where)
		if cue.beat < last_beat:
			chart.errors.append("%s: подсказки должны идти по возрастанию beat" % where)
		last_beat = cue.beat
		chart.cues.append(cue)
	return chart


static func load_file(path: String) -> Chart:
	if not FileAccess.file_exists(path):
		return _broken("%s: файл не найден" % path)
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (data is Dictionary):
		return _broken("%s: не удалось прочитать JSON" % path)
	return from_dict(data)


static func _broken(error: String) -> Chart:
	var chart := Chart.new()
	chart.errors.append(error)
	return chart
