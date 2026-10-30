class_name MiniGameBase
extends Node2D
## Основа сцены мини-игры: чарт, часы, судьи, ЭМГ-ввод и звук.
## Наследники рисуют мир и реагируют через хуки _on_*; свой _process не пишут —
## для покадровой логики есть _minigame_process.
## Сама по себе сцена стартует с чартом chart_path (удобно запускать из редактора).
## MinigameHost выключает autostart и передаёт чарт и сложность через configure().

signal run_finished(run: RunResult)
## Сцена после прохождения доиграла (_start_outro) — можно показывать итог.
signal outro_finished

@export_file("*.json") var chart_path := ""
@export var tempo_mode: Tempo.Mode = Tempo.Mode.WAIT
@export var autostart := true
## Отбивать доли щелчком в Ритме (тестовая комната).
@export var metronome := false
## Баланс записей конкретной игры; не меняет общие шины других сцен.
@export var music_volume_db := 0.0
@export var voice_volume_db := 0.0
## Ритм: сколько звучит самый длинный записанный призыв игры до жеста (SoundBank.call_lead) —
## игра задаёт в _minigame_ready, анонс приходит не позже этого до доли.
var call_lead_s := 0.0
## Ожидание: сколько персонаж выходит на сцену — первая подсказка анонсируется после.
## В Ритме подсказки идут по часам: выход должен успеть до первого призыва.
var intro_s := 0.0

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
## Подсказка → после какого момента её призыв больше не звучит (stop_call).
var _call_cut_after := {}
## Подсказка → {player, gesture_at}: звучащая записанная фраза призыва и момент жеста в ней.
var _calls := {}
## Подсказка → номер последнего призыва: звук прежнего (до смены жеста) уже не запускается.
var _call_ids := {}
## Сигнал (schedule_signal) → номер последнего: отменённый уже не запускается.
var _signal_ids := {}
## Сигнал → его звучащий плеер.
var _signals := {}
## Пауза (обрыв связи с датчиками): с какого момента; -1 — не на паузе.
var _paused_at_usec := -1
var _music: AudioStreamPlayer
## Прохождение окончено, а сцена ещё доигрывает (_start_outro).
var _outro := false


func _ready() -> void:
	AudioBuses.ensure()
	conductor = Conductor.new()
	add_child(conductor)
	conductor.beat.connect(_on_beat)
	_music = AudioStreamPlayer.new()
	_music.bus = AudioBuses.MUSIC
	add_child(_music)
	# Фон — луп и у форматов без флага loop (wav): доиграл — сначала.
	_music.finished.connect(_music.play)
	assist.assisted.connect(_on_assisted)
	EmgInput.onset.connect(_on_emg_onset)
	EmgInput.release.connect(_on_emg_release)
	EmgInput.frame_processed.connect(_on_emg_frame)
	EmgInput.quality.changed.connect(_on_quality_changed)
	if chart == null and chart_path != "":
		chart = Chart.load_file(chart_path)
		if not chart.is_valid():
			Log.error("run", "чарт %s: %s" % [chart_path, "; ".join(PackedStringArray(chart.errors))])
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


func is_paused() -> bool:
	return _paused_at_usec >= 0


## Пауза прохождения: игра не обрабатывается, звуки и музыка замирают, жесты не судятся.
## Часы прохождения при продолжении сдвигаются на длительность паузы — Ритм продолжается
## с того же места, подсказки и окна не сгорают.
func pause(reason: StringName) -> void:
	if is_paused() or not is_running():
		return
	_paused_at_usec = Time.get_ticks_usec()
	process_mode = Node.PROCESS_MODE_DISABLED
	conductor.set_paused(true)
	for player in _sound_players():
		player.stream_paused = true
	sequencer.run.signal_events.append({"t": now(), "event": "pause", "reason": str(reason)})
	Log.info("run", "пауза (%s) в t=%.3f" % [reason, now()])


