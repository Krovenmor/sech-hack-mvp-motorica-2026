extends Node2D
## Бюро «На все руки» (ГДД 10.1 «офис Бюро») — значок справа внизу карты. Арт комнаты —
## в ui/bureau/bureau.tscn (без ассетов — просто фон), здесь логика: меню справа —
## мастерская Варежки (проверка сигнала и калибровка, оттуда — обратно сюда), карточка мастера
## (ГДД 4.6: разряд, опыт, навыки, игры) и «На карту».
## Разжать — следующий пункт, Сжать — выбрать (ГДД 9.2); стрелки, Enter, Esc, мышь тоже работают.

## Переход на другую сцену: калибровка или карта.
signal scene_requested(path: String)

const ROOM_SCENE := "res://ui/bureau/bureau.tscn"
const VIEW := Vector2(1920, 1080)
const BACKGROUND := Color("fdf0d5")
const TEXT := Color("1d1f24")
const DIM := Color("5c6370")
const FOCUS := Color("f2c94c")
const BAR_BACK := Color("ece6da")

## Сцена сама переходит на калибровку и карту; прогон сцен выключает и слушает scene_requested.
@export var launches := true

var _has_room := false
var _title: Label
var _subtitle: Label
## Содержимое панели: меню Бюро или карточка мастера.
var _about: Label
var _card: VBoxContainer
var _menu: GestureMenu
var _hint: Label


func _ready() -> void:
	_has_room = Assets.exists_visual("bureau") and ResourceLoader.exists(ROOM_SCENE)
	if _has_room:
		add_child((load(ROOM_SCENE) as PackedScene).instantiate())
	_build_ui()
	show_menu()


func _draw() -> void:
	if not _has_room:
		draw_rect(Rect2(Vector2.ZERO, VIEW), BACKGROUND)


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE:
		if _card.visible:
			show_menu(&"card")
		else:
			_go(App.HUB_SCENE)


func show_menu(focus: StringName = &"workshop") -> void:
	_title.text = "Бюро «На все руки»"
	_subtitle.text = "Мастер: %s · %s" % [App.profile.nickname, MasterRanks.progress_text(App.progress.xp)]
	_about.show()
	_card.hide()
	_menu.set_items([
		[&"workshop", "Мастерская Варежки"],
		[&"card", "Карточка мастера"],
		[&"map", "На карту"],
	])
	_menu.activate(_menu.index_of(focus))
	_hint.text = "Разжать (J) — следующий пункт · Сжать (F) — выбрать · Esc — на карту"


## Карточка мастера (ГДД 4.6), пока упрощённая: разряд и опыт, уровни навыков, игры.
func show_card() -> void:
	var xp := App.progress.xp
	_title.text = "Карточка мастера"
	_subtitle.text = "Мастер: %s" % App.profile.nickname
	for child in _card.get_children():
		child.queue_free()
	_card.add_child(_label(32, TEXT, MasterRanks.progress_text(xp)))
	_card.add_child(_xp_bar(MasterRanks.rank_share(xp)))
	_card.add_child(_label(28, TEXT, "Навыки"))
	var trained := false
	for skill: String in Skills.LABELS:
		var entry: Dictionary = App.progress.skills.get(skill, {})
		if not entry.is_empty():
			_card.add_child(_label(24, DIM, "%s — уровень %d" % [Skills.label(skill), int(entry.level)]))
			trained = true
	if not trained:
		_card.add_child(_label(24, DIM, "Пока ни одного прохождения — начни с игры на карте"))
	_card.add_child(_label(28, TEXT, "Игры"))
	for entry in App.catalog.entries:
		var runs := App.progress.runs_of(entry.id)
		var best := float(App.progress.minigames.get(entry.id, {}).get("best_score", 0.0))
		var text := "ещё не играли" if runs == 0 else "прохождений %d · лучший счёт %d%%" % [runs, roundi(best * 100.0)]
		_card.add_child(_label(24, DIM, "%s — %s" % [entry.title, text]))
	_about.hide()
	_card.show()
	_menu.set_items([[&"back", "Назад"]])
	_menu.activate()
	_hint.text = "Сжать (F) — назад · Esc — назад"


func _on_chosen(id: StringName) -> void:
	match id:
		&"workshop":
			Log.info("app", "Бюро → мастерская Варежки")
			if launches:
				App.calibration_back = App.BUREAU_SCENE
			_go(App.CALIBRATION_SCENE)
		&"card":
			show_card()
		&"back":
			show_menu(&"card")
		&"map":
			_go(App.HUB_SCENE)


func _go(path: String) -> void:
	scene_requested.emit(path)
	if launches:
		get_tree().change_scene_to_file(path)


# --- Интерфейс: панель справа, как меню у здания на карте, и подсказка внизу ---

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.anchor_left = 0.55
	panel.anchor_right = 0.96
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var style := StyleBoxFlat.new()
	style.bg_color = Color.WHITE
	style.set_corner_radius_all(28)
	style.set_content_margin_all(40)
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	_title = _label(52, TEXT)
	_subtitle = _label(26, DIM)
	_about = _label(28, TEXT, "Мастерская — проверить сигнал датчиков и откалибровать их заново. Карточка мастера — разряд, опыт и навыки.")
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card = VBoxContainer.new()
	_card.add_theme_constant_override("separation", 8)
	_menu = GestureMenu.new()
	_menu.chosen.connect(_on_chosen)
	for node: Control in [_title, _subtitle, _about, _card, _menu]:
		box.add_child(node)
	var plate := PanelContainer.new()
	var plate_style := StyleBoxFlat.new()
	plate_style.bg_color = Color(1, 1, 1, 0.88)
	plate_style.set_corner_radius_all(20)
	plate_style.set_content_margin_all(16)
	plate.add_theme_stylebox_override("panel", plate_style)
	plate.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	plate.grow_horizontal = Control.GROW_DIRECTION_BOTH
	plate.grow_vertical = Control.GROW_DIRECTION_BEGIN
	plate.offset_bottom = -24.0
	_hint = _label(24, TEXT)
	plate.add_child(_hint)
	layer.add_child(plate)


## Полоска опыта до следующего разряда.
func _xp_bar(share: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 18)
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.value = share
	var back := StyleBoxFlat.new()
	back.bg_color = BAR_BACK
	back.set_corner_radius_all(9)
	var fill := StyleBoxFlat.new()
	fill.bg_color = FOCUS
	fill.set_corner_radius_all(9)
	bar.add_theme_stylebox_override("background", back)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


func _label(font_size: int, color: Color, text: String = "") -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
