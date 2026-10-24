class_name ResultsScreen
extends CanvasLayer
## Итоги прохождения (ГДД 5.4): оценка, отзыв клиента, метрики простыми словами,
## изменение навыков. Пункты выбираются жестами (ГДД 9.2), клавиатурой или мышью.

signal action(id: StringName)

const ACTIONS := [[&"retry", "Ещё раз"], [&"switch_mode", "Сменить режим"], [&"menu", "В меню"]]
const DIM := Color("8a8f98")

var _title: Label
var _rating: Label
var _review: Label
var _metrics: Label
var _changes: Label
var _menu: GestureMenu


func _ready() -> void:
	layer = 50
	visible = false
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(980, 0)
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 44)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	margin.add_child(box)
	_title = _label(26, DIM)
	_rating = _label(72)
	_review = _label(28)
	_review.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_metrics = _label(26)
	_changes = _label(26)
	for label in [_title, _rating, _review, _metrics, _changes]:
		box.add_child(label)
	_menu = GestureMenu.new()
	_menu.set_items(ACTIONS)
	_menu.chosen.connect(func(id: StringName) -> void: action.emit(id))
	box.add_child(_menu)
	box.add_child(_label(20, DIM, "Разжать — следующий пункт · Сжать — выбрать"))


func show_outcome(title: String, run: RunResult, changes: Array, review: String) -> void:
	_title.text = "%s · %s" % [title, Tempo.mode_name(run.mode)]
	_rating.text = RunResult.rating_label(run.rating())
	_review.text = "«%s»" % review if review != "" else ""
	_review.visible = review != ""
	_metrics.text = "\n".join(RunSummary.metric_lines(run))
	_changes.text = "\n".join(RunSummary.change_lines(changes))
	_changes.visible = not changes.is_empty()
	visible = true
	_menu.activate()


func hide_screen() -> void:
	visible = false


func _label(font_size: int, color: Color = Color.WHITE, text: String = "") -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
