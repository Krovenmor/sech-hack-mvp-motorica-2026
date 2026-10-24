class_name Tempo
extends RefCounted
## Режимы темпа (ГДД 4.2). Мягкий ритм и Маэстро добавятся позже.

enum Mode { WAIT, RHYTHM }

const KEYS := ["wait", "rhythm"]


static func mode_name(mode: Mode) -> String:
	return "Ожидание" if mode == Mode.WAIT else "Ритм"


## Ключ режима для данных и сервера.
static func mode_key(mode: Mode) -> String:
	return KEYS[mode]


static func other(mode: Mode) -> Mode:
	return Mode.RHYTHM if mode == Mode.WAIT else Mode.WAIT
