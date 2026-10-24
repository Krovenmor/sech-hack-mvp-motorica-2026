class_name Skills
extends RefCounted
## Навыки мышечного контроля (ГДД 4.1).

const LABELS := {
	"activation": "Активация",
	"isolation": "Изоляция",
	"grading": "Градация",
	"hold": "Удержание",
	"relax": "Покой и сдержанность",
	"speed": "Скорость",
	"switching": "Переключение",
	"timing": "Тайминг",
}


static func is_known(id: String) -> bool:
	return LABELS.has(id)


static func label(id: String) -> String:
	return LABELS.get(id, id)
