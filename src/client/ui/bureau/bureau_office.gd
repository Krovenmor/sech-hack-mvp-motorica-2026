extends Node2D
## Бюро «На все руки» (ГДД 10.1 «офис Бюро») — значок справа внизу карты. Арт комнаты —
## в ui/bureau/bureau.tscn (без ассетов — просто фон), интерфейс — в ui/bureau/bureau_ui.tscn:
## раскладку и вид правит художник, код находит узлы по уникальным именам и подставляет тексты.
## Здесь логика: меню — мастерская Варежки (проверка сигнала и калибровка, оттуда — обратно
## сюда), карточка мастера (ГДД 4.6: разряд, опыт, навыки, игры) и «На карту».
## Разжать — следующий пункт, Сжать — выбрать (ГДД 9.2); стрелки, Enter, Esc, мышь тоже работают.

## Переход на другую сцену: калибровка или карта.
signal scene_requested(path: String)

const ROOM_SCENE := "res://ui/bureau/bureau.tscn"
const UI_SCENE := "res://ui/bureau/bureau_ui.tscn"
const VIEW := Vector2(1920, 1080)
const BACKGROUND := Color("fdf0d5")

## Сцена сама переходит на калибровку и карту; прогон сцен выключает и слушает scene_requested.
@export var launches := true

var _has_room := false
## Содержимое панели: меню Бюро или карточка мастера.
var _menu_view: Control
var _card_view: Control
var _master: Label
var _card_master: Label
var _rank: Label
var _xp_bar: Range
var _skills: Label
var _games: Label
var _menu: GestureMenu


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
		if _card_view.visible:
			show_menu(&"card")
		else:
			_go(App.HUB_SCENE)


func show_menu(focus: StringName = &"workshop") -> void:
	_master.text = "Мастер: %s · %s" % [App.profile.nickname, MasterRanks.progress_text(App.progress.xp)]
	_menu_view.show()
	_card_view.hide()
	_menu.set_items([
		[&"workshop", "Мастерская Варежки"],
		[&"card", "Карточка мастера"],
		[&"map", "На карту"],
	])
	_menu.activate(_menu.index_of(focus))


## Карточка мастера (ГДД 4.6), пока упрощённая: разряд и опыт, уровни навыков, игры.
func show_card() -> void:
	var xp := App.progress.xp
	_card_master.text = "Мастер: %s" % App.profile.nickname
	_rank.text = MasterRanks.progress_text(xp)
	_xp_bar.value = lerpf(_xp_bar.min_value, _xp_bar.max_value, MasterRanks.rank_share(xp))
	var skills := PackedStringArray()
	for skill: String in Skills.LABELS:
		var entry: Dictionary = App.progress.skills.get(skill, {})
		if not entry.is_empty():
			skills.append("%s — уровень %d" % [Skills.label(skill), int(entry.level)])
	if skills.is_empty():
		skills.append("Пока ни одного прохождения — начни с игры на карте")
	_skills.text = "\n".join(skills)
	var games := PackedStringArray()
	for entry in App.catalog.entries:
		var runs := App.progress.runs_of(entry.id)
		var best := float(App.progress.minigames.get(entry.id, {}).get("best_score", 0.0))
		var text := "ещё не играли" if runs == 0 else "прохождений %d · лучший счёт %d%%" % [runs, roundi(best * 100.0)]
		games.append("%s — %s" % [entry.title, text])
	_games.text = "\n".join(games)
	_menu_view.hide()
	_card_view.show()
	_menu.set_items([[&"back", "Назад"]])
	_menu.activate()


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


# --- Интерфейс: сцена ui/bureau/bureau_ui.tscn ---

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var ui: Control = (load(UI_SCENE) as PackedScene).instantiate()
	layer.add_child(ui)
	_menu_view = ui.get_node("%MenuView")
	_card_view = ui.get_node("%CardView")
	_master = ui.get_node("%Master")
	_card_master = ui.get_node("%CardMaster")
	_rank = ui.get_node("%Rank")
	_xp_bar = ui.get_node("%XpBar")
	_skills = ui.get_node("%Skills")
	_games = ui.get_node("%Games")
	_menu = ui.get_node("%Menu")
	_menu.chosen.connect(_on_chosen)
