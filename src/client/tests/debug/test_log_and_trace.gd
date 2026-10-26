extends TestCase

const RHYTHM := Tempo.Mode.RHYTHM
const WAIT := Tempo.Mode.WAIT


func _judge(data: Dictionary, mode: Tempo.Mode) -> CueJudge:
	var errors: Array[String] = []
	var full := {"beat": 0}
	full.merge(data)
	return JudgeFactory.create(Cue.from_dict(full, errors, "test"), mode, Timing.new(), 10.0, 0.6)


# --- Журнал ---

func test_log_format_and_levels() -> void:
	assert_eq(Log.format(Log.Level.INFO, "run", "старт", 1.5), "[    1.500] INFO  run   старт")
	assert_eq(Log.parse_level("debug"), Log.Level.DEBUG)
	assert_eq(Log.parse_level("шум", Log.Level.ERROR), Log.Level.ERROR, "неизвестный уровень — запасной")


func test_log_skips_lines_below_level() -> void:
	var saved := Log.level
	Log.level = Log.Level.INFO
	var before := Log.recent.size()
	Log.debug("test", "не видно")
	assert_eq(Log.recent.size(), before, "DEBUG при уровне INFO не пишется")
	assert_true(not Log.enabled(Log.Level.DEBUG))
	assert_true(Log.enabled(Log.Level.ERROR))
	Log.level = saved


# --- Таймлайн ---

func test_trace_windows_close_and_resolve() -> void:
	TimelineTrace.clear()
	var now := TimelineTrace.now()
	TimelineTrace.add_window(3, &"press", Emg.A, now, INF, now, INF, now)
	TimelineTrace.add_window(3, &"release", Emg.A, now + 1.0, now + 1.5, now + 1.1, now + 1.2, now + 1.2)
	TimelineTrace.close_window(3, &"press", now + 0.4)
	assert_near(TimelineTrace.windows[0].to, now + 0.4, 1e-9, "Ожидание: окно начала закрыто жестом")
	TimelineTrace.resolve(3, CueResult.Grade.GOOD, now + 2.0, &"release")
	assert_eq(TimelineTrace.windows[0].grade, -1, "фильтр по виду окна")
	assert_eq(TimelineTrace.windows[1].grade, CueResult.Grade.GOOD)
	TimelineTrace.resolve(3, CueResult.Grade.PERFECT, now + 2.0)
	assert_eq(TimelineTrace.windows[0].grade, CueResult.Grade.PERFECT, "итог — оставшимся окнам")
	TimelineTrace.clear()


func test_trace_close_open_on_abort() -> void:
	TimelineTrace.clear()
	var now := TimelineTrace.now()
	TimelineTrace.add_window(0, &"press", Emg.A, now, INF, now, INF, now)
	TimelineTrace.add_window(1, &"press", Emg.A, now, now + 0.5, now, now + 0.2, now)
	TimelineTrace.close_open(now + 1.0)
	assert_near(TimelineTrace.windows[0].to, now + 1.0, 1e-9, "открытое окно закрыто")
	assert_near(TimelineTrace.windows[1].to, now + 0.5, 1e-9, "закрытое не тронуто")
	assert_eq(TimelineTrace.windows[0].grade, -1, "без оценки")
	TimelineTrace.clear()


func test_trace_stray_and_sound_rows() -> void:
	TimelineTrace.clear()
	var now := TimelineTrace.now()
	TimelineTrace.add_input(now, Emg.A, true)
	TimelineTrace.add_input(now + 0.1, Emg.A, false)
	TimelineTrace.mark_stray(Emg.A, 0.42)
	assert_true(TimelineTrace.inputs[0].stray, "помечено последнее начало жеста канала")
	assert_near(TimelineTrace.inputs[0].offset, 0.42, 1e-9)
	assert_true(not TimelineTrace.inputs[1].stray)
	TimelineTrace.sound_started(1, "meow.mp3", &"Voice", now)
	TimelineTrace.sound_started(2, "release", &"Voice", now + 0.1)
	assert_eq(TimelineTrace.sounds[1].row, 1, "наложившийся звук — во второй ряд")
	TimelineTrace.sound_ended(1, now + 0.2)
	TimelineTrace.sound_started(3, "happy", &"Sfx", now + 0.3)
	assert_eq(TimelineTrace.sounds[2].row, 0, "первый ряд освободился")
	TimelineTrace.clear()


# --- Окна судей совпадают с судейством ---

func test_input_window_matches_accepts_onset() -> void:
	for mode: Tempo.Mode in [RHYTHM, WAIT]:
		for data: Dictionary in [{"gesture": "tap", "ch": "A"}, {"gesture": "hold", "ch": "A", "hold_beats": 2, "hold_s": 1.0}, {"gesture": "none"}]:
			var judge := _judge(data, mode)
			var window := judge.input_window()
			var label := "%s / %s" % [Tempo.mode_key(mode), data.gesture]
			assert_true(judge.accepts_onset(Emg.A, window.x + 0.001), label + ": начало окна")
			assert_true(not judge.accepts_onset(Emg.A, window.x - 0.001), label + ": до окна")
			if not is_inf(window.y):
				assert_true(judge.accepts_onset(Emg.A, window.y - 0.001), label + ": конец окна")
				assert_true(not judge.accepts_onset(Emg.A, window.y + 0.001), label + ": после окна")


func test_release_window_matches_release_judging() -> void:
	for mode: Tempo.Mode in [RHYTHM, WAIT]:
		var label := Tempo.mode_key(mode)
		var inside := _judge({"gesture": "hold", "ch": "A", "hold_beats": 2, "hold_s": 1.0}, mode) as HoldJudge
		inside.on_onset(Emg.A, 10.0, true, 0.9)
		var window := inside.release_window()
		inside.on_release(Emg.A, window.y - 0.001, 1.0, 0.6)
		assert_true(inside.is_resolved() and inside.result.error == &"", label + ": в окне — без ошибки")
		var late := _judge({"gesture": "hold", "ch": "A", "hold_beats": 2, "hold_s": 1.0}, mode) as HoldJudge
		late.on_onset(Emg.A, 10.0, true, 0.9)
		late.on_release(Emg.A, late.release_window().y + 0.001, 1.0, 0.6)
		assert_eq(late.result.error, &"late_release", label + ": после окна — поздно")
		var early := _judge({"gesture": "hold", "ch": "A", "hold_beats": 2, "hold_s": 1.0}, mode) as HoldJudge
		early.on_onset(Emg.A, 10.0, true, 0.9)
		early.on_release(Emg.A, early.release_window().x - 0.001, 1.0, 0.6)
		assert_true(not early.is_resolved() or early.result.error == &"early_release", label + ": до окна — рано")
