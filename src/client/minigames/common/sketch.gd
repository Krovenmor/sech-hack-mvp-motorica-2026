class_name Sketch
extends RefCounted
## Рисование заглушек вместо арта: текст, облачко реплики, кисть, лицо, сердечко.
## Текст переживает отсутствие шрифта (headless-прогон).

const INK := Color("2b2d42")
const SKIN := Color("f1c27d")
## Цвета оценок: Отлично, Хорошо, Мимо.
const GRADE_COLORS: Array[Color] = [Color("2a9d8f"), Color("e9a03b"), Color("d1495b")]


static func text(canvas: CanvasItem, font: Font, pos: Vector2, value: String, size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	if font != null:
		canvas.draw_string(font, pos, value, align, width, size, color)


static func rounded_rect(canvas: CanvasItem, rect: Rect2, color: Color, radius: float) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(int(radius))
	canvas.draw_style_box(box, rect)


## Облачко реплики; anchor — кончик хвостика.
static func bubble(canvas: CanvasItem, font: Font, anchor: Vector2, value: String, size: int = 34) -> void:
	var width := maxf(200.0, value.length() * size * 0.6 + 60.0)
	var rect := Rect2(anchor + Vector2(-width / 2.0, -122.0), Vector2(width, 88.0))
	rounded_rect(canvas, rect, Color.WHITE, 30.0)
	canvas.draw_colored_polygon(PackedVector2Array([anchor + Vector2(-18, -36), anchor + Vector2(18, -36), anchor]), Color.WHITE)
	text(canvas, font, rect.position + Vector2(0, 58), value, size, INK, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x)


## Кисть по уровням каналов: close сжимает в кулак, open растопыривает пальцы веером.
static func hand(canvas: CanvasItem, center: Vector2, close: float, open: float, color: Color, scale: float = 1.0) -> void:
	var curl := clampf(close, 0.0, 1.0)
	var spread := clampf(open, 0.0, 1.0) * (1.0 - curl)
	var palm := Vector2(120.0, 130.0) * scale
	rounded_rect(canvas, Rect2(center - palm / 2.0, palm), color, 34.0 * scale)
	var finger_width := 24.0 * scale
	for i in 4:
		var base := Vector2(center.x - palm.x / 2.0 + palm.x * (i + 0.5) / 4.0, center.y - palm.y / 2.0 + 8.0 * scale)
		var angle := deg_to_rad((i - 1.5) * 12.0 * spread)
		var tip := base + Vector2(sin(angle), -cos(angle)) * lerpf(100.0, 18.0, curl) * scale
		canvas.draw_line(base, tip, color, finger_width)
		canvas.draw_circle(tip, finger_width / 2.0, color)
	var thumb_base := center + Vector2(-palm.x / 2.0 + 10.0 * scale, 10.0 * scale)
	var direction := Vector2(-1.0, -0.4 - 0.4 * spread).lerp(Vector2(1.0, -0.3), curl).normalized()
	var thumb_tip := thumb_base + direction * lerpf(70.0, 50.0, curl) * scale
	canvas.draw_line(thumb_base, thumb_tip, color, finger_width)
	canvas.draw_circle(thumb_tip, finger_width / 2.0, color)


## Лицо: happy, sad, shock, angry, squint, yawn, иначе — спокойное.
static func face(canvas: CanvasItem, center: Vector2, radius: float, mood: StringName) -> void:
	var eye_y := center.y - radius * 0.15
	var eyes := [Vector2(center.x - radius * 0.38, eye_y), Vector2(center.x + radius * 0.38, eye_y)]
	var mouth := center + Vector2(0, radius * 0.38)
	var r := radius * 0.09
	var width := maxf(3.0, radius * 0.05)
	match mood:
		&"happy":
			for eye: Vector2 in eyes:
				canvas.draw_arc(eye + Vector2(0, r), r * 1.6, PI, TAU, 12, INK, width)
			canvas.draw_arc(mouth - Vector2(0, radius * 0.12), radius * 0.3, 0.15 * PI, 0.85 * PI, 16, INK, width)
		&"sad":
			for eye: Vector2 in eyes:
				canvas.draw_circle(eye, r, INK)
			canvas.draw_arc(mouth + Vector2(0, radius * 0.2), radius * 0.25, 1.2 * PI, 1.8 * PI, 16, INK, width)
		&"shock", &"yawn":
			for eye: Vector2 in eyes:
				canvas.draw_circle(eye, r * (1.0 if mood == &"yawn" else 1.6), INK)
			canvas.draw_circle(mouth, radius * (0.22 if mood == &"yawn" else 0.14), INK)
		&"angry":
			for i in eyes.size():
				var eye: Vector2 = eyes[i]
				var tilt := 1.0 if i == 0 else -1.0
				canvas.draw_circle(eye, r, INK)
				canvas.draw_line(eye + Vector2(-r * 2.0, -r * 2.0 - tilt * r), eye + Vector2(r * 2.0, -r * 2.0 + tilt * r), INK, width)
			canvas.draw_line(mouth + Vector2(-radius * 0.2, 0), mouth + Vector2(radius * 0.2, 0), INK, width)
		&"squint":
			for eye: Vector2 in eyes:
				canvas.draw_line(eye + Vector2(-r * 1.8, 0), eye + Vector2(r * 1.8, 0), INK, width)
			canvas.draw_line(mouth + Vector2(-radius * 0.12, 0), mouth + Vector2(radius * 0.12, 0), INK, width)
		_:
			for eye: Vector2 in eyes:
				canvas.draw_circle(eye, r, INK)
			canvas.draw_arc(mouth - Vector2(0, radius * 0.1), radius * 0.2, 0.2 * PI, 0.8 * PI, 12, INK, width)


static func heart(canvas: CanvasItem, center: Vector2, size: float, color: Color) -> void:
	var r := size * 0.28
	canvas.draw_circle(center + Vector2(-r, -r * 0.4), r, color)
	canvas.draw_circle(center + Vector2(r, -r * 0.4), r, color)
	canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(-r * 1.95, 0), center + Vector2(r * 1.95, 0), center + Vector2(0, r * 2.1)]), color)


## Всплывающая надпись итога над точкой: «Отлично», «Мимо · не тот жест» и т. п.
static func result_text(result: CueResult) -> String:
	var value := CueResult.grade_label(result.grade)
	if result.error != &"":
		value += " · " + CueResult.error_label(result.error)
	return value

