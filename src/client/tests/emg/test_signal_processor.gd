extends TestCase

const RATE := 2000.0


## Синусоида частоты hz на обоих каналах, seconds секунд.
func _sine(hz: float, amplitude: float, seconds: float, rate: float = RATE) -> PackedFloat32Array:
	var block := PackedFloat32Array()
	block.resize(int(seconds * rate) * Emg.CHANNEL_COUNT)
	for i in block.size():
		block[i] = amplitude * sin(TAU * hz * (i / Emg.CHANNEL_COUNT) / rate)
	return block


## Средняя огибающая канала A после установления фильтров (после первой секунды).
func _settled(frames: Array) -> float:
	var total := 0.0
	var count := 0
	for frame: Array in frames:
		if frame[0] >= 1000000:
			total += frame[1][Emg.A]
			count += 1
	return total / count


func test_mains_and_drift_are_filtered_out() -> void:
	assert_true(_settled(SignalProcessor.new().feed_raw(0, _sine(50.0, 1.0, 3.0), RATE)) < 0.03, "сетевая наводка 50 Гц вырезана")
	assert_true(_settled(SignalProcessor.new().feed_raw(0, _sine(0.7, 1.0, 3.0), RATE)) < 0.01, "дрейф ниже полосы убран")
	assert_near(_settled(SignalProcessor.new().feed_raw(0, _sine(120.0, 1.0, 3.0), RATE)), sqrt(0.5), 0.04, "сигнал в полосе проходит: RMS синуса")


## Медленное устройство: полоса выше Найквиста не ставится, а режекция и огибающая работают.
func test_slow_device_still_filters_mains() -> void:
	assert_true(_settled(SignalProcessor.new().feed_raw(0, _sine(50.0, 1.0, 3.0, 500.0), 500.0)) < 0.03)
	assert_near(_settled(SignalProcessor.new().feed_raw(0, _sine(120.0, 1.0, 3.0, 500.0), 500.0)), sqrt(0.5), 0.05)


## Кадры огибающей — 100 в секунду с метками времени отсчётов, пока фильтры выходят на режим —
## ни одного, и не зависят от того, какими пачками пришёл сигнал.
func test_envelope_frames_do_not_depend_on_blocks() -> void:
	var block := _sine(120.0, 1.0, 1.0)
	var whole := SignalProcessor.new().feed_raw(1000, block, RATE)
	assert_true(absi(whole.size() - roundi((1.0 - SignalProcessor.SETTLE_S) * SignalProcessor.ENVELOPE_RATE_HZ)) <= 1, "кадров %d" % whole.size())
	assert_true(whole[0][0] >= 1000 + SignalProcessor.SETTLE_S * 1e6 - 1e6 / RATE, "первый кадр — после установления")
	assert_eq(whole[1][0] - whole[0][0], 10000, "шаг 10 мс")
	var processor := SignalProcessor.new()
	var pieces := []
	var at := 0
	var sizes := [17, 333, 2, 101]
	var i := 0
	while at < block.size() / Emg.CHANNEL_COUNT:
		var count := mini(sizes[i % sizes.size()], block.size() / Emg.CHANNEL_COUNT - at)
		pieces.append_array(processor.feed_raw(1000 + roundi(at * 1e6 / RATE), block.slice(at * 2, (at + count) * 2), RATE))
		at += count
		i += 1
	assert_eq(pieces.size(), whole.size())
	assert_eq(pieces[57][0], whole[57][0])
	assert_near(pieces[57][1][Emg.A], whole[57][1][Emg.A], 1e-6)


