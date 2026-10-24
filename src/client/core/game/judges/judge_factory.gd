class_name JudgeFactory
extends RefCounted
## Судья по типу жеста подсказки.


static func create(cue: Cue, mode: Tempo.Mode, timing: Timing, target: float, seconds_per_beat: float) -> CueJudge:
	match cue.gesture:
		Cue.Gesture.TAP:
			return TapJudge.new(cue, mode, timing, target)
		Cue.Gesture.HOLD:
			return HoldJudge.new(cue, mode, timing, target, cue.hold_seconds(mode, seconds_per_beat))
		Cue.Gesture.GRADE:
			return GradeJudge.new(cue, mode, timing, target)
	return TrapJudge.new(cue, mode, timing, target)
