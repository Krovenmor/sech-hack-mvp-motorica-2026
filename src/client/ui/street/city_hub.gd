extends Node2D
## Карта города — главный экран (ГДД 10.1). Арт и расстановка зданий — в ui/street/city_map.tscn,
## здесь логика. Здания мест (StreetMap, data/street.json) при открытии скрыты; выбранное
## проявляется и пульсирует яркостью. «Сжать» — камера подлетает к зданию, рядом меню с описанием
## задания, прогрессом и выбором режима; «Назад» — камера отлетает обратно.
## Разжать — следующее место, Сжать — выбрать (ГДД 9.2); стрелки, Enter, Esc, мышь тоже работают.
## Место без здания на карте (Бюро) — значок в углу, в том же круге выбора.
## Жизнь на карте: Варежка прыгает к выбранному месту и повторяет сигнал (MittenGuide), по карте
## ползут тени облаков, пролетают птицы, звучат фон и отклики (assets/audio/city_map/…, пока
## файлов нет — тишина фона и синтезированные отклики). Голуби, листья, блики и ходоки по
## дорогам — узлы из ui/street/ambient/, их художник ставит прямо в сцену карты.
## F12 — меню разработчика.

signal play_requested(minigame_id: String, mode: Tempo.Mode)
## Место-экран без мини-игры (Бюро).
signal scene_requested(path: String)

const MAP_SCENE := "res://ui/street/city_map.tscn"
const VIEW := Vector2(1920, 1080)
const TEXT := Color("1d1f24")
const DIM := Color("5c6370")
const FOCUS := Color("f2c94c")
const MITTEN := Color("e76f51")
const FADE_S := 0.25
## Пульс выбранного здания: яркость от 1 до 1 + PULSE с периодом PULSE_PERIOD_S.
const PULSE := 0.35
const PULSE_PERIOD_S := 1.2
## Подлёт камеры: во сколько раз ближе и за сколько секунд.
const ZOOM := 1.8
const FLY_S := 0.6
## Где на экране здание, пока открыто меню, — доля ширины от его края; меню — с другой стороны.
const BUILDING_SCREEN_X := 0.27
## Где ждёт Варежка: пока ничего не выбрано и на значке Бюро (он справа внизу: слева — метро).
const MITTEN_HOME := Vector2(760, 900)
const MITTEN_BADGE := Vector2(VIEW.x - 220, 860)
const SOUND_GAME := "city_map"
## Громкость звуков карты, дБ (0 — как в файле, −6 — вдвое тише): фон, выбор места, подлёт камеры
## к зданию по «Сжать». Касается и записанных файлов, и синтезированных заглушек.
const AMBIENCE_DB := -14.0
const FOCUS_DB := -10.0
const FLY_DB := -18.0
## Табличка над выбранным зданием; выше PLATE_MIN_Y — заголовок экрана.
const PLATE_SIZE := Vector2(520, 100)
const PLATE_MIN_Y := 160.0

## Сцена сама запускает игру через App.launch; прогон сцен выключает и слушает play_requested.
@export var launches := true

var street: StreetMap
## Индекс выбранного места в street.places; -1 — ничего не выбрано (так при открытии).
var focus := -1
var _map: Node
## Индекс места → здание на карте (Sprite2D / CanvasItem).
var _buildings := {}
var _fades := {}
var _camera: Camera2D
var _camera_tween: Tween
var _overlay: Node2D
var _font: Font
## Жест засчитывается, только если начался позже (как в GestureMenu): жест, начатый ещё в игре
## или в меню, на карте не сработает.
var _active_since_usec := 0
var _card: Control
var _card_panel: PanelContainer
var _card_title: Label
var _card_place: Label
var _card_text: Label
var _card_info: Label
var _menu: GestureMenu
var _badge: PanelContainer
var _badge_style: StyleBoxFlat
var _mitten: MittenGuide
var _sounds := SoundBank.new()


