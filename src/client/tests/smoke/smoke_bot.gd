class_name SmokeBot
extends EmgSource
## Источник для прогона сцен — «идеальный игрок». Смотрит на открытых судей
## прохождения и выдаёт нужный уровень канала: тап, удержание до сигнала, уровень
## в центре зоны, покой на ловушках. Уровни выставляет SmokeRunner каждый кадр.
## Режим reactive жмёт, как человек: в Ожидании — через WAIT_REACTION_S после того, как
## персонаж начал просить (call_start), не глядя, открыт ли уже судья; в Ритме — на
## до RHYTHM_LATE_S позже доли, в пределах окна конкретной записи.

const PRESS := 0.8
const TAP_S := 0.15
## Ожидание: «реакция» бота на подсказку.
const WAIT_REACTION_S := 0.25
## Ритм: насколько бот запаздывает за долей.
const RHYTHM_LATE_S := 0.2

var levels := PackedFloat32Array([0.0, 0.0])
## Кадров нет — как обрыв связи с датчиками.
var muted := false


func _init() -> void:
	kind = Kind.NORMALIZED


func get_display_name() -> String:
	return "Бот прогона сцен"


func get_key() -> String:
	return "bot"


func poll(now_usec: int) -> void:
	if not muted:
		frame_ready.emit(now_usec, levels)


static func desired_levels(game: MiniGameBase, reactive: bool = false) -> PackedFloat32Array:
	var out := PackedFloat32Array([0.0, 0.0])
	var seq := game.sequencer
	if seq == null or seq.is_finished():
		return out
	var t := game.now()
	if reactive and seq.mode == Tempo.Mode.WAIT:
		var index := seq.current_index()
		var cue := seq.chart.cues[index]
		var judge := seq.judge(index)
		var start := game.call_start(index) + WAIT_REACTION_S
		if cue.channel >= 0 and t >= start and not seq.is_cue_resolved(index):
			out[cue.channel] = _level_for(judge, cue, t, start)
		return out
	for index: int in seq.open_indices():
		var judge := seq.judge(index)
		if judge == null or judge.is_resolved() or judge.cue.channel < 0:
			continue
		var late := minf(RHYTHM_LATE_S, maxf(0.0, judge.timing.good_late - 0.02))
		var start := judge.target + (WAIT_REACTION_S if not judge.is_rhythm() else late if reactive else 0.0)
		if t >= start:
			out[judge.cue.channel] = _level_for(judge, judge.cue, t, start)
	return out


## Уровень канала для подсказки: удержание — до сигнала «отпусти», градация — центр
## зоны, тап — короткое нажатие. judge может быть null, если подсказка ещё не открыта.
static func _level_for(judge: CueJudge, cue: Cue, t: float, start: float) -> float:
	match cue.gesture:
		Cue.Gesture.HOLD:
			var hold := judge as HoldJudge
			if hold != null and hold.is_holding() and hold.hold_progress(t) >= 1.0:
				return 0.0
			return PRESS
		Cue.Gesture.GRADE:
			return (cue.zone.x + cue.zone.y) / 2.0
	return PRESS if t < start + TAP_S else 0.0
