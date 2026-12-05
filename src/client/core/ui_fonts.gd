class_name UiFonts
extends RefCounted


const SYMBOLS_PATH := "res://assets/fonts/NotoSansSymbols2-Regular.ttf"


static func configure() -> void:
	# В Web нет системного fallback для стрелок и геометрических символов.
	var symbols: FontFile = load(SYMBOLS_PATH)
	if symbols == null:
		return
	var fallbacks := ThemeDB.fallback_font.fallbacks.duplicate()
	if not fallbacks.has(symbols):
		fallbacks.append(symbols)
	ThemeDB.fallback_font.fallbacks = fallbacks
