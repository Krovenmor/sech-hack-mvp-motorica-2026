class_name Popups
extends RefCounted
## Всплывающие надписи: оценки подсказок, «ещё раз», «лишний жест». Живут POPUP_S
## по реальным часам. Светлая подложка и тёмный текст — как у верхних панелей игры.

const POPUP_S := 1.5
const FADE_S := 0.25
const RISE_PX := 12.0
const PADDING := Vector2(16, 16)

var _items: Array[Dictionary] = []


func add(text: String, color: Color, pos: Vector2) -> void:
	# Новая оценка заменяет предыдущую на том же месте, чтобы строки не сливались.
	_items.assign(_items.filter(func(item: Dictionary) -> bool: return not (item.pos as Vector2).is_equal_approx(pos)))
	_items.append({"text": text, "color": color, "pos": pos, "born": _clock()})


func clear() -> void:
	_items.clear()


func prune() -> void:
	var now_s := _clock()
	_items.assign(_items.filter(func(item: Dictionary) -> bool: return now_s - item.born < POPUP_S))


func draw(canvas: CanvasItem, font: Font, size: int = 28) -> void:
	if font == null:
		return
	var now_s := _clock()
	var view := canvas.get_viewport_rect().size
	for item in _items:
		var age: float = now_s - item.born
		var alpha := clampf((POPUP_S - age) / FADE_S, 0.0, 1.0)
		var width := minf(font.get_string_size(item.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x, minf(900.0, view.x - 48.0 - PADDING.x * 2.0))
		var text_size := font.get_multiline_string_size(item.text, HORIZONTAL_ALIGNMENT_CENTER, width, size)
		var box_size := Vector2(width, text_size.y) + PADDING * 2.0
		var pos: Vector2 = item.pos - Vector2(0, minf(age / 0.25, 1.0) * RISE_PX) - box_size / 2.0
		pos.x = clampf(pos.x, 24.0, maxf(24.0, view.x - box_size.x - 24.0))
		pos.y = clampf(pos.y, 24.0, maxf(24.0, view.y - box_size.y - 24.0))
		var rect := Rect2(pos, box_size)
		Sketch.rounded_rect(canvas, rect, Color(1, 1, 1, 0.8 * alpha), 18.0)
		canvas.draw_multiline_string(font, pos + PADDING + Vector2(0, font.get_ascent(size)), item.text,
			HORIZONTAL_ALIGNMENT_CENTER, width, size, -1, Color(Color("1d1f24"), alpha))


static func _clock() -> float:
	return Time.get_ticks_msec() / 1000.0