func resume() -> void:
	if not is_paused():
		return
	var paused_usec := Time.get_ticks_usec() - _paused_at_usec
	_paused_at_usec = -1
	if tempo_mode == Tempo.Mode.RHYTHM:
		conductor.set_paused(false, paused_usec)
	else:
		_wait_start_usec += paused_usec
	_run_started_usec += paused_usec
	for player in _sound_players():
		player.stream_paused = false
	process_mode = Node.PROCESS_MODE_INHERIT
	sequencer.run.signal_events.append({"t": now(), "event": "resume", "paused_s": paused_usec / 1e6})
	Log.info("run", "продолжаем после паузы %.1f с, t=%.3f" % [paused_usec / 1e6, now()])


func _sound_players() -> Array[AudioStreamPlayer]:
	var players: Array[AudioStreamPlayer] = []
	for child in get_children():
		if child is AudioStreamPlayer:
			players.append(child)
	return players


## Текущее время таймлайна прохождения, с.
func now() -> float:
	return _to_timeline(Time.get_ticks_usec())


## Момент ответа на подсказку: в Ритме — по чарту, в Ожидании — когда она открывается.
func response_moment(index: int) -> float:
	if tempo_mode == Tempo.Mode.RHYTHM:
		return sequencer.cue_time(index)
	return float(_announced_at.get(index, now())) + timing.announce_s


## Когда звучит призыв и персонаж показывает, что делать. В Ритме — за lead_beats до
## ответа (или дольше, если записанный призыв длиннее, call_lead_s): призыв задаёт счёт.
## В Ожидании — в момент открытия подсказки: приглашение к жесту не должно появляться
## раньше, чем жест засчитается.
func call_start(index: int) -> float:
	if tempo_mode == Tempo.Mode.RHYTHM:
		return response_moment(index) - sequencer.call_lead()
	return response_moment(index)


## Отменить подсказку, пока она не открыта: персонажа нет на месте.
func skip_cue(index: int) -> void:
	if sequencer != null:
		sequencer.skip(index)


## Подсказка анонсирована, но ещё не открыта — жест сейчас ранний.
func cue_is_coming() -> bool:
	return sequencer != null and sequencer.awaiting_prompt()


## Выполнить action, когда таймлайн дойдёт до at (слоги призыва, смена жеста и т. п.).
func schedule(at: float, action: Callable) -> void:
	var i := 0
	while i < _scheduled.size() and float(_scheduled[i].at) <= at:
		i += 1
	_scheduled.insert(i, {"at": at, "action": action})


## Призыв к подсказке index (CallPhrase). Записанная фраза: в Ритме — так, чтобы её timing
## пришёлся на долю ответа, в Ожидании — с открытия подсказки. Если её начало уже прошло
## (позднее расписание, смена жеста у «хитреца»), она играет с нужного места файла.
## Заглушка — слог на каждой доле призыва. Звук запускается раньше на задержку вывода,
## чтобы его было слышно ровно в срок.
func schedule_call(index: int, phrase: CallPhrase) -> void:
	if phrase == null:
		return
	var call_id := int(_call_ids.get(index, 0)) + 1
	_call_ids[index] = call_id
	_call_cut_after.erase(index)
	var moment := response_moment(index)
	var lead := AudioServer.get_output_latency()
	if phrase.is_recorded():
		var start := moment + phrase.start_offset(tempo_mode)
		schedule(start - lead, _play_call.bind(index, call_id, phrase, start))
		return
	for at in phrase.beats(tempo_mode, chart.seconds_per_beat(), chart.lead_beats):
		schedule(moment + at - lead, _play_call_syllable.bind(index, call_id, phrase.stream, moment + at))


