extends CanvasLayer
## Отладочный оверлей (autoload DebugOverlay).
## F1 — показать/скрыть, F2 — переключить источник ЭМГ.

const LOG_SIZE := 8
const STATE_NAMES := ["покой", "проверка", "жест"]

var _status: Label
var _log_label: Label
var _log: Array[String] = []
var _sources: Array[Callable] = [
	func() -> EmgSource: return EmulatorEmgSource.new(),
	func() -> EmgSource: return SyntheticEmgSource.demo(),
]
var _source_index := 0


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build()
	EmgInput.onset.connect(_on_onset)
	EmgInput.release.connect(_on_release)
	EmgInput.source_changed.connect(func(source: EmgSource) -> void: _push("источник: " + source.get_display_name()))


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_F1:
			visible = not visible
			get_viewport().set_input_as_handled()
		KEY_F2:
			_source_index = (_source_index + 1) % _sources.size()
			EmgInput.set_source(_sources[_source_index].call())
			get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not visible:
		return
	var lines := PackedStringArray()
	lines.append("FPS %d · источник: %s" % [Engine.get_frames_per_second(), EmgInput.source.get_display_name()])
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
	_log_label.text = "\n".join(PackedStringArray(_log))


func _build() -> void:
	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -700.0
	panel.offset_right = -20.0
	panel.offset_top = 150.0
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	_status = _label(20)
	box.add_child(_status)
	var graph := SignalGraph.new()
	graph.custom_minimum_size = Vector2(660, 200)
	box.add_child(graph)
	_log_label = _label(16)
	box.add_child(_log_label)


func _label(font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	return label


func _on_onset(ch: int, _t_usec: int, clean: bool, selectivity: float) -> void:
	_push("%s ▲ %s, селективность %.2f" % [Emg.channel_label(ch), "чисто" if clean else "коконтракция", selectivity])


func _on_release(ch: int, _t_usec: int, duration_usec: int, peak: float) -> void:
	_push("%s ▼ %d мс, пик %d%%" % [Emg.channel_label(ch), roundi(duration_usec / 1000.0), roundi(peak * 100.0)])


func _push(line: String) -> void:
	_log.append(line)
	if _log.size() > LOG_SIZE:
		_log.pop_front()
