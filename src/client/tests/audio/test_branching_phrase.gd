extends TestCase


func _constant(value: float, seconds: float) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = roundi(AudioServer.get_mix_rate())
	var data := PackedByteArray()
	data.resize(roundi(seconds * stream.mix_rate) * 2)
	for sample in data.size() / 2:
		data.encode_s16(sample * 2, roundi(value * 32767.0))
	stream.data = data
	return stream


func _check_join(hit: bool, switch_at: float = 0.05) -> void:
	var rate := AudioServer.get_mix_rate()
	var phrase := BranchingPhrase.new(_constant(0.2, 0.1), _constant(0.5, 0.1), _constant(-0.5, 0.1))
	var stream := phrase.create_stream()
	var playback := stream.instantiate_playback()
	playback.start()
	var prefix := roundi(rate * switch_at)
	playback.mix_audio(1.0, prefix)
	if hit:
		BranchingPhrase.choose_hit(stream)
	var audio := playback.mix_audio(1.0, roundi(rate * 0.08))
	var seam := roundi(rate * 0.1) - prefix
	# Check real mixed samples on both sides: no silence, no overlap/crossfade.
	for i in range(seam - 12, seam - 2):
		assert_near(audio[i].x, 0.2, 0.002, "start continues up to the join")
	for i in range(seam + 8, seam + 18):
		assert_near(audio[i].x, 0.5 if hit else -0.5, 0.002, "ending starts without a gap")
	playback.stop()


func test_default_miss_joins_at_sample_boundary() -> void:
	_check_join(false)


func test_success_changes_only_the_ending() -> void:
	_check_join(true)


func test_success_eight_ms_before_the_seam() -> void:
	_check_join(true, 0.092)