## Персонаж перестаёт звать: звучащая фраза призыва затихает, слоги заглушки впереди
## отменяются. Если до момента жеста не дальше окна good (в Ритме жест чуть раньше доли),
## призыв доигрывает. force — без исключения (смена жеста у «хитреца»).
func stop_call(index: int, force: bool = false) -> void:
	var cut_after := now() + (0.0 if force else timing.good)
	_call_cut_after[index] = cut_after
	var playing: Dictionary = _calls.get(index, {})
	if not playing.is_empty() and float(playing.gesture_at) > cut_after:
		_fade_out(playing.player)
		_calls.erase(index)


## Сигнал по ходу подсказки — например, «отпусти» в конце удержания. Записанная фраза
## звучит так, чтобы её timing пришёлся на moment, в любом режиме темпа; заглушка — один
## звук в moment. Если начало уже прошло, фраза играет с нужного места файла.
## key — чем сигнал отменить (cancel_signal); новый сигнал с тем же key заменяет прежний.
func schedule_signal(key: StringName, phrase: CallPhrase, moment: float) -> void:
	if phrase == null:
		return
	var signal_id := int(_signal_ids.get(key, 0)) + 1
	_signal_ids[key] = signal_id
	var start := moment - phrase.lead()
	schedule(start - AudioServer.get_output_latency(), _play_signal.bind(key, signal_id, phrase, start))


## Сигнал больше не нужен (отпустили раньше): ещё не начавшийся не прозвучит, звучащий затихнет.
func cancel_signal(key: StringName) -> void:
	_signal_ids[key] = int(_signal_ids.get(key, 0)) + 1
	var playing: Variant = _signals.get(key)
	_signals.erase(key)
	if is_instance_valid(playing):
		_fade_out(playing)


func play_sound(stream: AudioStream, bus: StringName = AudioBuses.VOICE, from: float = 0.0, length: float = INF) -> void:
	_start_sound(stream, bus, from, length, NAN)


## Через сколько после play() звук слышно: задержка вывода и время до ближайшего замеса.
func audio_delay() -> float:
	return AudioServer.get_output_latency() + AudioServer.get_time_to_next_mix()


## Момент таймлайна t в секундах Time.get_ticks_usec() — ось отладочного таймлайна.
func ticks_at(t: float) -> float:
	if tempo_mode == Tempo.Mode.RHYTHM:
		return conductor.usec_at(t) / 1e6
	return _wait_start_usec / 1e6 + t


## start — когда по таймлайну должно быть слышно начало файла.
func _play_call(index: int, call_id: int, phrase: CallPhrase, start: float) -> void:
	var gesture_at := start + phrase.timing
	if call_id != _call_ids.get(index) or gesture_at > float(_call_cut_after.get(index, INF)):
		Log.debug("audio", "#%d призыв отменён: персонаж уже не зовёт" % index)
		return
	# Звук будет слышен через audio_delay(), а кадр мог запоздать — догоняем по файлу,
	# чтобы timing прозвучал ровно на доле.
	var delay := audio_delay()
	var late := maxf(0.0, now() + delay - start)
	var player := _start_sound(phrase.stream, AudioBuses.VOICE, late, INF, gesture_at, delay)
	if player != null:
		_calls[index] = {"player": player, "gesture_at": gesture_at}


## start — когда по таймлайну должно быть слышно начало файла.
func _play_signal(key: StringName, signal_id: int, phrase: CallPhrase, start: float) -> void:
	if signal_id != _signal_ids.get(key):
		return
	var delay := audio_delay()
	var late := maxf(0.0, now() + delay - start)
	var player := _start_sound(phrase.stream, AudioBuses.VOICE, late, INF, start + phrase.lead(), delay)
	if player != null:
		_signals[key] = player


func _play_call_syllable(index: int, call_id: int, stream: AudioStream, at: float) -> void:
	if call_id != _call_ids.get(index) or at > float(_call_cut_after.get(index, INF)):
		return
	_start_sound(stream, AudioBuses.VOICE, 0.0, INF, at)


