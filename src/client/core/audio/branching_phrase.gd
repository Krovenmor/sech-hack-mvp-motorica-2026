class_name BranchingPhrase
extends RefCounted
## Two sample-aligned recordings share exactly the same start. Switching their
## gains before the seam selects the ending without restarting/seeking any sound.

const MISS := 0
const HIT := 1
const SILENT_DB := -80.0

var _miss: AudioStreamWAV
var _hit: AudioStreamWAV


func _init(start: AudioStream, hit: AudioStream, miss: AudioStream) -> void:
	var rate := roundi(AudioServer.get_mix_rate())
	var prefix := _pcm(start, rate)
	_miss = _joined(prefix, _pcm(miss, rate), rate)
	_hit = _joined(prefix, _pcm(hit, rate), rate)


func create_stream() -> AudioStreamSynchronized:
	var stream := AudioStreamSynchronized.new()
	stream.stream_count = 2
	stream.set_sync_stream(MISS, _miss)
	stream.set_sync_stream(HIT, _hit)
	stream.set_sync_stream_volume(MISS, 0.0)
	stream.set_sync_stream_volume(HIT, SILENT_DB)
	return stream


static func choose_hit(stream: AudioStreamSynchronized) -> void:
	stream.set_sync_stream_volume(MISS, SILENT_DB)
	stream.set_sync_stream_volume(HIT, 0.0)


static func _pcm(source: AudioStream, rate: int) -> PackedByteArray:
	# Decode once when the scene loads, never on a gameplay frame at the seam.
	var playback := source.instantiate_playback()
	playback.start()
	var samples := playback.mix_audio(1.0, roundi(source.get_length() * rate))
	playback.stop()
	var data := PackedByteArray()
	data.resize(samples.size() * 4)
	for i in samples.size():
		data.encode_s16(i * 4, roundi(clampf(samples[i].x, -1.0, 1.0) * 32767.0))
		data.encode_s16(i * 4 + 2, roundi(clampf(samples[i].y, -1.0, 1.0) * 32767.0))
	return data


static func _joined(prefix: PackedByteArray, ending: PackedByteArray, rate: int) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = true
	var data := prefix.duplicate()
	data.append_array(ending)
	stream.data = data
	return stream
