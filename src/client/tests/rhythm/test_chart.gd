extends TestCase


func _base() -> Dictionary:
	return {"id": "t", "minigame": "test", "bpm": 120, "offset_s": 0.5, "cues": []}


func test_parses_all_gestures() -> void:
	var data := _base()
	data.cues = [
		{"beat": 1, "gesture": "tap", "ch": "A", "actor": "jogger"},
		{"beat": 2, "gesture": "hold", "ch": "b", "hold_beats": 2},
		{"beat": 4, "gesture": "grade", "ch": "A", "zone": [0.2, 0.4]},
		{"beat": 6, "gesture": "none"},
	]
	var chart := Chart.from_dict(data)
	assert_true(chart.is_valid(), "чарт корректен: %s" % [chart.errors])
	assert_eq(chart.cues.size(), 4)
	assert_eq(chart.cues[0].gesture, Cue.Gesture.TAP)
	assert_eq(chart.cues[0].extra.get("actor"), "jogger", "неизвестные поля уходят в extra")
	assert_eq(chart.cues[1].channel, Emg.B, "канал без учёта регистра")
	assert_near(chart.cues[1].hold_seconds(Tempo.Mode.RHYTHM, chart.seconds_per_beat()), 1.0, 1e-6, "2 доли при 120 BPM")
	assert_eq(chart.cues[2].zone, Vector2(0.2, 0.4))
	assert_eq(chart.cues[3].channel, -1, "у ловушки нет канала")


func test_time_of_uses_offset() -> void:
	var data := _base()
	data.cues = [{"beat": 0, "gesture": "none"}]
	var chart := Chart.from_dict(data)
	assert_near(chart.time_of(4.0), 2.5, 1e-6, "0.5 с + 4 доли × 0.5 с")


func test_hold_seconds_override_applies_only_in_wait() -> void:
	var data := _base()
	data.cues = [{"beat": 0, "gesture": "hold", "ch": "A", "hold_beats": 2, "hold_s": 3.0}]
	var cue := Chart.from_dict(data).cues[0]
	assert_near(cue.hold_seconds(Tempo.Mode.WAIT, 0.5), 3.0, 1e-6)
	assert_near(cue.hold_seconds(Tempo.Mode.RHYTHM, 0.5), 1.0, 1e-6)


func test_reports_errors() -> void:
	var data := _base()
	data.bpm = 0
	data.cues = [
		{"beat": 4, "gesture": "jump", "ch": "A"},
		{"beat": 2, "gesture": "tap"},
		{"beat": 5, "gesture": "grade", "ch": "A", "zone": [0.6, 0.3]},
		{"beat": 6, "gesture": "hold", "ch": "B"},
	]
	var chart := Chart.from_dict(data)
	assert_true(not chart.is_valid(), "чарт с ошибками некорректен")
	var text := "\n".join(PackedStringArray(chart.errors))
	for fragment in ["bpm", "jump", "ch должен", "по возрастанию", "zone", "hold_beats"]:
		assert_true(text.contains(fragment), "есть ошибка про «%s»: %s" % [fragment, text])


func test_sync_mode() -> void:
	var data := _base()
	data.cues = [{"beat": 0, "gesture": "none"}]
	assert_eq(Chart.from_dict(data).sync, Chart.SYNC_CUES, "по умолчанию — по подсказкам")
	data.sync = "music"
	assert_eq(Chart.from_dict(data).sync, Chart.SYNC_MUSIC)
	data.sync = "beat"
	assert_true(not Chart.from_dict(data).is_valid(), "неизвестный sync — ошибка")


func test_empty_chart_is_invalid() -> void:
	assert_true(not Chart.from_dict(_base()).is_valid(), "без подсказок чарт некорректен")
	assert_true(not Chart.load_file("res://data/charts/missing.json").is_valid(), "нет файла — некорректен")


func test_shipped_greybox_chart_is_valid() -> void:
	var chart := Chart.load_file("res://data/charts/greybox.json")
	assert_true(chart.is_valid(), "greybox.json: %s" % [chart.errors])
	assert_true(chart.cues.size() > 0, "в чарте есть подсказки")