func _fade_out(player: AudioStreamPlayer) -> void:
	if not is_instance_valid(player):
		return
	var tween := create_tween()
	tween.tween_property(player, "volume_db", -60.0, 0.06)
	tween.tween_callback(_end_sound.bind(player))


## marker — когда по таймлайну слышно отмеченный момент звука (жест в призыве; NAN — нет).
## delay — audio_delay(), посчитанная один раз: время до замеса изредка скачет даже внутри кадра.
func _start_sound(stream: AudioStream, bus: StringName, from: float, length: float, marker: float, delay: float = NAN) -> AudioStreamPlayer:
	if stream == null or length <= 0.0:
		return null
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = bus
	if bus == AudioBuses.VOICE:
		player.volume_db = voice_volume_db
	add_child(player)
	player.finished.connect(_end_sound.bind(player))
	# Игру удалили посреди звука («Ещё раз», меню) — плеер уходит вместе с ней.
	var id := player.get_instance_id()
	player.tree_exiting.connect(func() -> void: TimelineTrace.sound_ended(id, TimelineTrace.now() + AudioServer.get_output_latency()))
	player.play(from)
	if length < INF:
		schedule(now() + length, _end_sound.bind(player))
	if is_nan(delay):
		delay = audio_delay()
	var sound_name := _sound_name(stream)
	TimelineTrace.sound_started(id, sound_name, bus, TimelineTrace.now() + delay, _trace_time(marker))
	if Log.enabled(Log.Level.DEBUG):
		var mark := "" if is_nan(marker) else ", жест в t=%.3f" % marker
		Log.debug("audio", "%s ▶ с %.3f с файла, слышно с t=%.3f%s" % [sound_name, from, now() + delay, mark])
	return player


func _end_sound(player: AudioStreamPlayer) -> void:
	if not is_instance_valid(player) or player.is_queued_for_deletion():
		return
	var heard := audio_delay()
	TimelineTrace.sound_ended(player.get_instance_id(), TimelineTrace.now() + heard)
	Log.debug("audio", "%s ■ слышно до t=%.3f" % [_sound_name(player.stream), now() + heard])
	player.queue_free()


static func _sound_name(stream: AudioStream) -> String:
	if stream.resource_path != "":
		return stream.resource_path.get_file()
	return stream.resource_name if stream.resource_name != "" else "синт"


func start_run(mode: Tempo.Mode = tempo_mode) -> void:
	if chart == null or not chart.is_valid():
		Log.error("run", "нет корректного чарта для запуска")
		return
	stop_run()
	tempo_mode = mode
	_apply_difficulty()
	if chart.sync == Chart.SYNC_MUSIC:
		_apply_music_grid()
	sequencer = CueSequencer.new(chart, mode, timing)
	sequencer.call_lead_s = call_lead_s
	# Отладочный таймлайн и журнал — раньше хуков игры, чтобы записи шли до её реакции.
	sequencer.cue_event.connect(_trace_cue_event)
	sequencer.cue_resolved.connect(_trace_cue_resolved)
	sequencer.cue_skipped.connect(_trace_cue_skipped)
	sequencer.stray_onset.connect(_trace_stray_onset)
	sequencer.cue_announced.connect(_on_sequencer_announced)
	sequencer.cue_prompted.connect(_on_sequencer_prompted)
	sequencer.cue_skipped.connect(func(i: int) -> void: _on_cue_skipped(i, chart.cues[i]))
	sequencer.cue_event.connect(func(i: int, event_name: StringName, data: Dictionary) -> void: _on_cue_event(i, chart.cues[i], event_name, data))
	sequencer.cue_resolved.connect(func(i: int, result: CueResult) -> void: _on_cue_resolved(i, chart.cues[i], result))
	sequencer.stray_onset.connect(func(ch: int, _t: float, clean: bool, offset: float) -> void: _on_stray_onset(ch, clean, offset))
	sequencer.finished.connect(_on_sequencer_finished)
	_run_started_unix = int(Time.get_unix_time_from_system())
	_run_started_usec = Time.get_ticks_usec()
	if mode == Tempo.Mode.RHYTHM:
		var synced: AudioStream = _music_stream(false) if chart.sync == Chart.SYNC_MUSIC else null
		conductor.configure(chart.bpm, chart.offset_s, synced)
		conductor.music_volume_db = music_volume_db
		conductor.metronome = metronome
		conductor.start()
		TimelineTrace.set_beats(ticks_at(chart.time_of(0.0)), chart.seconds_per_beat())
	else:
		_wait_start_usec = _run_started_usec
		TimelineTrace.set_beats(NAN, 0.0)
	Log.info("run", "%s · %s: чарт %s, уровень %d, %d BPM, подсказок %d, порог %.2f" % [
		chart.minigame, Tempo.mode_key(mode), chart.id, difficulty.level, roundi(chart.bpm), chart.cues.size(), difficulty.on_threshold,
	])
	Log.debug("run", "окна Ритма: «Отлично» −%.2f…+%.2f, «Хорошо» −%.2f…+%.2f; задержка вывода %.0f мс" % [
		timing.perfect, timing.perfect_late, timing.good, timing.good_late, AudioServer.get_output_latency() * 1000.0,
	])
	_start_music(mode)
	_on_run_started()
	if mode == Tempo.Mode.WAIT and intro_s > 0.0:
		schedule(now() + intro_s, func() -> void: sequencer.start(now()))
	else:
		sequencer.start(now())


