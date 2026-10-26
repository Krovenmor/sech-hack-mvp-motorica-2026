class_name CueJudge
extends RefCounted
## Судья одной подсказки. Получает жесты и уровни на таймлайне прохождения
## (секунды) и один раз выносит CueResult.
## Ритм: всё решается в окне вокруг момента подсказки.
## Ожидание: подсказка ждёт сколько нужно, ошибка — неудачная попытка.

signal feedback(event_name: StringName, data: Dictionary)

const PERFECT := CueResult.Grade.PERFECT
const GOOD := CueResult.Grade.GOOD
const MISS := CueResult.Grade.MISS

var cue: Cue
var mode: Tempo.Mode
var timing: Timing
## Ритм — момент подсказки по треку; Ожидание — момент, когда подсказка открылась.
var target: float
var result: CueResult
var failed_attempts := 0

var _first_error: StringName = &""
var _window_peak := PackedFloat32Array([0.0, 0.0])


func _init(p_cue: Cue, p_mode: Tempo.Mode, p_timing: Timing, p_target: float) -> void:
	cue = p_cue
	mode = p_mode
	timing = p_timing
	target = p_target


func is_resolved() -> bool:
	return result != null


func is_rhythm() -> bool:
	return mode == Tempo.Mode.RHYTHM


## Подходит ли канал к подсказке — при выборе, какому судье отдать жест.
func matches_channel(ch: int) -> bool:
	return cue.channel == ch


## Окно, в котором принимается начало жеста (from, to), — для отладочного таймлайна,
## повторяет accepts_onset. В Ожидании окно открыто до итога: to = INF.
func input_window() -> Vector2:
	if is_rhythm():
		return Vector2(target - timing.good, target + timing.good_late)
	return Vector2(target, INF)


## Часть окна, где начало жеста — «Отлично». В Ожидании «Отлично» не зависит от времени.
func perfect_window() -> Vector2:
	if is_rhythm():
		return Vector2(target - timing.perfect, target + timing.perfect_late)
	return input_window()


func accepts_onset(_ch: int, t: float) -> bool:
	if is_resolved():
		return false
	if is_rhythm():
		return timing.in_good(t - target)
	return t >= target


func wants_release(_ch: int) -> bool:
	return false


func on_onset(_ch: int, _t: float, _clean: bool, _selectivity: float) -> void:
	pass


func on_release(_ch: int, _t: float, _duration: float, _peak: float) -> void:
	pass


func on_levels(_t: float, _levels: PackedFloat32Array) -> void:
	pass


func update(_t: float) -> void:
	pass


## Запоминает пик уровней, пока подсказка открыта: по нему видно, тянулся ли игрок
## к порогу, даже если жест так и не включился.
func observe(levels: PackedFloat32Array) -> void:
	for ch in Emg.CHANNEL_COUNT:
		_window_peak[ch] = maxf(_window_peak[ch], levels[ch])


func window_peak(ch: int) -> float:
	return _window_peak[ch]


func _resolve(grade: CueResult.Grade, error: StringName = &"", metrics: Dictionary = {}) -> void:
	if is_resolved():
		return
	if error == &"" and grade != PERFECT:
		error = _first_error
	var full := metrics.duplicate()
	if cue.channel >= 0 and not full.has("window_peak"):
		full["window_peak"] = _window_peak[cue.channel]
	result = CueResult.new(grade, error, failed_attempts, full)


## Ошибка жеста: в Ритме подсказка проиграна, в Ожидании — неудачная попытка.
func _error(error: StringName, t: float, metrics: Dictionary = {}) -> void:
	if is_rhythm():
		_resolve(MISS, error, metrics)
		return
	failed_attempts += 1
	if _first_error == &"":
		_first_error = error
	feedback.emit(&"attempt_failed", {"error": error, "t": t})
	if failed_attempts >= timing.max_attempts:
		_resolve(MISS, error, metrics)


func _grade_by_offset(offset: float, clean: bool) -> CueResult.Grade:
	return PERFECT if clean and timing.in_perfect(offset) else GOOD


## Оценка начала жеста в Ожидании: чисто и с первой попытки — «Отлично».
func _grade_wait_start(clean: bool) -> CueResult.Grade:
	return PERFECT if clean and failed_attempts == 0 else GOOD
