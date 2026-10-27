class_name ResultsScreen
extends CanvasLayer
## Итоги прохождения (ГДД 5.4): оценка, отзыв клиента, метрики простыми словами, что стало
## лучше с прошлого раза, изменение навыков, опыт и разряд мастера (ГДД 8). Если пора —
## предложение следующего режима: «Сменить режим» становится «Попробуем под музыку!» (ГДД 4.2).
## Пункты выбираются жестами (ГДД 9.2), клавиатурой или мышью.

signal action(id: StringName)

const ACTIONS := [[&"retry", "Ещё раз"], [&"switch_mode", "Сменить режим"], [&"menu", "В меню"]]
const OFFER_ACTIONS := [[&"retry", "Ещё раз"], [&"switch_mode", "Попробуем под музыку!"], [&"menu", "В меню"]]
const DIM := Color("8a8f98")
const GOOD := Color("7fd8a4")
const GOLD := Color("f4c95d")

var _title: Label
var _rating: Label
var _review: Label
var _metrics: Label
var _compare: Label
var _changes: Label
var _award: Label
var _offer: Label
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
	panel.custom_minimum_size = Vector2(1400, 0)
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
	_compare = _label(26, GOOD)
	_changes = _label(26)
	_award = _label(26, GOLD)
	_offer = _label(28)
	_offer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for label in [_title, _rating, _review]:
		box.add_child(label)
	# Две колонки, чтобы панель помещалась на экран: слева — как прошло, справа — что выросло.
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 48)
	box.add_child(columns)
	for column_labels: Array in [[_metrics], [_compare, _changes, _award]]:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 14)
		columns.add_child(column)
		for label: Label in column_labels:
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			column.add_child(label)
	box.add_child(_offer)
	_menu = GestureMenu.new()
	_menu.set_items(ACTIONS)
	_menu.chosen.connect(func(id: StringName) -> void: action.emit(id))
	box.add_child(_menu)
	box.add_child(_label(20, DIM, "Разжать — следующий пункт · Сжать — выбрать"))


## compare — строки «с прошлого раза» (RunSummary.compare_lines), award — опыт и разряд
## (MasterRanks.award_lines), offer — предложить следующий режим.
func show_outcome(title: String, run: RunResult, changes: Array, review: String, compare: PackedStringArray = [], award: PackedStringArray = [], offer: bool = false) -> void:
	_title.text = "%s · %s" % [title, Tempo.mode_name(run.mode)]
	_rating.text = RunResult.rating_label(run.rating())
	_review.text = "«%s»" % review if review != "" else ""
	_review.visible = review != ""
	_metrics.text = "\n".join(RunSummary.metric_lines(run))
	_compare.text = "С прошлого раза:\n" + "\n".join(compare)
	_compare.visible = not compare.is_empty()
	_changes.text = "\n".join(RunSummary.change_lines(changes))
	_changes.visible = not changes.is_empty()
	_award.text = "\n".join(award)
	_award.visible = not award.is_empty()
	_offer.text = "Ты уверенно проходишь в Ожидании. Попробуем под музыку? Можно и остаться — выбери «Ещё раз»."
	_offer.visible = offer
	_menu.set_items(OFFER_ACTIONS if offer else ACTIONS)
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
