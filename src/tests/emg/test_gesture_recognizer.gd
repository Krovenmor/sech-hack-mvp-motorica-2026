extends TestCase

var onsets: Array[Dictionary] = []
var releases: Array[Dictionary] = []


func _recognizer() -> GestureRecognizer:
	var rec := GestureRecognizer.new()
	rec.onset.connect(func(ch: int, t: int, clean: bool, selectivity: float) -> void:
		onsets.append({"ch": ch, "t": t, "clean": clean, "selectivity": selectivity}))
	rec.release.connect(func(ch: int, t: int, duration: int, peak: float) -> void:
		releases.append({"ch": ch, "t": t, "duration": duration, "peak": peak}))
	return rec


func _signal() -> SyntheticSignal:
	var gen := SyntheticSignal.new()
	gen.baseline = 0.0
	return gen


func _feed(rec: GestureRecognizer, gen: SyntheticSignal, duration_s: float) -> void:
	for frame: Array in gen.render(duration_s, 100.0):
		rec.feed(frame[0], frame[1])


func _onsets_of(ch: int) -> Array:
	return onsets.filter(func(o: Dictionary) -> bool: return o.ch == ch)


func test_short_spike_is_ignored() -> void:
	var rec := _recognizer()
	var gen := _signal().contraction(Emg.A, 0.5, 0.02, 0.8, 0.0)
	_feed(rec, gen, 1.0)
	assert_eq(onsets.size(), 0, "всплеск короче min_duration не жест")


func test_onset_time_is_threshold_crossing() -> void:
	var rec := _recognizer()
	# Подъём 0 → 0.8 за 100 мс: порог 0.2 пересекается в кадре 1.03 с.
	var gen := _signal().contraction(Emg.A, 1.0, 0.5, 0.8, 0.1)
	_feed(rec, gen, 2.0)
	assert_eq(onsets.size(), 1, "одно начало жеста")
	assert_eq(onsets[0].t, 1_030_000, "время начала — пересечение порога")
	assert_true(onsets[0].clean, "без соседнего канала жест чистый")


func test_hysteresis_keeps_single_gesture() -> void:
	var rec := _recognizer()
	# После включения уровень скачет 0.15 ↔ 0.25 — выше порога выключения 0.12.
	var gen := _signal().contraction(Emg.A, 0.0, 2.0, 0.15, 0.0)
	gen.contraction(Emg.A, 0.5, 0.3, 0.25, 0.0)
	gen.contraction(Emg.A, 1.0, 0.3, 0.25, 0.0)
	gen.contraction(Emg.A, 1.5, 0.3, 0.25, 0.0)
	_feed(rec, gen, 3.0)
	assert_eq(onsets.size(), 1, "колебания над порогом выключения — один жест")
	assert_eq(releases.size(), 1, "один конец жеста")
	assert_eq(releases[0].duration, 1_500_000, "длительность от пересечения до спада")


func test_release_reports_peak() -> void:
	var rec := _recognizer()
	_feed(rec, _signal().contraction(Emg.B, 0.2, 0.4, 0.7), 1.0)
	assert_eq(releases.size(), 1)
	assert_eq(releases[0].ch, Emg.B)
	assert_near(releases[0].peak, 0.7, 1e-4, "пик удержания")


func test_new_gesture_needs_release_first() -> void:
	var rec := _recognizer()
	var gen := _signal().contraction(Emg.A, 0.2, 0.3, 0.6, 0.0)
	gen.contraction(Emg.A, 0.8, 0.3, 0.6, 0.0)
	_feed(rec, gen, 1.5)
	assert_eq(onsets.size(), 2, "после спада возможен новый жест")
	assert_eq(releases.size(), 2)


func test_coactivation_marks_both_unclean() -> void:
	var rec := _recognizer()
	var gen := _signal().contraction(Emg.A, 0.5, 0.4, 0.6)
	gen.contraction(Emg.B, 0.5, 0.4, 0.55)
	_feed(rec, gen, 1.5)
	assert_eq(onsets.size(), 2, "оба канала включились")
	for onset in onsets:
		assert_true(not onset.clean, "коконтракция: канал %s не чистый" % Emg.channel_label(onset.ch))


func test_dominant_channel_with_crosstalk_is_clean() -> void:
	var rec := _recognizer()
	var gen := _signal().contraction(Emg.A, 0.5, 0.5, 0.9)
	gen.crosstalk = 0.3
	_feed(rec, gen, 1.5)
	var a := _onsets_of(Emg.A)
	assert_eq(a.size(), 1)
	assert_true(a[0].clean, "доминирующий канал при наводке чистый")
	assert_true(a[0].selectivity > 0.7, "селективность доминирующего канала высокая")
	for onset in _onsets_of(Emg.B):
		assert_true(not onset.clean, "наводка в соседний канал не чистая")