func _exit_tree() -> void:
	TimelineTrace.close_open(TimelineTrace.now())


func stop_run() -> void:
	TimelineTrace.close_open(TimelineTrace.now())
	sequencer = null
	conductor.stop()
	_music.stop()
	_scheduled.clear()
	_announced_at.clear()
	_call_cut_after.clear()
	_calls.clear()
	_call_ids.clear()
	_signal_ids.clear()
	_signals.clear()
	_outro = false


func is_outro_playing() -> bool:
	return _outro


## Сцена после прохождения доиграла (_start_outro): музыка стихает, можно показывать итог.
func finish_outro() -> void:
	if not _outro:
		return
	_outro = false
	conductor.stop()
	_music.stop()
	outro_finished.emit()


func _apply_difficulty() -> void:
	timing = Timing.new()
	var unknown := timing.apply_overrides(difficulty.timing)
	if not unknown.is_empty():
		Log.error("run", "неизвестные поля Timing в сложности: %s" % [unknown])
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
		_music.volume_db = music_volume_db
		_music.play()


## loop — фоновый луп; трек, по которому идут часы Ритма, не зацикливается: позиция
## прыгнула бы в начало, и часы вместе с ней.
func _music_stream(loop: bool = true) -> AudioStream:
	var path := _music_path()
	if path == "":
		return null
	var stream: AudioStream = load(path)
	if "loop" in stream:
		stream.set("loop", loop)
	return stream


func _music_path() -> String:
	return Assets.audio(chart.minigame, "background", chart.music) if chart.music != "" else ""


## Игра «по музыке»: сетка долей — из описания трека (Chart.use_music_grid), подсказки
## чарта стоят на её долях. Нет трека — остаётся темп чарта.
func _apply_music_grid() -> void:
	var path := _music_path()
	if path == "":
		return
	var error := chart.use_music_grid(Assets.meta(path))
	if error != "":
		Log.error("audio", "%s: %s — подсказки идут по темпу чарта" % [Assets.meta_path(path).get_file(), error])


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
	Log.debug("cue", "#%d анонс (%s): ответ в t=%.3f, призыв с t=%.3f" % [index, _cue_label(chart.cues[index]), response_moment(index), call_start(index)])
	_on_cue_announced(index, chart.cues[index])


