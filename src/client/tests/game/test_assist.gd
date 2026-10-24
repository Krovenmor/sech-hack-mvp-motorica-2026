extends TestCase

const OPEN_A: Array[bool] = [true, false]
const CLOSED: Array[bool] = [false, false]

var assisted: Array = []


func _tracker() -> AssistTracker:
	var tracker := AssistTracker.new()
	tracker.reset(PackedFloat32Array([0.2, 0.2]))
	tracker.assisted.connect(func(ch: int, threshold: float) -> void: assisted.append([ch, threshold]))
	return tracker


## Слабая попытка: подъём до 75 % текущего порога и спад в покой.
func _weak_attempt(tracker: AssistTracker, open: Array[bool]) -> void:
	var th := tracker.threshold(Emg.A)
	for share in [0.0, 0.4, 0.75, 0.75, 0.4, 0.0]:
		tracker.feed(PackedFloat32Array([th * share, 0.0]), open)


func test_three_weak_attempts_lower_threshold() -> void:
	var tracker := _tracker()
	_weak_attempt(tracker, OPEN_A)
	_weak_attempt(tracker, OPEN_A)
	assert_eq(assisted.size(), 0, "двух попыток мало")
	_weak_attempt(tracker, OPEN_A)
	assert_eq(assisted.size(), 1)
	assert_eq(assisted[0][0], Emg.A)
	assert_near(assisted[0][1], 0.18, 1e-6, "порог −10 %")
	assert_near(tracker.threshold(Emg.A), 0.18, 1e-6)


func test_attempts_without_open_cue_do_not_count() -> void:
	var tracker := _tracker()
	for i in 5:
		_weak_attempt(tracker, CLOSED)
	assert_eq(assisted.size(), 0, "в паузах между подсказками страховка молчит")


func test_onset_resets_series() -> void:
	var tracker := _tracker()
	_weak_attempt(tracker, OPEN_A)
	_weak_attempt(tracker, OPEN_A)
	tracker.on_onset(Emg.A)
	_weak_attempt(tracker, OPEN_A)
	assert_eq(assisted.size(), 0, "получившийся жест обнуляет серию")


func test_crossing_threshold_is_not_weak() -> void:
	var tracker := _tracker()
	for i in 3:
		for level in [0.02, 0.15, 0.3, 0.02]:
			tracker.feed(PackedFloat32Array([level, 0.0]), OPEN_A)
	assert_eq(assisted.size(), 0, "дотянул до порога — не слабая попытка")


func test_threshold_floor() -> void:
	var tracker := _tracker()
	for i in 60:
		_weak_attempt(tracker, OPEN_A)
	assert_near(tracker.threshold(Emg.A), 0.1, 1e-6, "не ниже половины исходного")
	assert_near(tracker.threshold(Emg.B), 0.2, 1e-6, "другой канал не тронут")
