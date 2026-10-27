class_name RunSummary
extends RefCounted
## Итоги прохождения простыми словами (ГДД 4.6, 5.4) — для экрана итогов.

## Насколько метрика должна улучшиться, чтобы сказать «лучше»: меньше — это шум.
const HOLD_BETTER_S := 0.2
const REACTION_BETTER_S := 0.1
const OFFSET_BETTER_S := 0.01
## Строк сравнения на экране итогов — чтобы панель помещалась на экран.
const MAX_COMPARE := 3


static func metric_lines(run: RunResult) -> PackedStringArray:
	var lines := PackedStringArray()
	var hits := run.count(CueResult.Grade.PERFECT) + run.count(CueResult.Grade.GOOD)
	lines.append("Получилось: %d из %d" % [hits, run.entries.size()])
	if run.mode == Tempo.Mode.RHYTHM:
		var offset := run.median_metric("offset_s", true)
		if not is_nan(offset):
			lines.append("Точность: ±%d мс" % roundi(offset * 1000.0))
	else:
		var reaction := run.median_metric("reaction_s")
		if not is_nan(reaction):
			lines.append("Реакция: %s с" % decimal(reaction))
	var hold := run.median_metric("hold_s")
	if not is_nan(hold):
		lines.append("Удержание: %s с" % decimal(hold))
	if run.false_activations > 0:
		lines.append("Лишних движений: %d" % run.false_activations)
	else:
		lines.append("Лишних движений не было")
	if run.skipped > 0:
		lines.append("Пропущено подсказок: %d" % run.skipped)
	if not run.assists.is_empty():
		var n := run.assists.size()
		lines.append("Игра снижала порог: %d %s" % [n, plural(n, "раз", "раза", "раз")])
	return lines


## [{skill, before, after}] → «Удержание: уровень 3 → 4 ▲».
static func change_lines(changes: Array) -> PackedStringArray:
	var lines := PackedStringArray()
	for change: Dictionary in changes:
		var label := Skills.label(change.skill)
		var before := int(change.before)
		var after := int(change.after)
		if after > before:
			lines.append("%s: уровень %d → %d ▲" % [label, before, after])
		elif after < before:
			lines.append("%s: уровень %d → %d ▼" % [label, before, after])
		else:
			lines.append("%s: уровень %d, без изменений" % [label, after])
	return lines


## Сравнение с прошлым прохождением этой игры в том же режиме (ГДД 4.6, 8 «личные
## рекорды») словами про тело: что стало лучше — держишь дольше, отвечаешь быстрее, точнее
## в такт, меньше лишних движений. previous — запись Progress.last_run; пусто — первый раз.
## Хуже не перечисляем: без драмы, одной мягкой строкой. Не больше MAX_COMPARE строк.
## Сравниваем только то, что есть в прошлой записи: в старых — лишь счёт.
static func compare_lines(run: RunResult, previous: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	if previous.is_empty():
		return lines
	var hits := run.count(CueResult.Grade.PERFECT) + run.count(CueResult.Grade.GOOD)
	var cues := run.entries.size()
	if previous.has("hits") and int(previous.get("cues", 0)) > 0 and cues > 0 \
			and float(hits) / cues - float(previous.hits) / float(previous.cues) >= 0.1:
		lines.append("Получается чаще: %d из %d, а было %d из %d" % [hits, cues, int(previous.hits), int(previous.cues)])
	var hold := run.median_metric("hold_s")
	if previous.has("hold_s") and not is_nan(hold) and hold - float(previous.hold_s) >= HOLD_BETTER_S:
		lines.append("Держишь дольше: %s → %s с" % [decimal(float(previous.hold_s)), decimal(hold)])
	var reaction := run.median_metric("reaction_s")
	if previous.has("reaction_s") and not is_nan(reaction) and float(previous.reaction_s) - reaction >= REACTION_BETTER_S:
		lines.append("Отвечаешь быстрее: %s → %s с" % [decimal(float(previous.reaction_s)), decimal(reaction)])
	var offset := run.median_metric("offset_s", true)
	if previous.has("offset_s") and not is_nan(offset) and float(previous.offset_s) - offset >= OFFSET_BETTER_S:
		lines.append("Точнее в такт: ±%d → ±%d мс" % [roundi(float(previous.offset_s) * 1000.0), roundi(offset * 1000.0)])
	if run.false_activations < int(previous.get("false_activations", 0)):
		lines.append("Меньше лишних движений: %d → %d" % [int(previous.false_activations), run.false_activations])
	if lines.is_empty():
		var delta := run.score() - float(previous.get("score", 0.0))
		lines.append("Ровно, как в прошлый раз" if delta > -0.15 else "Сегодня тяжелее, чем в прошлый раз, — так бывает")
	return lines.slice(0, MAX_COMPARE)


static func decimal(value: float) -> String:
	return ("%.1f" % value).replace(".", ",")


static func plural(n: int, one: String, few: String, many: String) -> String:
	var tens := n % 100
	if tens >= 11 and tens <= 14:
		return many
	match n % 10:
		1:
			return one
		2, 3, 4:
			return few
	return many