func _ready() -> void:
	_font = ThemeDB.fallback_font
	street = StreetMap.load_file(StreetMap.PATH, App.catalog)
	if not street.is_valid():
		Log.error("app", "карта: %s" % "; ".join(PackedStringArray(street.errors)))
	var packed: PackedScene = load(MAP_SCENE) if ResourceLoader.exists(MAP_SCENE) else null
	_map = packed.instantiate() if packed != null else null
	if _map != null:
		add_child(_map)
	else:
		Log.error("app", "карта: не загрузилась сцена %s" % MAP_SCENE)
	for i in street.places.size():
		var node_name: String = street.places[i].node
		var building: CanvasItem = _map.get_node_or_null(node_name) if _map != null and node_name != "" else null
		if building == null:
			continue
		building.visible = false
		building.modulate.a = 0.0
		_buildings[i] = building
	add_child(CloudShadows.new())
	_mitten = MittenGuide.new()
	add_child(_mitten)
	_mitten.go_to(MITTEN_HOME, true)
	add_child(BirdFlock.new())
	_overlay = Node2D.new()
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	_camera = Camera2D.new()
	_camera.position = VIEW / 2.0
	add_child(_camera)
	_camera.make_current()
	_build_ui()
	_setup_sound()
	EmgInput.onset.connect(_on_onset)
	var remembered := street.index_of(App.hub_place)
	if remembered >= 0:
		_set_focus(remembered, true)
	_active_since_usec = Time.get_ticks_usec()


func _process(_delta: float) -> void:
	var pulse := 1.0 + PULSE * (0.5 - 0.5 * cos(TAU * Time.get_ticks_msec() / 1000.0 / PULSE_PERIOD_S))
	var building: CanvasItem = _buildings.get(focus)
	if building != null:
		building.modulate = Color(pulse, pulse, pulse, building.modulate.a)
	if _badge != null:
		var on_badge: bool = focus >= 0 and not _buildings.has(focus) and street.places[focus].scene != ""
		_badge_style.border_color = FOCUS if on_badge else Color(1, 1, 1, 0)
		_badge.modulate = Color(pulse, pulse, pulse) if on_badge else Color.WHITE
	_overlay.queue_redraw()


# --- Выбор ---

func _on_onset(ch: int, t_usec: int, clean: bool, _selectivity: float) -> void:
	if not clean or t_usec < _active_since_usec or _card.visible:
		return
	if ch == Emg.B or focus < 0:
		move(1)
	else:
		open_card()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		match key.physical_keycode:
			KEY_F12:
				get_tree().change_scene_to_file(App.LAUNCHER_SCENE)
			KEY_ESCAPE:
				if _card.visible:
					close_card()
			KEY_RIGHT, KEY_DOWN when not _card.visible:
				move(1)
			KEY_LEFT, KEY_UP when not _card.visible:
				move(-1)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE when not _card.visible:
				if focus < 0:
					move(1)
				else:
					open_card()
		return
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and not _card.visible:
		var index := _building_at(get_global_mouse_position())
		if index >= 0:
			_set_focus(index)
			open_card()


## К соседнему месту по кругу: step = 1 — следующее, -1 — предыдущее.
func move(step: int) -> void:
	var count := street.places.size()
	if count == 0:
		return
	if focus < 0:
		_set_focus(0 if step > 0 else count - 1)
	else:
		_set_focus(posmod(focus + step, count))


## quiet — без отклика и прыжка Варежки (возврат на карту после игры).
func _set_focus(index: int, quiet: bool = false) -> void:
	if index == focus:
		return
	if _buildings.has(focus):
		var previous: CanvasItem = _buildings[focus]
		previous.modulate = Color(1, 1, 1, previous.modulate.a)
		_fade(focus, false)
	focus = index
	if _buildings.has(focus):
		_fade(focus, true)
	_mitten.go_to(_mitten_spot(focus), quiet)
	if not quiet:
		_play(&"focus")
	Log.debug("app", "карта: выбрано «%s»" % street.places[focus].title)


