class_name MiniGameBase
extends Node2D
## Основа сцены мини-игры: чарт, часы, судьи, ЭМГ-ввод и звук.
## Наследники рисуют мир и реагируют через хуки _on_*; свой _process не пишут —
## для покадровой логики есть _minigame_process.
## Сама по себе сцена стартует с чартом chart_path (удобно запускать из редактора).
## MinigameHost выключает autostart и передаёт чарт и сложность через configure().

signal run_finished(run: RunResult)

const MUSIC_PATH := "res://assets/%s/music/%s.ogg"

@export_file("*.json") var chart_path := ""
@export var tempo_mode: Tempo.Mode = Tempo.Mode.WAIT
@export var autostart := true
## Отбивать доли щелчком в Ритме (тестовая комната).
@export var metronome := false

var chart: Chart
var difficulty := DifficultySettings.new()
var timing := Timing.new()
var conductor: Conductor
var sequencer: CueSequencer
var assist := AssistTracker.new()

var _wait_start_usec := 0
var _run_started_unix := 0
var _run_started_usec := 0
## Ожидание: когда анонсирована подсказка — от этого считается момент ответа.
var _announced_at := {}
var _scheduled: Array[Dictionary] = []
var _music: AudioStreamPlayer


func _ready() -> void:
	AudioBuses.ensure()
	conductor = Conductor.new()
	add_child(conductor)
	conductor.beat.connect(_on_beat)
	_music = AudioStreamPlayer.new()
	_music.bus = AudioBuses.MUSIC
	add_child(_music)
	assist.assisted.connect(_on_assisted)
	EmgInput.onset.connect(_on_emg_onset)
	EmgInput.release.connect(_on_emg_release)
	EmgInput.frame_processed.connect(_on_emg_frame)
	if chart == null and chart_path != "":
		chart = Chart.load_file(chart_path)
		if not chart.is_valid():
			push_error("Чарт %s: %s" % [chart_path, "; ".join(PackedStringArray(chart.errors))])
	_minigame_ready()
	if autostart and chart != null and chart.is_valid():
		start_run(tempo_mode)


func _process(delta: float) -> void:
	if is_running():
		sequencer.update(now())
	if sequencer != null:
		_run_scheduled(now())
	_minigame_process(delta)


## Чарт и сложность от MinigameHost — до start_run.
func configure(p_chart: Chart, p_difficulty: DifficultySettings) -> void:
	chart = p_chart
	difficulty = p_difficulty


func is_running() -> bool:
	return sequencer != null and not sequencer.is_finished()


## Текущее время таймлайна прохождения, с.
func now() -> float:
	return _to_timeline(Time.get_ticks_usec())


## Момент ответа на подсказку: в Ритме — по чарту, в Ожидании — когда она открывается.
func response_moment(index: int) -> float:
	if tempo_mode == Tempo.Mode.RHYTHM:
		return sequencer.cue_time(index)
	return float(_announced_at.get(index, now())) + timing.announce_s


## Когда звучит призыв и персонаж показывает, что делать. В Ритме — за lead_beats до
## ответа: призыв задаёт счёт. В Ожидании — в момент открытия подсказки: приглашение
## к жесту не должно появляться раньше, чем жест засчитается.
func call_start(index: int) -> float:
	if tempo_mode == Tempo.Mode.RHYTHM:
		return response_moment(index) - chart.lead_beats * chart.seconds_per_beat()
	return response_moment(index)


## Подсказка анонсирована, но ещё не открыта — жест сейчас ранний.
func cue_is_coming() -> bool:
	return sequencer != null and sequencer.awaiting_prompt()


## Выполнить action, когда таймлайн дойдёт до at (слоги призыва, смена жеста и т. п.).
func schedule(at: float, action: Callable) -> void:
	var i := 0
	while i < _scheduled.size() and float(_scheduled[i].at) <= at:
		i += 1
	_scheduled.insert(i, {"at": at, "action": action})


func play_sound(stream: AudioStream, bus: StringName = AudioBuses.VOICE) -> void:
	if stream == null:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = bus
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


func start_run(mode: Tempo.Mode = tempo_mode) -> void:
	if chart == null or not chart.is_valid():
		push_error("Нет корректного чарта для запуска")
		return
	stop_run()
	tempo_mode = mode
	_apply_difficulty()
	sequencer = CueSequencer.new(chart, mode, timing)
	sequencer.cue_announced.connect(_on_sequencer_announced)
	sequencer.cue_prompted.connect(_on_sequencer_prompted)
	sequencer.cue_event.connect(func(i: int, event_name: StringName, data: Dictionary) -> void: _on_cue_event(i, chart.cues[i], event_name, data))
	sequencer.cue_resolved.connect(func(i: int, result: CueResult) -> void: _on_cue_resolved(i, chart.cues[i], result))
	sequencer.stray_onset.connect(func(ch: int, _t: float, clean: bool) -> void: _on_stray_onset(ch, clean))
	sequencer.finished.connect(_on_sequencer_finished)
	_run_started_unix = int(Time.get_unix_time_from_system())
	_run_started_usec = Time.get_ticks_usec()
	if mode == Tempo.Mode.RHYTHM:
		var synced: AudioStream = _music_stream() if chart.sync == Chart.SYNC_MUSIC else null
		conductor.configure(chart.bpm, chart.offset_s, synced)
		conductor.metronome = metronome
		conductor.start()
	else:
		_wait_start_usec = _run_started_usec
	_start_music(mode)
	_on_run_started()
	sequencer.start(now())