## Сырой сигнал с наводкой в 5 раз сильнее покоя и дрейфом: огибающая — как у сценария, жест
## распознан вовремя.
func test_raw_signal_through_pipeline() -> void:
	var gen := SyntheticSignal.new(4)
	gen.baseline = 0.02
	gen.mains = 0.1
	gen.drift = 0.5
	gen.contraction(Emg.A, 1.5, 1.0, 0.6)
	var frames := SignalProcessor.new().feed_raw(0, gen.raw_block(0.0, int(3.5 * RATE), RATE), RATE)
	var rest := []
	var hold := []
	for frame: Array in frames:
		var t: float = frame[0] / 1e6
		if t > 0.8 and t < 1.4:
			rest.append(frame[1][Emg.A])
		elif t > 1.7 and t < 2.4:
			hold.append(frame[1][Emg.A])
	assert_near(CalibrationBuilder.mean(rest), 0.02, 0.006, "покой — без наводки и дрейфа")
	assert_near(CalibrationBuilder.mean(hold), 0.62, 0.05, "сокращение")
	var recognizer := GestureRecognizer.new()
	var onsets := []
	recognizer.onset.connect(func(ch: int, t: int, _clean: bool, _selectivity: float) -> void: onsets.append([ch, t]))
	var calibration := EmgCalibration.uniform(0.02, 0.003, 0.6)
	for frame: Array in frames:
		recognizer.feed(frame[0], PackedFloat32Array([calibration.normalize(0, frame[1][0]), calibration.normalize(1, frame[1][1])]))
	assert_eq(onsets.size(), 1, "один жест: %s" % str(onsets))
	if onsets.size() == 1:
		assert_eq(onsets[0][0], Emg.A)
		assert_true(onsets[0][1] >= 1500000 and onsets[0][1] <= 1560000, "порог пересечён в %d мкс — задержка огибающей не больше 60 мс" % onsets[0][1])


func test_recording_round_trip_and_label_calibration() -> void:
	var gen := SyntheticSignal.new(9)
	gen.baseline = 0.03
	gen.mains = 0.05
	gen.contraction(Emg.A, 2.0, 3.0, 0.7)
	gen.contraction(Emg.B, 7.0, 3.0, 0.5)
	var recording := EmgRecording.new()
	recording.rate_hz = RATE
	recording.title = "синтетика"
	recording.samples = gen.raw_block(0.0, int(11.0 * RATE), RATE)
	recording.labels.append({"start": 2.0, "end": 5.0, "gesture": "squeeze"})
	recording.labels.append({"start": 7.0, "end": 10.0, "gesture": "open"})
	var path := temp_dir().path_join("test.emgr")
	assert_eq(recording.save(path), OK)
	var loaded := EmgRecording.load_file(path)
	assert_true(loaded != null, "запись читается")
	if loaded == null:
		return
	assert_eq(loaded.rate_hz, RATE)
	assert_eq(loaded.kind, EmgSource.Kind.RAW)
	assert_eq(loaded.frame_count(), recording.frame_count())
	assert_near(loaded.samples[12345], recording.samples[12345], 1e-9)
	assert_eq(loaded.gesture_at(3.0), "squeeze")
	assert_eq(loaded.gesture_at(6.0), "")
	var calibration := loaded.calibration()
	assert_near(calibration.rest_mean[Emg.A], 0.03, 0.008, "покой по меткам")
	assert_near(calibration.mvc[Emg.A], 0.73, 0.08, "сжатие — по метке squeeze")
	assert_near(calibration.mvc[Emg.B], 0.53, 0.08, "раскрытие — по метке open")


## Реплей отдаёт отсчёты по времени и идёт по кругу; после подвисания не догоняет.
func test_replay_plays_in_real_time_and_loops() -> void:
	var recording := EmgRecording.new()
	recording.rate_hz = 1000.0
	recording.samples.resize(1000 * Emg.CHANNEL_COUNT)
	for i in 1000:
		recording.samples[i * 2] = i
	var source := ReplayEmgSource.new(recording, "res://x.emgr")
	assert_eq(source.kind, EmgSource.Kind.RAW)
	assert_eq(source.get_key(), "replay:x.emgr")
	var blocks := []
	source.samples_ready.connect(func(t_usec: int, block: PackedFloat32Array) -> void: blocks.append([t_usec, block]))
	source.start()
	source.poll(5_000_000)
	source.poll(5_400_000)
	assert_eq(blocks.size(), 1)
	assert_eq(blocks[0][1].size(), 400 * 2, "за 0,4 с — 400 отсчётов")
	source.poll(5_800_000)
	source.poll(6_100_000)
	var looped: PackedFloat32Array = blocks[2][1]
	assert_eq(blocks[2][0], 5_800_000, "время первого отсчёта пачки")
	assert_eq(looped[(999 - 800) * 2], 999.0)
	assert_eq(looped[(1000 - 800) * 2], 0.0, "после конца — снова с начала")
	source.poll(9_100_000)
	assert_eq(blocks[3][1].size(), roundi(ReplayEmgSource.MAX_BLOCK_S * 1000) * 2, "подвисание пропускаем")
