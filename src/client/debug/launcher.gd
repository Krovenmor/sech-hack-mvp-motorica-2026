extends Control
## Меню разработчика (с карты — F12): выбор мини-игры и режима, тестовая комната,
## стадия игрока, уровни навыков, сброс прогресса. Управляется жестами, клавиатурой и мышью.

const GREYBOX_SCENE := "res://minigames/greybox/greybox.tscn"
const BACKGROUND := Color("1d1f24")
const DIM := Color("8a8f98")

var _menu: GestureMenu
var _profile: Label
var _levels: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = BACKGROUND
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 80)
	add_child(margin)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 120)
	margin.add_child(columns)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(680, 0)
	left.add_theme_constant_override("separation", 16)
	columns.add_child(left)
	left.add_child(_label(64, Color.WHITE, "На все руки"))
	left.add_child(_label(24, DIM, "Меню разработчика"))
	_menu = GestureMenu.new()
	_menu.chosen.connect(_on_chosen)
	left.add_child(_menu)
	left.add_child(_label(20, DIM, "Разжать (J) — следующий пункт · Сжать (F) — выбрать"))
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 24)
	columns.add_child(right)
	_profile = _label(24, DIM)
	_levels = _label(26, Color.WHITE)
	right.add_child(_profile)
	right.add_child(_levels)
	# Методы, а не лямбды: App живёт дольше меню, и связи должны уйти вместе с ним.
	App.progress_changed.connect(_refresh)
	App.sync.flushed.connect(_on_flushed)
	_refresh()


func _on_flushed(_sent: int, _left: int) -> void:
	_refresh_info()


func _refresh(focus: StringName = &"") -> void:
	_menu.set_items(_items())
	_refresh_info()
	_menu.activate(maxi(0, _menu.index_of(focus)))


func _refresh_info() -> void:
	_profile.text = "Игрок: %s\nID: %s\nНеотправленных сессий: %d" % [App.profile.nickname, App.profile.id, App.sync.size()]
	var lines := PackedStringArray(["Разряд: %s" % MasterRanks.progress_text(App.progress.xp), "", "Навыки"])
	for skill: String in Skills.LABELS:
		var entry: Dictionary = App.progress.skills.get(skill, {})
		if not entry.is_empty():
			lines.append("%s — уровень %d (прохождений: %d)" % [Skills.label(skill), int(entry.level), int(entry.runs)])
	if lines.size() == 3:
		lines.append("Пока ни одного прохождения")
	_levels.text = "\n".join(lines)


func _items() -> Array:
	var items := [[&"street", "← На карту"]]
	for entry in App.catalog.entries:
		items.append([StringName(entry.id), entry.title])
	items.append([&"greybox", "Тестовая комната"])
	items.append([&"mode", "Режим: %s" % Tempo.mode_name(App.preferred_mode)])
	items.append([&"stage", "Стадия: %s" % PlayerProfile.STAGES[App.profile.stage]])
	items.append([&"reset", "Сбросить прогресс"])
	return items


func _on_chosen(id: StringName) -> void:
	match id:
		&"street":
			get_tree().change_scene_to_file(App.HUB_SCENE)
		&"greybox":
			get_tree().change_scene_to_file(GREYBOX_SCENE)
		&"mode":
			App.preferred_mode = Tempo.other(App.preferred_mode)
			_refresh(&"mode")
		&"stage":
			# По кругу; опытного с готовой калибровкой следующий запуск сразу ведёт на карту.
			var stages := PlayerProfile.STAGES.keys()
			App.set_stage(stages[(stages.find(App.profile.stage) + 1) % stages.size()])
			_refresh(&"stage")
		&"reset":
			App.reset_progress()
		_:
			App.launch(str(id), App.preferred_mode)


func _label(font_size: int, color: Color, text: String = "") -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
