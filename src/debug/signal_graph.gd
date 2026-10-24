class_name SignalGraph
extends Control
## Бегущий график уровней каналов: пороги включения и выключения, отметки жестов.

const COLORS: Array[Color] = [Color("f28c28"), Color("3a8ee6")]

@export var window_s := 5.0

var _origin_usec := Time.get_ticks_usec()
## (t, уровень A, уровень B), t — секунды от _origin_usec.
var _samples: Array[Vector3] = []
## (t, канал, 1 — начало жеста / 0 — конец).
var _marks: Array[Vector3] = []


func _ready() -> void:
	EmgInput.frame_processed.connect(_on_frame)
	EmgInput.onset.connect(_on_onset)
	EmgInput.release.connect(_on_release)


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))
	var now_s := _rel(Time.get_ticks_usec())
	for ch in Emg.CHANNEL_COUNT:
		var color := COLORS[ch]
		for threshold in [EmgInput.recognizer.on_threshold(ch), EmgInput.recognizer.off_threshold(ch)]:
			var y := _y(threshold)
			draw_line(Vector2(0, y), Vector2(size.x, y), Color(color, 0.35), 1.0)
		var points := PackedVector2Array()
		for s in _samples:
			points.append(Vector2(_x(s.x, now_s), _y(s.y if ch == Emg.A else s.z)))
		if points.size() >= 2:
			draw_polyline(points, color, 2.0)
	for m in _marks:
		var x := _x(m.x, now_s)
		draw_line(Vector2(x, 0), Vector2(x, size.y), Color(COLORS[int(m.y)], 0.9 if m.z > 0.5 else 0.35), 1.0)


func _on_frame(t_usec: int, levels: PackedFloat32Array) -> void:
	var t := _rel(t_usec)
	_samples.append(Vector3(t, levels[Emg.A], levels[Emg.B]))
	var cutoff := t - window_s
	while not _samples.is_empty() and _samples[0].x < cutoff:
		_samples.pop_front()
	while not _marks.is_empty() and _marks[0].x < cutoff:
		_marks.pop_front()


func _on_onset(ch: int, t_usec: int, _clean: bool, _selectivity: float) -> void:
	_marks.append(Vector3(_rel(t_usec), ch, 1.0))


func _on_release(ch: int, t_usec: int, _duration_usec: int, _peak: float) -> void:
	_marks.append(Vector3(_rel(t_usec), ch, 0.0))


func _rel(t_usec: int) -> float:
	return (t_usec - _origin_usec) / 1e6


func _x(t: float, now_s: float) -> float:
	return size.x * (1.0 - (now_s - t) / window_s)


func _y(level: float) -> float:
	return size.y * (1.0 - clampf(level / EmgCalibration.MAX_LEVEL, 0.0, 1.0))
