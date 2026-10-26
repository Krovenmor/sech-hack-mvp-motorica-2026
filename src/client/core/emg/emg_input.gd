extends Node
## Шина ЭМГ-ввода (autoload EmgInput): источник → нормализация → жесты.
## Игры и UI слушают только её сигналы и не знают, откуда пришёл сигнал.

## Кадр источника до нормализации — для калибровки (CalibrationFlow).
signal raw_frame(t_usec: int, values: PackedFloat32Array)
signal frame_processed(t_usec: int, levels: PackedFloat32Array)
signal onset(ch: int, t_usec: int, clean: bool, selectivity: float)
signal release(ch: int, t_usec: int, duration_usec: int, peak: float)
signal source_changed(source: EmgSource)
signal calibration_changed(calibration: EmgCalibration)

var source: EmgSource
var processor := SignalProcessor.new()
var recognizer := GestureRecognizer.new()
## Качество сигнала (обрыв, насыщение, шум, наводка) — индикатор на экранах и автопауза.
var quality := SignalQuality.new()
## Последние уровни каналов, доля от MVC.
var levels := PackedFloat32Array([0.0, 0.0])


func _ready() -> void:
	# Ввод обрабатывается раньше игровых узлов в том же тике.
	process_physics_priority = -100
	recognizer.onset.connect(_on_recognizer_onset)
	recognizer.release.connect(_on_recognizer_release)
	quality.changed.connect(_on_quality_changed)
	set_source(EmulatorEmgSource.new())


func set_source(new_source: EmgSource, calibration: EmgCalibration = null) -> void:
	if source != null:
		source.stop()
		source.frame_ready.disconnect(_on_frame)
	source = new_source
	processor.calibration = calibration if calibration != null else source.default_calibration()
	recognizer.reset()
	quality.reset()
	levels = PackedFloat32Array([0.0, 0.0])
	source.frame_ready.connect(_on_frame)
	source.start()
	Log.info("emg", "источник: %s" % source.get_display_name())
	source_changed.emit(source)


## Новая калибровка текущего источника (после мастера калибровки или из профиля).
func set_calibration(calibration: EmgCalibration) -> void:
	processor.calibration = calibration
	recognizer.reset()
	calibration_changed.emit(calibration)


## Калибровка нужна источнику: его значения — огибающая в своих единицах, а не доля MVC.
func needs_calibration() -> bool:
	return source != null and source.kind == EmgSource.Kind.ENVELOPE


func level(ch: int) -> float:
	return levels[ch]


func _physics_process(_delta: float) -> void:
	if source != null:
		source.poll(Time.get_ticks_usec())
		quality.tick(Time.get_ticks_usec() / 1e6)


func _on_frame(t_usec: int, values: PackedFloat32Array) -> void:
	raw_frame.emit(t_usec, values)
	levels = processor.process(source.kind, values)
	recognizer.feed(t_usec, levels)
	var active: Array[bool] = [recognizer.state(Emg.A) != GestureRecognizer.State.IDLE, recognizer.state(Emg.B) != GestureRecognizer.State.IDLE]
	quality.feed(t_usec / 1e6, values, levels, active, source.kind == EmgSource.Kind.ENVELOPE)
	frame_processed.emit(t_usec, levels)


func _on_quality_changed(ch: int, _status: SignalQuality.Status, problem: StringName) -> void:
	var channel := "оба канала" if ch < 0 else "канал %s" % Emg.channel_label(ch)
	Log.info("emg", "сигнал, %s: %s" % [channel, SignalQuality.PROBLEM_LABELS.get(problem, "в порядке")])


func _on_recognizer_onset(ch: int, t_usec: int, clean: bool, selectivity: float) -> void:
	Log.debug("emg", "%s ▲ %s, селективность %.2f, порог пересечён %.0f мс назад" % [
		Emg.channel_label(ch), "чисто" if clean else "коконтракция", selectivity, (Time.get_ticks_usec() - t_usec) / 1000.0,
	])
	onset.emit(ch, t_usec, clean, selectivity)


func _on_recognizer_release(ch: int, t_usec: int, duration_usec: int, peak: float) -> void:
	Log.debug("emg", "%s ▼ %d мс, пик %d%%" % [Emg.channel_label(ch), roundi(duration_usec / 1000.0), roundi(peak * 100.0)])
	release.emit(ch, t_usec, duration_usec, peak)