func _on_sequencer_prompted(index: int) -> void:
	var cue := chart.cues[index]
	var judge := sequencer.judge(index)
	if judge != null:
		var kind := &"trap" if cue.gesture == Cue.Gesture.NONE else &"press"
		_trace_window(index, kind, cue.channel, judge.input_window(), judge.perfect_window(), judge.target)
		var window := judge.input_window()
		Log.debug("cue", "#%d окно t=%.3f…%.3f, доля t=%.3f" % [index, window.x, window.y, judge.target])
	_on_cue_prompted(index, cue)
	# Жест, начатый раньше и всё ещё зажатый, не засчитается: нужен новый.
	if cue.channel >= 0 and EmgInput.recognizer.is_active(cue.channel):
		_on_cue_event(index, cue, &"held_before_prompt", {})


func _on_emg_onset(ch: int, t_usec: int, clean: bool, selectivity: float) -> void:
	if is_paused():
		return
	if is_running():
		TimelineTrace.add_input(t_usec / 1e6, ch, true)
		assist.on_onset(ch)
		sequencer.on_onset(ch, _to_timeline(t_usec), clean, selectivity)
	_on_onset(ch, clean)


func _on_emg_release(ch: int, t_usec: int, duration_usec: int, peak: float) -> void:
	if is_paused():
		return
	if is_running():
		TimelineTrace.add_input(t_usec / 1e6, ch, false)
		sequencer.on_release(ch, _to_timeline(t_usec), duration_usec / 1e6, peak)
	_on_release(ch)


func _on_emg_frame(t_usec: int, levels: PackedFloat32Array) -> void:
	if is_paused():
		return
	if is_running():
		assist.feed(levels, _open_channels())
		sequencer.on_levels(_to_timeline(t_usec), levels)
	_on_levels(levels)


## Проблемы сигнала за прохождение — в итог, для специалиста (ГДД 3.5).
func _on_quality_changed(ch: int, status: SignalQuality.Status, problem: StringName) -> void:
	if not is_running():
		return
	sequencer.run.signal_events.append({
		"t": now(), "channel": "both" if ch < 0 else Emg.channel_label(ch),
		"status": ["ok", "warn", "bad"][status], "problem": str(problem),
	})


func _on_assisted(ch: int, threshold: float) -> void:
	if not is_running():
		return
	EmgInput.recognizer.set_on_threshold(ch, threshold)
	var dips := timing.dip_levels
	dips[ch] = threshold
	timing.dip_levels = dips
	sequencer.run.assists.append({"t": now(), "channel": ch, "threshold": threshold})
	Log.info("run", "страховка: порог канала %s снижен до %.2f" % [Emg.channel_label(ch), threshold])
	_on_assist(ch)


func _on_sequencer_finished(run: RunResult) -> void:
	run.started_unix = _run_started_unix
	run.duration_s = (Time.get_ticks_usec() - _run_started_usec) / 1e6
	Log.info("run", "%s · %s: %s, счёт %d%% (Отлично %d · Хорошо %d · Мимо %d), лишних жестов %d, отменено %d, %.1f с" % [
		chart.minigame, Tempo.mode_key(tempo_mode), RunResult.rating_label(run.rating()), roundi(run.score() * 100.0),
		run.count(CueResult.Grade.PERFECT), run.count(CueResult.Grade.GOOD), run.count(CueResult.Grade.MISS),
		run.false_activations, run.skipped, run.duration_s,
	])
	var offset := run.median_metric("offset_s")
	if not is_nan(offset):
		Log.debug("run", "смещение начала жеста от доли: медиана %+.3f с" % offset)
	_on_run_finished(run)
	_outro = _start_outro()
	if not _outro:
		conductor.stop()
		_music.stop()
	run_finished.emit(run)


# --- Отладочный таймлайн и журнал ---

