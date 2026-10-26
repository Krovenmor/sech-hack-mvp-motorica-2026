class_name RunSummary
extends RefCounted
## Итоги прохождения простыми словами (ГДД 4.6, 5.4) — для экрана итогов.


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
