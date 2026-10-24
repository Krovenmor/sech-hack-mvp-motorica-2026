class_name Emg
extends RefCounted
## Общие константы ЭМГ-ввода.

## Канал A — «Сжать», датчик закрытия кисти.
const A := 0
## Канал B — «Разжать», датчик открытия кисти.
const B := 1
const CHANNEL_COUNT := 2


static func other(ch: int) -> int:
	return B if ch == A else A


static func channel_label(ch: int) -> String:
	return "A" if ch == A else "B"


## «A» / «B» → индекс канала, -1 если строка не распознана.
static func parse_channel(text: String) -> int:
	match text.to_upper():
		"A":
			return A
		"B":
			return B
	return -1
