class_name Conductor
extends Node
## Часы прохождения в Ритме: время в секундах и доли.
## Идут по системному таймеру со сдвигом на задержку вывода звука: игрок слышит
## призыв и метроном позже, чем игра их запустила. В играх «по музыке» часы
## дополнительно подстраиваются под позицию трека. Без трека могут отбивать метроном.

signal beat(index: int)

## Расхождение с позицией трека, после которого часы подстраиваются.
const RESYNC_THRESHOLD_S := 0.03
const BEATS_PER_BAR := 4

var bpm := 100.0
## Время доли 0 от начала трека, с.
var offset_s := 0.0
var metronome := false
var music_volume_db := 0.0

var _player: AudioStreamPlayer
var _click_player: AudioStreamPlayer
var _click: AudioStreamWAV
var _click_accent: AudioStreamWAV
var _start_usec := 0
var _latency_s := 0.0
var _running := false
var _last_beat := 0


func _ready() -> void:
	AudioBuses.ensure()
	_player = AudioStreamPlayer.new()
	_player.bus = AudioBuses.MUSIC
	add_child(_player)
	_click_player = AudioStreamPlayer.new()
	_click_player.bus = AudioBuses.SFX
	add_child(_click_player)
	_click = Tones.click(1000.0)
	_click_accent = Tones.click(1600.0)


func configure(p_bpm: float, p_offset_s: float = 0.0, stream: AudioStream = null) -> void:
	bpm = p_bpm
	offset_s = p_offset_s
	_player.stream = stream


func start() -> void:
	_latency_s = AudioServer.get_output_latency()
	_start_usec = Time.get_ticks_usec()
	_last_beat = floori(beat_at(time_now())) - 1
	_running = true
	if _player.stream != null:
		_player.volume_db = music_volume_db
		_player.play()


func stop() -> void:
	_running = false
	if _player != null:
		_player.stop()


func is_running() -> bool:
	return _running


## Пауза прохождения: трек замирает; при продолжении часы сдвигаются на её длительность,
## и время трека продолжается с того же места.
func set_paused(paused: bool, paused_usec: int = 0) -> void:
	if _player != null:
		_player.stream_paused = paused
	if not paused:
		_start_usec += paused_usec


func seconds_per_beat() -> float:
	return 60.0 / bpm


func time_now() -> float:
	return time_at_usec(Time.get_ticks_usec())


## Время трека в момент системного времени t_usec (метки кадров ЭМГ).
func time_at_usec(t_usec: int) -> float:
	return (t_usec - _start_usec) / 1e6 - _latency_s


## Обратное time_at_usec: системное время, когда трек дойдёт до t.
func usec_at(t: float) -> int:
	return _start_usec + roundi((t + _latency_s) * 1e6)


func beat_at(t: float) -> float:
	return (t - offset_s) / seconds_per_beat()


func _process(_delta: float) -> void:
	if not _running:
		return
	if _player.playing:
		_resync()
	var current := floori(beat_at(time_now()))
	while _last_beat < current:
		_last_beat += 1
		beat.emit(_last_beat)
		if metronome:
			_click_player.stream = _click_accent if posmod(_last_beat, BEATS_PER_BAR) == 0 else _click
			_click_player.play()


func _resync() -> void:
	var audio_t := _player.get_playback_position() + AudioServer.get_time_since_last_mix() - _latency_s
	var drift := audio_t - time_now()
	if absf(drift) > RESYNC_THRESHOLD_S:
		_start_usec -= roundi(drift * 1e6)