## Здание проявляется (shown) или гаснет и прячется.
func _fade(index: int, shown: bool) -> void:
	var building: CanvasItem = _buildings[index]
	var running: Tween = _fades.get(index)
	if running != null:
		running.kill()
	if shown:
		building.visible = true
	var tween := create_tween()
	tween.tween_property(building, "modulate:a", 1.0 if shown else 0.0, FADE_S)
	if not shown:
		tween.tween_callback(building.hide)
	_fades[index] = tween


## Куда встаёт Варежка: у выбранного здания — справа у его подножия.
func _mitten_spot(index: int) -> Vector2:
	if index < 0:
		return MITTEN_HOME
	var sprite := _buildings.get(index) as Sprite2D
	if sprite == null or sprite.texture == null:
		return MITTEN_BADGE if street.places[index].scene != "" else MITTEN_HOME
	var half := sprite.texture.get_size() * sprite.global_scale.abs() / 2.0
	return sprite.global_position + Vector2(half.x * 0.45, half.y * 0.75)


func _setup_sound() -> void:
	AudioBuses.set_music_muffled(false)
	_sounds.add(&"focus", Assets.audio(SOUND_GAME, "sfx", "focus"), Tones.blip(1100.0, 0.05, 1.15, 0.18))
	_sounds.add(&"fly", Assets.audio(SOUND_GAME, "sfx", "fly"), Tones.whoosh())
	var path := Assets.audio(SOUND_GAME, "background", "city_ambience")
	if path == "":
		return
	var stream: AudioStream = load(path)
	if "loop" in stream:
		stream.set("loop", true)
	var ambience := AudioStreamPlayer.new()
	ambience.stream = stream
	ambience.bus = AudioBuses.MUSIC
	ambience.volume_db = AMBIENCE_DB
	add_child(ambience)
	ambience.play()


func _play(key: StringName) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = _sounds.get_stream(key)
	player.bus = AudioBuses.SFX
	player.volume_db = FLY_DB if key == &"fly" else FOCUS_DB
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


func open_card() -> void:
	if focus < 0:
		return
	var place: Dictionary = street.places[focus]
	App.hub_place = place.id
	if place.scene != "":
		scene_requested.emit(place.scene)
		if launches:
			get_tree().change_scene_to_file(place.scene)
		return
	var entry := App.catalog.find(place.minigame)
	_card_title.text = entry.title if entry != null else place.title
	_card_place.text = place.title if entry != null else place.soon
	_card_text.text = place.description
	_card_info.text = _progress_text(entry) if entry != null else ""
	_card_info.visible = entry != null
	if entry != null:
		_menu.set_items([
			[&"wait", "Играть · %s" % Tempo.mode_name(Tempo.Mode.WAIT)],
			[&"rhythm", "Играть · %s" % Tempo.mode_name(Tempo.Mode.RHYTHM)],
			[&"back", "Назад"],
		])
	else:
		_menu.set_items([[&"back", "Назад"]])
	var building_left := _place_position(focus).x < VIEW.x / 2.0
	_card_panel.anchor_left = 0.52 if building_left else 0.04
	_card_panel.anchor_right = 0.96 if building_left else 0.48
	_fly_to(focus, building_left)
	_card.show()
	_menu.activate(1 if entry != null and App.preferred_mode == Tempo.Mode.RHYTHM else 0)


func close_card() -> void:
	_card.hide()
	_fly_home()
	_active_since_usec = Time.get_ticks_usec()


func _on_card_chosen(id: StringName) -> void:
	if id == &"back":
		close_card()
		return
	var mode := Tempo.Mode.RHYTHM if id == &"rhythm" else Tempo.Mode.WAIT
	var place: Dictionary = street.places[focus]
	App.preferred_mode = mode
	Log.info("app", "карта: %s → %s, %s" % [place.title, place.minigame, Tempo.mode_key(mode)])
	play_requested.emit(place.minigame, mode)
	if launches:
		App.launch(place.minigame, mode)


