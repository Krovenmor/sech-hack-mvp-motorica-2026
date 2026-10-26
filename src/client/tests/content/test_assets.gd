extends TestCase


func test_visual_path() -> void:
	assert_eq(Assets.visual("cat_hugging", "cat/cat_sprite_frames.tres"), "res://assets/visuals/cat_hugging/cat/cat_sprite_frames.tres")


func test_missing_audio_is_empty_and_falls_back() -> void:
	assert_eq(Assets.audio("no_such_game", "cues", "nothing"), "", "нет файла — пустой путь")
	var bank := SoundBank.new()
	var fallback := Tones.blip(440.0)
	bank.add_call(&"x", Assets.audio("no_such_game", "cues", "nothing"), fallback)
	assert_true(bank.get_stream(&"x") == fallback, "без файла — заглушка")
	assert_true(not bank.is_asset(&"x"))
	assert_true(not bank.call_phrase(&"x").is_recorded(), "заглушка повторяется по долям")
