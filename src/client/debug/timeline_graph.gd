class_name TimelineGraph
extends Control
## Таймлайн прохождения (TimelineTrace) под графиком сигнала, на той же оси времени.
## Окна: полоса — где принимается жест, тёмная часть — «Отлично», белая черта — доля ответа,
## рамка — итог (зелёная, жёлтая, красная), бледное продолжение — «поздно, но ещё Хорошо»
## до передержки. Сверху окна начала жеста и ловушки, снизу — окна отпускания.
## Ввод: ▲ — начало жеста, ▼ — конец, серые — мимо окна; подпись — смещение от доли.
## Звук: от момента, когда его слышно, до конца; белая черта — начало слога призыва.
## Тонкие вертикальные линии — доли (в Ритме).

const TRAP := Color("e63946")
const GRADE_COLORS: Array[Color] = [Color("52b788"), Color("e9c46a"), Color("e63946")]
const STRAY := Color(0.7, 0.7, 0.7)
const BUS_COLORS := {&"Voice": Color("b388eb"), &"Sfx": Color("90be6d")}
const LANES := ["окна", "ввод", "звук"]
const FONT_SIZE := 12
## Подпись смещения — к окну не дальше этого от доли.
const NEAR_S := 1.0

@export var window_s := 5.0

var _font: Font


func _ready() -> void:
	_font = ThemeDB.fallback_font


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))
	var now_s := TimelineTrace.now()
	var lane := size.y / LANES.size()
	_draw_beats(now_s)
	_draw_windows(now_s, 0.0, lane)
	_draw_inputs(now_s, lane, lane)
	_draw_sounds(now_s, 2.0 * lane, lane)
	for k in LANES.size():
		if k > 0:
			draw_line(Vector2(0, k * lane), Vector2(size.x, k * lane), Color(1, 1, 1, 0.15))
		draw_string(_font, Vector2(4, k * lane + FONT_SIZE + 1), LANES[k], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color(1, 1, 1, 0.5))


func _draw_beats(now_s: float) -> void:
	if is_nan(TimelineTrace.beat_zero) or TimelineTrace.beat_s <= 0.0:
		return
	var first := ceili((now_s - window_s - TimelineTrace.beat_zero) / TimelineTrace.beat_s)
	var last := floori((now_s - TimelineTrace.beat_zero) / TimelineTrace.beat_s)
	for beat in range(first, last + 1):
		var x := _x(TimelineTrace.beat_zero + beat * TimelineTrace.beat_s, now_s)
		draw_line(Vector2(x, 0), Vector2(x, size.y), Color(1, 1, 1, 0.18))


func _draw_windows(now_s: float, top: float, height: float) -> void:
	for window: Dictionary in TimelineTrace.windows:
		var to := minf(window.to, now_s)
		if to < now_s - window_s:
			continue
		var release: bool = window.kind == &"release"
		var y := top + (height * 0.5 if release else 0.0)
		var h := height * (1.0 if window.kind == &"trap" else 0.5) - 2.0
		var color := TRAP if window.kind == &"trap" else SignalGraph.COLORS[maxi(0, window.ch)]
		var band := _band(window.from, to, now_s, y + 1.0, h)
		draw_rect(band, Color(color, 0.3))
		if not is_nan(window.perfect_from):
			draw_rect(_band(window.perfect_from, minf(window.perfect_to, to), now_s, y + 1.0, h), Color(color, 0.6))
		if not is_nan(window.limit) and not is_inf(window.to) and window.to < now_s:
			# Отпустил позже окна — ещё «Хорошо» до передержки.
			draw_rect(_band(window.to, minf(window.limit, now_s), now_s, y + 1.0, h), Color(color, 0.12))
		var target_x := _x(window.target, now_s)
		draw_line(Vector2(target_x, y), Vector2(target_x, y + h + 2.0), Color.WHITE, 1.5)
		if window.grade >= 0:
			draw_rect(band, GRADE_COLORS[window.grade], false, 2.0)
		draw_string(_font, band.position + Vector2(2, FONT_SIZE), "#%d" % window.index, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE - 2)


func _draw_inputs(now_s: float, top: float, height: float) -> void:
	for input: Dictionary in TimelineTrace.inputs:
		var x := _x(input.t, now_s)
		if x < 0.0:
			continue
		var color: Color = STRAY if input.stray else SignalGraph.COLORS[input.ch]
		var mid := top + height * 0.5
		var tip := Vector2(x, mid - 10.0 if input.onset else mid + 10.0)
		var base_y := mid + 2.0 if input.onset else mid - 2.0
		draw_colored_polygon(PackedVector2Array([tip, Vector2(x - 6.0, base_y), Vector2(x + 6.0, base_y)]), color)
		var offset: float = input.offset if input.stray else _offset_from_window(input)
		if not is_nan(offset):
			var label := ("%+.2f" % offset).replace(".", ",")
			var label_y := top + FONT_SIZE + 2.0 if input.onset else top + height - 3.0
			draw_string(_font, Vector2(x + 4.0, label_y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)


func _draw_sounds(now_s: float, top: float, height: float) -> void:
	var row_h := height * 0.5
	for sound: Dictionary in TimelineTrace.sounds:
		var to := minf(sound.to, now_s)
		if to < now_s - window_s or sound.from > now_s:
			continue
		var color: Color = BUS_COLORS.get(sound.bus, Color.GRAY)
		var band := _band(sound.from, to, now_s, top + sound.row * row_h + 2.0, row_h - 4.0)
		draw_rect(band, Color(color, 0.55))
		draw_rect(band, color, false, 1.0)
		if not is_nan(sound.onset):
			var onset_x := _x(sound.onset, now_s)
			draw_line(Vector2(onset_x, band.position.y), Vector2(onset_x, band.end.y), Color.WHITE, 2.0)
		if band.size.x > 30.0:
			draw_string(_font, band.position + Vector2(3, FONT_SIZE), sound.name, HORIZONTAL_ALIGNMENT_LEFT, band.size.x - 4.0, FONT_SIZE - 1)


## Смещение жеста от доли ближайшего окна своего канала: начало — от окон начала, конец —
## от окон отпускания.
func _offset_from_window(input: Dictionary) -> float:
	var kind: StringName = &"press" if input.onset else &"release"
	var best := NAN
	for window: Dictionary in TimelineTrace.windows:
		if window.kind != kind or window.ch != input.ch:
			continue
		var offset: float = input.t - window.target
		if absf(offset) <= NEAR_S and (is_nan(best) or absf(offset) < absf(best)):
			best = offset
	return best


## Прямоугольник отрезка времени [from, to], обрезанный по краям графика.
func _band(from: float, to: float, now_s: float, y: float, h: float) -> Rect2:
	var left := clampf(_x(from, now_s), 0.0, size.x)
	var right := clampf(_x(to, now_s), 0.0, size.x)
	return Rect2(left, y, maxf(1.0, right - left), h)


func _x(t: float, now_s: float) -> float:
	return size.x * (1.0 - (now_s - t) / window_s)
