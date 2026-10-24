class_name Popups
extends RefCounted
## Всплывающие надписи: оценки подсказок, «ещё раз», «лишний жест». Живут POPUP_S
## по реальным часам, всплывают и тают.

const POPUP_S := 0.9
const RISE_PX := 60.0

var _items: Array[Dictionary] = []


func add(text: String, color: Color, pos: Vector2) -> void:
	_items.append({"text": text, "color": color, "pos": pos, "born": _clock()})


func clear() -> void:
	_items.clear()


func prune() -> void:
	var now_s := _clock()
	_items.assign(_items.filter(func(item: Dictionary) -> bool: return now_s - item.born < POPUP_S))


func draw(canvas: CanvasItem, font: Font, size: int = 34) -> void:
	var now_s := _clock()
	for item in _items:
		var age: float = now_s - item.born
		var color: Color = item.color
		color.a = 1.0 - age / POPUP_S
		var pos: Vector2 = item.pos
		Sketch.text(canvas, font, pos + Vector2(-350, -age * RISE_PX), item.text, size, color, HORIZONTAL_ALIGNMENT_CENTER, 700)


static func _clock() -> float:
	return Time.get_ticks_msec() / 1000.0