# --- Камера ---

## Подлететь к зданию так, чтобы оно оказалось у края экрана, а меню — с другой стороны.
func _fly_to(index: int, building_left: bool) -> void:
	var target := _place_position(index)
	var screen_x := BUILDING_SCREEN_X if building_left else 1.0 - BUILDING_SCREEN_X
	var center := target + Vector2((0.5 - screen_x) * VIEW.x / ZOOM, 0.0)
	var half := VIEW / (2.0 * ZOOM)
	center = center.clamp(half, VIEW - half)
	_tween_camera(center, Vector2.ONE * ZOOM)
	_play(&"fly")


func _fly_home() -> void:
	_tween_camera(VIEW / 2.0, Vector2.ONE)
	_play(&"fly")


func _tween_camera(center: Vector2, zoom: Vector2) -> void:
	if _camera_tween != null:
		_camera_tween.kill()
	_camera_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_camera_tween.tween_property(_camera, "position", center, FLY_S)
	_camera_tween.tween_property(_camera, "zoom", zoom, FLY_S)


## Центр здания места на карте; у места без здания — центр экрана.
func _place_position(index: int) -> Vector2:
	var building: Node2D = _buildings.get(index) as Node2D
	return building.global_position if building != null else VIEW / 2.0


func _building_at(world: Vector2) -> int:
	for index: int in _buildings:
		var sprite := _buildings[index] as Sprite2D
		if sprite != null and sprite.get_rect().has_point(sprite.to_local(world)):
			return index
	return -1


func _progress_text(entry: MinigameEntry) -> String:
	var runs := App.progress.runs_of(entry.id)
	if runs == 0:
		return "Ещё не играли — начни с Ожидания: игра ждёт твоего жеста."
	var curve := DifficultyCurve.load_file(entry.curve_path)
	var best := float(App.progress.minigames.get(entry.id, {}).get("best_score", 0.0))
	return "Навык «%s»: уровень %d · прохождений %d · лучший счёт %d%%" % [
		Skills.label(curve.skill), App.progress.level(curve.skill), runs, roundi(best * 100.0),
	]


# --- Рисование: табличка над выбранным зданием ---

func _draw_overlay() -> void:
	var sprite := _buildings.get(focus) as Sprite2D
	if sprite == null or _card.visible or sprite.texture == null:
		return
	var place: Dictionary = street.places[focus]
	var half_height := sprite.texture.get_height() * absf(sprite.global_scale.y) / 2.0
	var top := sprite.global_position.y - half_height
	# Сверху у края карты места нет (там заголовок) — табличка под зданием, хвостиком вверх.
	var above := top - PLATE_SIZE.y - 24.0 >= PLATE_MIN_Y
	var anchor := Vector2(sprite.global_position.x, top if above else sprite.global_position.y + half_height)
	var plate := Rect2(Vector2(anchor.x - PLATE_SIZE.x / 2.0, anchor.y - PLATE_SIZE.y - 18.0 if above else anchor.y + 18.0), PLATE_SIZE)
	plate.position.x = clampf(plate.position.x, 16.0, VIEW.x - plate.size.x - 16.0)
	Sketch.rounded_rect(_overlay, plate, Color.WHITE, 24.0)
	var edge := plate.end.y if above else plate.position.y
	_overlay.draw_colored_polygon(PackedVector2Array([Vector2(anchor.x - 18, edge), Vector2(anchor.x + 18, edge), anchor]), Color.WHITE)
	Sketch.text(_overlay, _font, plate.position + Vector2(0, 44), place.title, 34, TEXT, HORIZONTAL_ALIGNMENT_CENTER, plate.size.x)
	var action: String = "Сжать (F) — зайти" if street.is_open(focus) else place.soon
	Sketch.text(_overlay, _font, plate.position + Vector2(0, 82), action, 24, DIM, HORIZONTAL_ALIGNMENT_CENTER, plate.size.x)