func _trace_cue_event(index: int, event_name: StringName, data: Dictionary) -> void:
	var cue := chart.cues[index]
	match event_name:
		&"hold_started":
			TimelineTrace.close_window(index, &"press", _trace_time(float(data.t)))
			var hold := sequencer.judge(index) as HoldJudge
			if hold != null:
				_trace_window(index, &"release", cue.channel, hold.release_window(), hold.release_perfect_window(), hold.release_at(), hold.over_hold_at())
		&"attempt_failed":
			# Ожидание: попытка не удалась — окно отпускания закрыто промахом, ждём новое начало.
			TimelineTrace.resolve(index, CueResult.Grade.MISS, TimelineTrace.now(), &"release")
			var judge := sequencer.judge(index)
			if judge != null:
				_trace_window(index, &"press", cue.channel, Vector2(now(), INF), Vector2(now(), INF), now())
	Log.debug("cue", "#%d %s %s" % [index, event_name, _describe(data)])


func _trace_cue_resolved(index: int, result: CueResult) -> void:
	TimelineTrace.resolve(index, result.grade, TimelineTrace.now())
	var error := "" if result.error == &"" else " (%s)" % CueResult.error_label(result.error)
	Log.debug("cue", "#%d итог: %s%s · %s" % [index, CueResult.grade_label(result.grade), error, _describe(result.metrics)])


func _trace_cue_skipped(index: int) -> void:
	Log.debug("cue", "#%d отменена" % index)


func _trace_stray_onset(ch: int, t: float, clean: bool, offset: float) -> void:
	TimelineTrace.mark_stray(ch, offset)
	var near := "" if is_nan(offset) else ": %s доли" % CueResult.offset_label(offset).to_lower()
	Log.debug("cue", "%s мимо окна в t=%.3f%s%s" % [Emg.channel_label(ch), t, near, "" if clean else " (наводка)"])


func _trace_window(index: int, kind: StringName, ch: int, window: Vector2, perfect: Vector2, target: float, limit: float = NAN) -> void:
	TimelineTrace.add_window(index, kind, ch, _trace_time(window.x), _trace_time(window.y),
		_trace_time(perfect.x), _trace_time(perfect.y), _trace_time(target), _trace_time(limit))


## Время таймлайна → ось отладочного таймлайна; INF и NAN остаются как есть.
func _trace_time(t: float) -> float:
	return t if is_inf(t) or is_nan(t) else ticks_at(t)


static func _cue_label(cue: Cue) -> String:
	var gesture: String = Cue.GESTURES.find_key(cue.gesture)
	return gesture if cue.channel < 0 else "%s %s" % [gesture, Emg.channel_label(cue.channel)]


static func _describe(data: Dictionary) -> String:
	var parts := PackedStringArray()
	for key: Variant in data:
		var value: Variant = data[key]
		parts.append("%s=%s" % [key, "%.3f" % value if value is float else str(value)])
	return " ".join(parts)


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


## Отменённая подсказка дошла до своего анонса.
func _on_cue_skipped(_index: int, _cue: Cue) -> void:
	pass


## События судьи: hold_started, release_now, dip, attempt_failed, hint; и от основы —
## held_before_prompt: подсказка открылась, а жест её канала зажат с прошлого раза.
func _on_cue_event(_index: int, _cue: Cue, _event_name: StringName, _data: Dictionary) -> void:
	pass


func _on_cue_resolved(_index: int, _cue: Cue, _result: CueResult) -> void:
	pass


## Жест вне подсказок: фальстарт или срабатывание в покое. Ранний ли он —
## cue_is_coming(). offset — в Ритме смещение от доли подсказки, мимо окна которой он
## пришёл (CueResult.offset_label); NAN — жест ни к какой подсказке не относится.
func _on_stray_onset(_ch: int, _clean: bool, _offset: float) -> void:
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


## Сцена после последней подсказки (персонаж уходит). true — она идёт: прохождение уже
## записано, а итог покажется, когда игра вызовет finish_outro(); музыка играет до тех пор.
func _start_outro() -> bool:
	return false
