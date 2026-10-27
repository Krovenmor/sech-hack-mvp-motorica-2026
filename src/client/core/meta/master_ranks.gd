class_name MasterRanks
extends RefCounted
## Разряды мастера (ГДД 8): опыт за прохождения и повторения, а не за очки — растёт от
## регулярности, а не от точности, и в плохой день тоже. Первая игра дня даёт прибавку —
## повод вернуться завтра.

const NAMES := ["Стажёр", "Подмастерье", "Мастер", "Золотые руки", "Легенда Бюро"]
## С какого опыта начинается разряд. Тренировка дня — 4–5 прохождений, ~130 опыта: Подмастерье —
## в первый день, Мастер — за неделю, дальше — недели регулярных тренировок.
const FROM := [0, 100, 500, 1500, 4000]
const RUN_XP := 10
## За каждое сделанное повторение жеста — и удачное, и нет.
const REPETITION_XP := 1
const FIRST_OF_DAY_XP := 20


static func rank_of(xp: int) -> int:
	var rank := 0
	for i in FROM.size():
		if xp >= FROM[i]:
			rank = i
	return rank


static func name_of(xp: int) -> String:
	return NAMES[rank_of(xp)]


## Опыт за прохождение: за само прохождение, за каждое повторение (подсказки без пропущенных),
## за первую игру дня.
static func xp_for(run: RunResult, first_of_day: bool) -> int:
	var repetitions := maxi(0, run.entries.size() - run.skipped)
	return RUN_XP + REPETITION_XP * repetitions + (FIRST_OF_DAY_XP if first_of_day else 0)


## «Подмастерье · 140 / 500 опыта»; у последнего разряда — просто опыт.
static func progress_text(xp: int) -> String:
	var rank := rank_of(xp)
	if rank == NAMES.size() - 1:
		return "%s · %d опыта" % [NAMES[rank], xp]
	return "%s · %d / %d опыта" % [NAMES[rank], xp, FROM[rank + 1]]


## Доля пути от начала разряда до следующего, 0…1; у последнего разряда — 1.
static func rank_share(xp: int) -> float:
	var rank := rank_of(xp)
	if rank == NAMES.size() - 1:
		return 1.0
	return float(xp - FROM[rank]) / float(FROM[rank + 1] - FROM[rank])


## Строки итогов: «+32 опыта · Стажёр · 64 / 100 опыта» и, если разряд сменился, — новый.
static func award_lines(before: int, after: int) -> PackedStringArray:
	var lines := PackedStringArray(["+%d опыта · %s" % [after - before, progress_text(after)]])
	if rank_of(after) > rank_of(before):
		lines.append("Новый разряд: %s!" % name_of(after))
	return lines