# --- Интерфейс ---

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var header := _plate()
	header.position = Vector2(32, 28)
	layer.add_child(header)
	var header_box := VBoxContainer.new()
	header.add_child(header_box)
	header_box.add_child(_label(48, TEXT, "На все руки"))
	header_box.add_child(_label(24, DIM, "Мастер: %s" % App.profile.nickname))
	header_box.add_child(_label(24, DIM, MasterRanks.progress_text(App.progress.xp)))
	var indicator := SignalIndicator.new()
	indicator.align_right = true
	indicator.position = Vector2(VIEW.x - 760 - 32, 32)
	layer.add_child(indicator)
	var hint := _plate()
	hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint.offset_bottom = -24.0
	hint.add_child(_label(24, TEXT, "Разжать (J) — следующее место · Сжать (F) — выбрать · F12 — меню разработчика"))
	layer.add_child(hint)
	_build_badge(layer)
	_build_card(layer)


## Значок места без здания на карте (Бюро): название и подпись — description.
func _build_badge(layer: CanvasLayer) -> void:
	var index := -1
	for i in street.places.size():
		if street.places[i].scene != "" and not _buildings.has(i):
			index = i
	if index < 0:
		return
	_badge = PanelContainer.new()
	_badge_style = StyleBoxFlat.new()
	_badge_style.bg_color = Color(1, 1, 1, 0.9)
	_badge_style.set_corner_radius_all(22)
	_badge_style.set_content_margin_all(14)
	_badge_style.set_border_width_all(5)
	_badge.add_theme_stylebox_override("panel", _badge_style)
	_badge.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_badge.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_badge.offset_right = -32.0
	# Над подсказкой внизу: она по центру и широкая, у правого края они бы наложились.
	_badge.offset_bottom = -106.0
	layer.add_child(_badge)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_badge.add_child(row)
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(70, 80)
	icon.draw.connect(func() -> void:
		Sketch.hand(icon, Vector2(35, 46), 0.0, 0.6, MITTEN, 0.3)
		Sketch.face(icon, Vector2(35, 50), 15.0, &"happy")
	)
	row.add_child(icon)
	var texts := VBoxContainer.new()
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.add_child(_label(26, TEXT, street.places[index].title))
	texts.add_child(_label(20, DIM, street.places[index].description))
	row.add_child(texts)


func _build_card(layer: CanvasLayer) -> void:
	_card = Control.new()
	_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_card)
	_card_panel = PanelContainer.new()
	_card_panel.anchor_top = 0.5
	_card_panel.anchor_bottom = 0.5
	_card_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var style := StyleBoxFlat.new()
	style.bg_color = Color.WHITE
	style.set_corner_radius_all(28)
	style.set_content_margin_all(40)
	_card_panel.add_theme_stylebox_override("panel", style)
	_card.add_child(_card_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	_card_panel.add_child(box)
	_card_title = _label(52, TEXT)
	_card_place = _label(26, DIM)
	_card_text = _label(28, TEXT)
	_card_info = _label(24, DIM)
	for label: Label in [_card_text, _card_info]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_menu = GestureMenu.new()
	_menu.chosen.connect(_on_card_chosen)
	for node: Control in [_card_title, _card_place, _card_text, _card_info, _menu]:
		box.add_child(node)
	box.add_child(_label(22, DIM, "Разжать — следующий пункт · Сжать — выбрать · Esc — назад"))
	_card.hide()


func _plate() -> PanelContainer:
	var plate := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1, 1, 1, 0.88)
	style.set_corner_radius_all(20)
	style.set_content_margin_all(16)
	plate.add_theme_stylebox_override("panel", style)
	return plate


func _label(font_size: int, color: Color, text: String = "") -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
