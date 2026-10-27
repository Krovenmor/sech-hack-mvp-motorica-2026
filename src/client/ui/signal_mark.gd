@tool
class_name SignalMark
extends Control
## Значок канала в индикаторе сигнала (ui/signal_indicator.tscn): иконка жеста и метка статуса.
## Смысл несёт форма, а не только цвет (ГДД 9.4): круг — хорошо, треугольник — внимание,
## квадрат — нет связи. В редакторе — «хорошо», в игре — EmgInput.quality.

const COLORS: Array[Color] = [Color("2a9d8f"), Color("e9a03b"), Color("d1495b")]
const CHANNEL_COLORS: Array[Color] = [Color("f28c28"), Color("3a8ee6")]

## Канал: 0 — A («Сжать»), 1 — B («Разжать»).
@export_range(0, 1) var channel := 0:
	set(value):
		channel = value
		queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	if not Engine.is_editor_hint() and is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	var status := SignalQuality.Status.OK if Engine.is_editor_hint() else EmgInput.quality.status(channel)
	var middle := size.y / 2.0
	Sketch.hand(self, Vector2(size.x * 0.33, middle + 6.0), 1.0 if channel == Emg.A else 0.0, 1.0 if channel == Emg.B else 0.0, CHANNEL_COLORS[channel], 0.22)
	_draw_mark(Vector2(size.x * 0.74, middle), status)


func _draw_mark(center: Vector2, status: SignalQuality.Status) -> void:
	var color := COLORS[status]
	match status:
		SignalQuality.Status.OK:
			draw_circle(center, 11.0, color)
		SignalQuality.Status.WARN:
			draw_colored_polygon(PackedVector2Array([center + Vector2(0, -13), center + Vector2(13, 11), center + Vector2(-13, 11)]), color)
			draw_line(center + Vector2(0, -4), center + Vector2(0, 3), Color.WHITE, 3.0)
			draw_circle(center + Vector2(0, 7), 1.8, Color.WHITE)
		SignalQuality.Status.BAD:
			draw_rect(Rect2(center - Vector2(11, 11), Vector2(22, 22)), color)
			draw_line(center + Vector2(-6, -6), center + Vector2(6, 6), Color.WHITE, 3.0)
			draw_line(center + Vector2(6, -6), center + Vector2(-6, 6), Color.WHITE, 3.0)
