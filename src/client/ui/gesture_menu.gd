class_name GestureMenu
extends VBoxContainer
## Меню, которым можно управлять жестами (ГДД 9.2): «Разжать» — следующий пункт,
## «Сжать» — выбрать. Клавиатура (стрелки, Enter) и мышь работают как обычно.
## В сцене вид кнопок задаёт образец — первая кнопка-ребёнок меню (их правит художник); кнопки
## в сцене только для вида и в игре убираются. Без образца — кнопки по умолчанию.

signal chosen(id: StringName)

const FOCUS_COLOR := Color("f2c94c")

var _buttons: Array[Button] = []
var _ids: Array[StringName] = []
## Когда меню стало активным. Жест засчитывается, только если начался позже:
## так жест, начатый ещё в игре, не нажмёт кнопку, а новый сработает сразу.
var _active_since_usec := 0
var _template: Button
var _template_taken := false


func _ready() -> void:
	if not has_theme_constant_override("separation"):
		add_theme_constant_override("separation", 10)
	_take_template()
	EmgInput.onset.connect(_on_onset)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _template != null:
		_template.free()


## items: [[id, подпись], …]
func set_items(items: Array) -> void:
	for button in _buttons:
		button.queue_free()
	_buttons.clear()
	_ids.clear()
	_take_template()
	for item: Array in items:
		var button: Button = _template.duplicate() if _template != null else _default_button()
		button.text = item[1]
		button.pressed.connect(_choose.bind(StringName(item[0])))
		add_child(button)
		_buttons.append(button)
		_ids.append(StringName(item[0]))


func _default_button() -> Button:
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.set_border_width_all(6)
	focus.border_color = FOCUS_COLOR
	focus.set_corner_radius_all(8)
	focus.set_expand_margin_all(4)
	var button := Button.new()
	button.custom_minimum_size = Vector2(0, 64)
	button.add_theme_font_size_override("font_size", 30)
	button.add_theme_stylebox_override("focus", focus)
	button.add_theme_color_override("font_focus_color", FOCUS_COLOR)
	return button


## Кнопки из сцены: первая — образец, остальные убираем.
func _take_template() -> void:
	if _template_taken:
		return
	_template_taken = true
	for child in get_children():
		if child is Button:
			remove_child(child)
			if _template == null:
				_template = child
			else:
				child.free()


func activate(focus_index: int = 0) -> void:
	_active_since_usec = Time.get_ticks_usec()
	if not _buttons.is_empty():
		_buttons[clampi(focus_index, 0, _buttons.size() - 1)].grab_focus()


func index_of(id: StringName) -> int:
	return _ids.find(id)


func _on_onset(ch: int, t_usec: int, clean: bool, _selectivity: float) -> void:
	if not clean or not is_visible_in_tree() or _buttons.is_empty() or t_usec < _active_since_usec:
		return
	var focused := _buttons.find(get_viewport().gui_get_focus_owner())
	if ch == Emg.B:
		_buttons[(focused + 1) % _buttons.size()].grab_focus()
	elif focused >= 0:
		_choose(_ids[focused])
	else:
		_buttons[0].grab_focus()


func _choose(id: StringName) -> void:
	chosen.emit(id)
