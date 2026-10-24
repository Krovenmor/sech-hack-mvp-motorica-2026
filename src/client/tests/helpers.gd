class_name TestRuns
extends RefCounted
## Заготовки итогов прохождения для тестов.


## Прохождение из оценок; metrics[i] (если есть) — метрики i-й подсказки.
static func make(grades: Array, mode: Tempo.Mode = Tempo.Mode.RHYTHM, metrics: Array = [], errors: Array = []) -> RunResult:
	var run := RunResult.new("test.chart", "test", mode)
	for i in grades.size():
		var cue := Cue.new()
		cue.gesture = Cue.Gesture.TAP
		cue.channel = Emg.A
		var error: StringName = errors[i] if i < errors.size() else (&"" if grades[i] == CueResult.Grade.PERFECT else &"no_input")
		var cue_metrics: Dictionary = metrics[i] if i < metrics.size() else {}
		run.add(i, cue, CueResult.new(grades[i], error, 0, cue_metrics))
	return run


static func repeat(grade: CueResult.Grade, n: int) -> Array:
	var out := []
	for i in n:
		out.append(grade)
	return out
