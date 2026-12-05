extends TestCase


func test_web_audio_uses_stream() -> void:
	assert_eq(ProjectSettings.get_setting("audio/general/default_playback_type.web"), 0)


func test_viewport_keeps_aspect_ratio() -> void:
	assert_eq(ProjectSettings.get_setting("display/window/stretch/aspect"), "keep")


func test_ui_symbols_have_bundled_glyphs() -> void:
	UiFonts.configure()
	var symbols: Font = load(UiFonts.SYMBOLS_PATH)
	assert_true(symbols != null, "шрифт символов не загрузился")
	if symbols == null:
		return
	for code in [0x25CF, 0x25CB, 0x25B2, 0x25BC]:
		assert_true(symbols.has_char(code), "в шрифте нет %s" % String.chr(code))
		assert_true(ThemeDB.fallback_font.has_char(code), "fallback не находит %s" % String.chr(code))
