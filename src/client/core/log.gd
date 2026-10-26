class_name Log
extends RefCounted
## Журнал с уровнями DEBUG / INFO / ERROR. Строка: время с запуска, уровень, подсистема
## (app, emg, run, cue, audio, net), сообщение. Время прохождения в сообщениях — «t=».
## Пишется в консоль, из неё Godot сам ведёт файл user://logs/godot.log. ERROR уходит
## ещё и в push_error: в отладчике редактора он красный и со стеком.
## Уровень по умолчанию — INFO; DEBUG — `-- --log=debug` (make run LOG=debug) или F3
## в отладочном оверлее.

enum Level { DEBUG, INFO, ERROR }

const LEVEL_NAMES := ["DEBUG", "INFO", "ERROR"]
const RECENT_SIZE := 10

static var level: Level = _level_from_args()
## Последние записанные строки — их показывает отладочный оверлей.
static var recent: Array[String] = []


static func debug(tag: String, message: String) -> void:
	write(Level.DEBUG, tag, message)


static func info(tag: String, message: String) -> void:
	write(Level.INFO, tag, message)


static func error(tag: String, message: String) -> void:
	write(Level.ERROR, tag, message)


## Пишется ли уровень — чтобы не собирать дорогое сообщение зря.
static func enabled(value: Level) -> bool:
	return value >= level


static func write(value: Level, tag: String, message: String) -> void:
	if not enabled(value):
		return
	var line := format(value, tag, message, Time.get_ticks_msec() / 1000.0)
	recent.append(line)
	if recent.size() > RECENT_SIZE:
		recent.pop_front()
	if value == Level.ERROR:
		push_error("%s: %s" % [tag, message])
	else:
		print(line)


static func format(value: Level, tag: String, message: String, seconds: float) -> String:
	return "[%9.3f] %-5s %-5s %s" % [seconds, LEVEL_NAMES[value], tag, message]


static func parse_level(text: String, fallback: Level = Level.INFO) -> Level:
	var index := LEVEL_NAMES.find(text.to_upper())
	return index as Level if index >= 0 else fallback


static func _level_from_args() -> Level:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--log="):
			return parse_level(arg.trim_prefix("--log="))
	return Level.INFO
