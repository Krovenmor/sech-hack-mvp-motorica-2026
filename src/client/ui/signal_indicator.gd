class_name SignalIndicator
extends Control
## Индикатор качества сигнала (ГДД 3.5) по EmgInput.quality: у каждого канала иконка жеста
## и метка статуса. Смысл несёт форма, а не только цвет (ГДД 9.4): круг — хорошо,
## треугольник — внимание, квадрат — нет связи. При проблеме рядом совет.
## align_right — прижать к правому краю (совет тогда слева от значков).

const COLORS: Array[Color] = [Color("2a9d8f"), Color("e9a03b"), Color("d1495b")]
const CHANNEL_COLORS: Array[Color] = [Color("f28c28"), Color("3a8ee6")]
const TEXT := Color("1d1f24")
const ITEM_WIDTH := 92.0
const HEIGHT := 64.0
const FONT_SIZE := 22

@export var align_right := false

var _font: Font


func _ready() -> void:
	_font = ThemeDB.fallback_font
	custom_minimum_size = Vector2(760, HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	var quality := EmgInput.quality
	var advice := quality.advice()
	var badges := ITEM_WIDTH * Emg.CHANNEL_COUNT + 16.0
	var text_width := 0.0
	if advice != "" and _font != null:
		text_width = _font.get_string_size(advice, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x + 24.0
	var width := badges + text_width
	var left := size.x - width if align_right else 0.0
	Sketch.rounded_rect(self, Rect2(left, 0, width, HEIGHT), Color(1, 1, 1, 0.85), 18.0)
	var badge_left := left + (text_width if align_right else 0.0) + 8.0
	for ch in Emg.CHANNEL_COUNT:
		var x := badge_left + ch * ITEM_WIDTH
		Sketch.hand(self, Vector2(x + 30.0, HEIGHT / 2.0 + 6.0), 1.0 if ch == Emg.A else 0.0, 1.0 if ch == Emg.B else 0.0, CHANNEL_COLORS[ch], 0.22)
		_draw_mark(Vector2(x + 68.0, HEIGHT / 2.0), quality.status(ch))
	if advice != "":
		var text_x := left + 12.0 if align_right else badge_left + badges - 8.0
		Sketch.text(self, _font, Vector2(text_x, HEIGHT / 2.0 + 8.0), advice, FONT_SIZE, TEXT)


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
