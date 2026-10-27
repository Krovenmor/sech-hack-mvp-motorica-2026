extends CanvasLayer
## Отладочный оверлей (autoload DebugOverlay): уровни каналов, у сырого источника — сырой
## сигнал до фильтров, график уровней, под ним таймлайн прохождения (окна ввода, жесты, звуки)
## и последние строки журнала.
## F1 — показать/скрыть, F2 — переключить источник ЭМГ (эмулятор, синтетика, сырая синтетика,
## записи из ReplayEmgSource.FOLDER), F3 — журнал DEBUG / INFO.

const STATE_NAMES := ["покой", "проверка", "жест"]
const LEGEND := "окна: тёмное — «Отлично», | — доля, рамка — итог · ввод: ▲ начало, ▼ конец, серый — мимо окна · звук — когда слышно, | — слог"

var _status: Label
var _log_label: Label
var _raw_graph: RawGraph
var _sources: Array[Callable] = [
	func() -> EmgSource: return EmulatorEmgSource.new(),
	func() -> EmgSource: return SyntheticEmgSource.demo(),
	func() -> EmgSource: return SyntheticEmgSource.demo_raw(),
]
var _source_index := 0


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	for path in ReplayEmgSource.find_all():
		_sources.append(func() -> EmgSource: return ReplayEmgSource.load_file(path))
	_build()


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_F1:
			visible = not visible
			get_viewport().set_input_as_handled()
		KEY_F2:
			_next_source()
			get_viewport().set_input_as_handled()
		KEY_F3:
			Log.level = Log.Level.INFO if Log.level == Log.Level.DEBUG else Log.Level.DEBUG
			Log.info("app", "журнал: %s" % Log.LEVEL_NAMES[Log.level])
			get_viewport().set_input_as_handled()


## Следующий источник по кругу; запись, которая не читается, пропускаем.
func _next_source() -> void:
	for attempt in _sources.size():
		_source_index = (_source_index + 1) % _sources.size()
		var source: EmgSource = _sources[_source_index].call()
		if source != null:
			EmgInput.set_source(source)
			return


func _process(_delta: float) -> void:
	if not visible:
		return
	_raw_graph.visible = EmgInput.source.kind == EmgSource.Kind.RAW
	var lines := PackedStringArray()
	lines.append("FPS %d · источник: %s · журнал %s (F3)" % [Engine.get_frames_per_second(), EmgInput.source.get_display_name(), Log.LEVEL_NAMES[Log.level]])
	var rec := EmgInput.recognizer
	for ch in Emg.CHANNEL_COUNT:
		lines.append("%s  %3d%%  порог %d / %d%%  %s" % [
			Emg.channel_label(ch),
			roundi(EmgInput.level(ch) * 100.0),
			roundi(rec.on_threshold(ch) * 100.0),
			roundi(rec.off_threshold(ch) * 100.0),
			STATE_NAMES[rec.state(ch)],
		])
	_status.text = "\n".join(lines)
	_log_label.text = "\n".join(PackedStringArray(Log.recent))


func _build() -> void:
	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -700.0
	panel.offset_right = -20.0
	panel.offset_top = 150.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.1, 0.92)
	style.set_content_margin_all(10.0)
	style.set_corner_radius_all(8)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	_status = _label(20)
	box.add_child(_status)
	_raw_graph = RawGraph.new()
	_raw_graph.custom_minimum_size = Vector2(660, 120)
	box.add_child(_raw_graph)
	var graph := SignalGraph.new()
	graph.custom_minimum_size = Vector2(660, 200)
	box.add_child(graph)
	var timeline := TimelineGraph.new()
	timeline.custom_minimum_size = Vector2(660, 150)
	box.add_child(timeline)
	var legend := _label(12)
	legend.text = LEGEND
	legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	legend.custom_minimum_size.x = 660
	box.add_child(legend)
	_log_label = _label(13)
	_log_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_log_label.custom_minimum_size.x = 660
	box.add_child(_log_label)


func _label(font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	return label