func stop_run() -> void:
	sequencer = null
	conductor.stop()
	_music.stop()
	_scheduled.clear()
	_announced_at.clear()


func _apply_difficulty() -> void:
	timing = Timing.new()
	var unknown := timing.apply_overrides(difficulty.timing)
	if not unknown.is_empty():
		push_warning("Неизвестные поля Timing в сложности: %s" % [unknown])
	var thresholds := PackedFloat32Array([difficulty.on_threshold, difficulty.on_threshold])
	for ch in Emg.CHANNEL_COUNT:
		EmgInput.recognizer.set_on_threshold(ch, thresholds[ch])
	timing.dip_levels = thresholds
	assist.reset(thresholds)


func _start_music(mode: Tempo.Mode) -> void:
	AudioBuses.set_music_muffled(mode == Tempo.Mode.WAIT)
	if chart.sync == Chart.SYNC_MUSIC and mode == Tempo.Mode.RHYTHM:
		return  # трек ведёт Conductor
	var stream := _music_stream()
	if stream != null:
		_music.stream = stream
		_music.play()


func _music_stream() -> AudioStream:
	if chart.music == "":
		return null
	var path := MUSIC_PATH % [chart.minigame, chart.music]
	if not ResourceLoader.exists(path):
		return null
	var stream: AudioStream = load(path)
	if "loop" in stream:
		stream.set("loop", true)
	return stream


func _to_timeline(t_usec: int) -> float:
	if tempo_mode == Tempo.Mode.RHYTHM:
		return conductor.time_at_usec(t_usec)
	return (t_usec - _wait_start_usec) / 1e6


func _run_scheduled(t: float) -> void:
	while not _scheduled.is_empty() and float(_scheduled[0].at) <= t:
		var item: Dictionary = _scheduled.pop_front()
		(item.action as Callable).call()


## Каналы, у которых сейчас открыта подсказка, — для страховки порога.
func _open_channels() -> Array[bool]:
	var open: Array[bool] = [false, false]
	for index: int in sequencer.open_indices():
		var ch := chart.cues[index].channel
		if ch >= 0:
			open[ch] = true
	return open


func _on_sequencer_announced(index: int) -> void:
	if tempo_mode == Tempo.Mode.WAIT:
		_announced_at[index] = now()
	_on_cue_announced(index, chart.cues[index])


func _on_sequencer_prompted(index: int) -> void:
	var cue := chart.cues[index]
	_on_cue_prompted(index, cue)
	# Жест, начатый раньше и всё ещё зажатый, не засчитается: нужен новый.
	if cue.channel >= 0 and EmgInput.recognizer.is_active(cue.channel):
		_on_cue_event(index, cue, &"held_before_prompt", {})


func _on_emg_onset(ch: int, t_usec: int, clean: bool, selectivity: float) -> void:
	if is_running():
		assist.on_onset(ch)
		sequencer.on_onset(ch, _to_timeline(t_usec), clean, selectivity)
	_on_onset(ch, clean)


func _on_emg_release(ch: int, t_usec: int, duration_usec: int, peak: float) -> void:
	if is_running():
		sequencer.on_release(ch, _to_timeline(t_usec), duration_usec / 1e6, peak)
	_on_release(ch)


func _on_emg_frame(t_usec: int, levels: PackedFloat32Array) -> void:
	if is_running():
		assist.feed(levels, _open_channels())
		sequencer.on_levels(_to_timeline(t_usec), levels)
	_on_levels(levels)


func _on_assisted(ch: int, threshold: float) -> void:
	if not is_running():
		return
	EmgInput.recognizer.set_on_threshold(ch, threshold)
	var dips := timing.dip_levels
	dips[ch] = threshold
	timing.dip_levels = dips
	sequencer.run.assists.append({"t": now(), "channel": ch, "threshold": threshold})
	_on_assist(ch)


func _on_sequencer_finished(run: RunResult) -> void:
	run.started_unix = _run_started_unix
	run.duration_s = (Time.get_ticks_usec() - _run_started_usec) / 1e6
	conductor.stop()
	_music.stop()
	_on_run_finished(run)
	run_finished.emit(run)


# --- Хуки для наследников ---

func _minigame_ready() -> void:
	pass


func _minigame_process(_delta: float) -> void:
	pass


func _on_run_started() -> void:
	pass


## Подсказка анонсирована: персонаж выходит, звучит призыв.
func _on_cue_announced(_index: int, _cue: Cue) -> void:
	pass


## Подсказка открыта: с этого момента жест засчитывается.
func _on_cue_prompted(_index: int, _cue: Cue) -> void:
	pass


## События судьи: hold_started, release_now, dip, attempt_failed, hint; и от основы —
## held_before_prompt: подсказка открылась, а жест её канала зажат с прошлого раза.
func _on_cue_event(_index: int, _cue: Cue, _event_name: StringName, _data: Dictionary) -> void:
	pass


func _on_cue_resolved(_index: int, _cue: Cue, _result: CueResult) -> void:
	pass


## Жест вне подсказок: фальстарт или срабатывание в покое. Ранний ли он —
## cue_is_coming().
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


## Страховка снизила порог канала — можно подбодрить игрока.
func _on_assist(_ch: int) -> void:
	pass


func _on_run_finished(_run: RunResult) -> void:
	pass
