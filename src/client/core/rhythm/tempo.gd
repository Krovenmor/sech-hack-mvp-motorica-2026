class_name Tempo
extends RefCounted
## Режимы темпа (ГДД 4.2). Мягкий ритм и Маэстро добавятся позже.

enum Mode { WAIT, RHYTHM }


static func mode_name(mode: Mode) -> String:
	return "Ожидание" if mode == Mode.WAIT else "Ритм"
