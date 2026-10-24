class_name MiniGameBase
extends Node2D
## Основа сцены мини-игры: чарт, часы, судьи и ЭМГ-ввод.
## Наследники рисуют мир и реагируют через хуки _on_*; в _process не лезут —
## для покадровой логики есть _minigame_process.

signal run_finished(run: RunResult)

@export_file("*.json") var chart_path := ""
@export var tempo_mode: Tempo.Mode = Tempo.Mode.WAIT
## Отбивать доли щелчком в Ритме, если у чарта нет музыки.
@export var metronome := true

var chart: Chart
var timing := Timing.new()
var conductor: Conductor
var sequencer: CueSequencer

var _wait_start_usec := 0


func _ready() -> void:
	conductor = Conductor.new()
	add_child(conductor)
	conductor.beat.connect(_on_beat)
	EmgInput.onset.connect(_on_emg_onset)
	EmgInput.release.connect(_on_emg_release)
	EmgInput.frame_processed.connect(_on_emg_frame)
	if chart_path != "":
		chart = Chart.load_file(chart_path)
		if not chart.is_valid():
			push_error("Чарт %s: %s" % [chart_path, "; ".join(PackedStringArray(chart.errors))])
	_minigame_ready()


func _process(delta: float) -> void:
	if is_running():
		sequencer.update(now())
	_minigame_process(delta)


func is_running() -> bool:
	return sequencer != null and not sequencer.is_finished()


## Текущее время таймлайна прохождения, с.
func now() -> float:
	return _to_timeline(Time.get_ticks_usec())


func start_run(mode: Tempo.Mode = tempo_mode) -> void:
	if chart == null or not chart.is_valid():
		push_error("Нет корректного чарта для запуска")
		return
	stop_run()
	tempo_mode = mode
	timing.dip_levels = PackedFloat32Array([
		EmgInput.recognizer.on_threshold(Emg.A),
		EmgInput.recognizer.on_threshold(Emg.B),
	])
	sequencer = CueSequencer.new(chart, mode, timing)
	sequencer.cue_announced.connect(func(i: int) -> void: _on_cue_announced(i, chart.cues[i]))
	sequencer.cue_prompted.connect(func(i: int) -> void: _on_cue_prompted(i, chart.cues[i]))
	sequencer.cue_event.connect(func(i: int, event_name: StringName, data: Dictionary) -> void: _on_cue_event(i, chart.cues[i], event_name, data))
	sequencer.cue_resolved.connect(func(i: int, result: CueResult) -> void: _on_cue_resolved(i, chart.cues[i], result))
	sequencer.stray_onset.connect(func(ch: int, _t: float, clean: bool) -> void: _on_stray_onset(ch, clean))
	sequencer.finished.connect(_on_sequencer_finished)
	if mode == Tempo.Mode.RHYTHM:
		conductor.configure(chart.bpm, chart.offset_s)
		conductor.metronome = metronome
		conductor.start()
	else:
		_wait_start_usec = Time.get_ticks_usec()
	_on_run_started()
	sequencer.start(now())


func stop_run() -> void:
	sequencer = null
	conductor.stop()


func _to_timeline(t_usec: int) -> float:
	if tempo_mode == Tempo.Mode.RHYTHM:
		return conductor.time_at_usec(t_usec)
	return (t_usec - _wait_start_usec) / 1e6


func _on_emg_onset(ch: int, t_usec: int, clean: bool, selectivity: float) -> void:
	if is_running():
		sequencer.on_onset(ch, _to_timeline(t_usec), clean, selectivity)
	_on_onset(ch, clean)


func _on_emg_release(ch: int, t_usec: int, duration_usec: int, peak: float) -> void:
	if is_running():
		sequencer.on_release(ch, _to_timeline(t_usec), duration_usec / 1e6, peak)
	_on_release(ch)


func _on_emg_frame(t_usec: int, levels: PackedFloat32Array) -> void:
	if is_running():
		sequencer.on_levels(_to_timeline(t_usec), levels)
	_on_levels(levels)


func _on_sequencer_finished(run: RunResult) -> void:
	conductor.stop()
	_on_run_finished(run)
	run_finished.emit(run)


# --- Хуки для наследников ---

func _minigame_ready() -> void:
	pass


func _minigame_process(_delta: float) -> void:
	pass


func _on_run_started() -> void:
	pass


## Подсказка анонсирована: персонаж выходит, звучит «зов».
func _on_cue_announced(_index: int, _cue: Cue) -> void:
	pass


## Подсказка открыта: с этого момента жест засчитывается.
func _on_cue_prompted(_index: int, _cue: Cue) -> void:
	pass


## События судьи: hold_started, release_now, dip, attempt_failed, hint.
func _on_cue_event(_index: int, _cue: Cue, _event_name: StringName, _data: Dictionary) -> void:
	pass


func _on_cue_resolved(_index: int, _cue: Cue, _result: CueResult) -> void:
	pass


## Жест вне подсказок: фальстарт или срабатывание в покое.
func _on_stray_onset(_ch: int, _clean: bool) -> void:
	pass


## Мгновенный отклик на жест, ещё до судейства.
func _on_onset(_ch: int, _clean: bool) -> void:
	pass


func _on_release(_ch: int) -> void:
	pass


## Уровни каналов каждый кадр — для анимации, которая следует за мышцей.
func _on_levels(_levels: PackedFloat32Array) -> void:
	pass


func _on_beat(_index: int) -> void:
	pass


func _on_run_finished(_run: RunResult) -> void:
	pass
