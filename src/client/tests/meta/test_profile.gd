extends TestCase


func test_uuid_is_v4() -> void:
	var regex := RegEx.create_from_string("^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$")
	var first := PlayerProfile.new_uuid()
	assert_true(regex.search(first) != null, "формат UUID v4: %s" % first)
	assert_true(first != PlayerProfile.new_uuid(), "UUID не повторяются")


func test_profile_round_trip() -> void:
	var profile := PlayerProfile.create(42)
	profile.side = "left"
	profile.settings = {"text_scale": 1.5}
	var restored := PlayerProfile.from_dict(JSON.parse_string(JSON.stringify(profile.to_dict())))
	assert_eq(restored.id, profile.id)
	assert_eq(restored.side, "left")
	assert_eq(restored.created_unix, 42)
	assert_eq(restored.settings.get("text_scale"), 1.5)


func test_stage_decides_calibration_before_play() -> void:
	var profile := PlayerProfile.create(0)
	assert_true(profile.is_novice() and profile.calibrates_before_play(), "стадию не указали — новичок")
	profile.stage = "experienced"
	assert_true(not profile.calibrates_before_play(), "опытному — нет")
	profile.settings["calibrate_before_play"] = true
	assert_true(profile.calibrates_before_play(), "настройка сильнее стадии")
	var restored := PlayerProfile.from_dict(JSON.parse_string(JSON.stringify(profile.to_dict())))
	assert_eq(restored.stage, "experienced")
	assert_eq(PlayerProfile.from_dict({"stage": "chosen_one"}).stage, "learning", "неизвестная стадия — по умолчанию")
