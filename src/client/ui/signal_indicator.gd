@tool
class_name SignalIndicator
extends Control
## Панель качества сигнала. align_right прижимает её к правому краю,
## совет размещается со стороны центра экрана.

const PANEL_SCENE := "res://ui/signal_indicator.tscn"
const DEFAULT_SIZE := Vector2(760, 64)

@export var align_right := false

var _advice: Label


func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = DEFAULT_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Без owner: в редакторе видна, в сцену экрана не сохраняется.
	var panel: Control = (load(PANEL_SCENE) as PackedScene).instantiate()
	add_child(panel)
	# Прямоугольник нулевой ширины в углу: панель всегда по своему минимальному размеру и растёт
	# от угла, когда появляется совет, и сжимается обратно.
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT if align_right else Control.PRESET_TOP_LEFT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN if align_right else Control.GROW_DIRECTION_END
	panel.offset_left = 0.0
	panel.offset_top = 0.0
	panel.offset_right = 0.0
	panel.offset_bottom = 0.0
	_advice = panel.get_node("%Advice")
	if not align_right:
		_advice.get_parent().move_child(_advice, -1)
	if not Engine.is_editor_hint():
		_advice.hide()


func _process(_delta: float) -> void:
	if Engine.is_editor_hint() or not is_visible_in_tree():
		return
	var advice := EmgInput.quality.advice()
	_advice.text = advice
	_advice.visible = advice != ""
