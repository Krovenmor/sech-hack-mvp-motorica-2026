extends TestCase

const SPB := 0.6


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_timing_from_json_next_to_audio() -> void:
	var dir := temp_dir()
	_write(dir.path_join("meow.json"), '{"timing": 1.76}')
	var audio := dir.path_join("meow.mp3")
	assert_eq(Assets.meta_path(audio), dir.path_join("meow.json"), "описание — рядом, с тем же именем")
	assert_near(CallPhrase.timing_for(audio), 1.76, 1e-6)


func test_recorded_phrase_lands_timing_on_answer() -> void:
	var phrase := CallPhrase.recorded(null, 1.76)
	assert_true(phrase.is_recorded())
	assert_near(phrase.lead(), 1.76, 1e-6, "столько призыв звучит до жеста")
	assert_near(phrase.start_offset(Tempo.Mode.RHYTHM), -1.76, 1e-6, "Ритм: timing ложится на долю ответа")
	assert_near(phrase.start_offset(Tempo.Mode.WAIT), 0.0, 1e-6, "Ожидание: с открытия подсказки")


func test_synthesized_syllable_repeats_on_beats() -> void:
	var phrase := CallPhrase.repeated(Tones.call_syllable(0))
	assert_true(not phrase.is_recorded())
	assert_eq(phrase.lead(), 0.0, "заглушка не удлиняет анонс")
	var rhythm := phrase.beats(Tempo.Mode.RHYTHM, SPB, 2.0)
	assert_eq(rhythm.size(), 2)
	assert_near(rhythm[0], -2 * SPB, 0.0001)
	assert_near(rhythm[1], -SPB, 0.0001)
	var wait := phrase.beats(Tempo.Mode.WAIT, SPB, 2.0)
	assert_near(wait[0], 0.0, 0.0001)
	assert_near(wait[1], SPB, 0.0001)


func test_call_lead_is_longest_recorded_phrase() -> void:
	var bank := SoundBank.new()
	bank.add_call(&"synth", "", Tones.call_syllable(0))
	assert_eq(bank.call_lead(), 0.0)
