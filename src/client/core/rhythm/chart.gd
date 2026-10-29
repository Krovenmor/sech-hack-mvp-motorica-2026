class_name Chart
extends RefCounted
## Чарт мини-игры: темп и подсказки в долях. Один чарт играется во всех режимах
## темпа (ГДД 4.2), формат — ГДД 14.2.

## Темп задают призывы персонажей, музыка — фон (как Ringside, ГДД 11).
const SYNC_CUES := "cues"
## Подсказки на долях трека — игры «по музыке»: доля чарта — начало призыва (CueSequencer.cue_time).
## Сетку долей задаёт описание трека (use_music_grid), bpm и offset_s чарта — запасные, пока трека нет.
const SYNC_MUSIC := "music"
const CHARTS_DIR := "res://data/charts"

var id := ""
var minigame := ""
var version := 1
var bpm := 0.0
## Время доли 0 от начала трека, с.
var offset_s := 0.0
var music := ""
var sync := SYNC_CUES
## За сколько долей до подсказки игра её анонсирует: персонаж выходит и звучит
## призыв. В играх «по подсказкам» это длина призыва.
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


static func path_for(chart_id: String) -> String:
	return CHARTS_DIR.path_join(chart_id + ".json")


## Сетка долей из описания трека (<трек>.json рядом с ним): start — начало ритма, с;
## timing — шаг, через который можно ставить начало призыва (акцентные доли), с.
## Возвращает ошибку или пустую строку; при ошибке темп не меняется.
func use_music_grid(meta: Dictionary) -> String:
	var start: Variant = meta.get("start")
	var beat: Variant = meta.get("timing")
	if not (start is float or start is int) or float(start) < 0.0:
		return "нет start ≥ 0 (начало ритма, с)"
	if not (beat is float or beat is int) or float(beat) <= 0.0:
		return "нет timing > 0 (шаг, через который ставятся начала призывов, с)"
	offset_s = float(start)
	bpm = 60.0 / float(beat)
	return ""


## Копия чарта под сложность: темп ×bpm_scale, удержания ×hold_scale, первые cue_limit
## подсказок (0 — все). После удлинённых удержаний следующие подсказки сдвигаются,
## чтобы паузы между ними сохранились. У чарта по музыке темп задаёт трек, а удержания
## округляются до целых долей — отпускание и следующие подсказки остаются на долях.
func derive(bpm_scale: float = 1.0, hold_scale: float = 1.0, cue_limit: int = 0) -> Chart:
	var on_grid := sync == SYNC_MUSIC
	var copy := Chart.new()
	copy.id = id
	copy.minigame = minigame
	copy.version = version
	copy.bpm = bpm if on_grid else bpm * bpm_scale
	copy.offset_s = offset_s
	copy.music = music
	copy.sync = sync
	copy.lead_beats = lead_beats
	copy.skills = skills.duplicate()
	copy.errors = errors.duplicate()
	var count := cues.size() if cue_limit <= 0 else mini(cue_limit, cues.size())
	var shift := 0.0
	for i in count:
		var cue := cues[i].copy()
		cue.beat += shift
		if cue.gesture == Cue.Gesture.HOLD:
			var hold_beats := cue.hold_beats * hold_scale
			if on_grid:
				hold_beats = maxf(1.0, roundf(hold_beats))
			shift += hold_beats - cue.hold_beats
			cue.hold_beats = hold_beats
			cue.hold_s *= hold_scale
		copy.cues.append(cue)
	return copy


static func from_dict(data: Dictionary) -> Chart:
	var chart := Chart.new()
	chart.id = str(data.get("id", ""))
	chart.minigame = str(data.get("minigame", ""))
	chart.version = int(data.get("version", 1))
	chart.bpm = float(data.get("bpm", 0.0))
	chart.offset_s = float(data.get("offset_s", 0.0))
	chart.music = str(data.get("music", ""))
	chart.lead_beats = float(data.get("lead_beats", 1.0))
	chart.sync = str(data.get("sync", SYNC_CUES))
	if not chart.sync in [SYNC_CUES, SYNC_MUSIC]:
		chart.errors.append("sync должен быть «%s» или «%s»" % [SYNC_CUES, SYNC_MUSIC])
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
