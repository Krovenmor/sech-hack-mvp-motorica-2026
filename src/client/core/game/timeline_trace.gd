class_name TimelineTrace
extends RefCounted
## Что было на таймлайне прохождения — для отладочного таймлайна (TimelineGraph): окна ввода
## судей, жесты, звуки и сетка долей. Пишет MiniGameBase. Время — секунды
## Time.get_ticks_usec(), как у графика сигнала, чтобы всё легло на одну ось.
## Хранятся последние KEEP_S секунд.

const KEEP_S := 12.0

## {index, kind: press / release / trap, ch, from, to, perfect_from, perfect_to, target,
## limit — передержка (только release, иначе NAN), grade — итог (-1 — ещё нет)}.
## to = INF — окно открыто до итога (Ожидание).
static var windows: Array[Dictionary] = []
## {t, ch, onset — начало (true) или конец жеста, stray — мимо окна, offset — от доли (NAN)}.
static var inputs: Array[Dictionary] = []
## {id, name, bus, from, to — INF, пока звучит, onset — начало слога призыва (NAN), row}.
## Время — когда звук слышно, с учётом задержки вывода.
static var sounds: Array[Dictionary] = []
## Сетка долей в Ритме: момент доли 0 и длина доли; NAN — сетки нет (Ожидание).
static var beat_zero := NAN
static var beat_s := 0.0


static func now() -> float:
	return Time.get_ticks_usec() / 1e6


static func set_beats(zero: float, seconds_per_beat: float) -> void:
	beat_zero = zero
	beat_s = seconds_per_beat


static func add_window(index: int, kind: StringName, ch: int, from: float, to: float, perfect_from: float, perfect_to: float, target: float, limit: float = NAN) -> void:
	_prune()
	windows.append({
		"index": index, "kind": kind, "ch": ch, "from": from, "to": to,
		"perfect_from": perfect_from, "perfect_to": perfect_to, "target": target,
		"limit": limit, "grade": -1,
	})


## Закрыть открытое до итога окно подсказки (Ожидание: жест начат).
static func close_window(index: int, kind: StringName, at: float) -> void:
	for window: Dictionary in windows:
		if window.index == index and window.kind == kind and is_inf(window.to):
			window.to = at


## Прохождение прервано: окна, открытые до итога, закрываются без оценки.
static func close_open(at: float) -> void:
	for window: Dictionary in windows:
		if is_inf(window.to):
			window.to = at


## Итог подсказки: окна получают оценку, открытые закрываются. kind — только окна этого вида.
static func resolve(index: int, grade: int, at: float, kind: StringName = &"") -> void:
	for window: Dictionary in windows:
		if window.index != index or window.grade >= 0 or (kind != &"" and window.kind != kind):
			continue
		window.grade = grade
		if is_inf(window.to):
			window.to = at


static func add_input(t: float, ch: int, onset: bool) -> void:
	_prune()
	inputs.append({"t": t, "ch": ch, "onset": onset, "stray": false, "offset": NAN})


## Последнее начало жеста канала не досталось судье.
static func mark_stray(ch: int, offset: float) -> void:
	for i in range(inputs.size() - 1, -1, -1):
		if inputs[i].ch == ch and inputs[i].onset:
			inputs[i].stray = true
			inputs[i].offset = offset
			return


static func sound_started(id: int, sound_name: String, bus: StringName, from: float, onset: float = NAN) -> void:
	_prune()
	var busy := false
	for sound: Dictionary in sounds:
		busy = busy or (sound.row == 0 and sound.to > from)
	sounds.append({"id": id, "name": sound_name, "bus": bus, "from": from, "to": INF, "onset": onset, "row": 1 if busy else 0})


static func sound_ended(id: int, at: float) -> void:
	for sound: Dictionary in sounds:
		if sound.id == id and is_inf(sound.to):
			sound.to = at


static func clear() -> void:
	windows.clear()
	inputs.clear()
	sounds.clear()
	beat_zero = NAN


static func _prune() -> void:
	var cutoff := now() - KEEP_S
	windows.assign(windows.filter(func(window: Dictionary) -> bool: return window.to >= cutoff))
	inputs.assign(inputs.filter(func(input: Dictionary) -> bool: return input.t >= cutoff))
	# Звук без конца дольше KEEP_S — потерянный (музыка сюда не пишется), не тянем его вечно.
	sounds.assign(sounds.filter(func(sound: Dictionary) -> bool: return sound.to >= cutoff and sound.from >= cutoff - KEEP_S))
