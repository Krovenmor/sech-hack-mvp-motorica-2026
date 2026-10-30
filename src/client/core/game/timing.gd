class_name Timing
extends RefCounted
## Окна и паузы судейства. Стартовые значения из ГДД (3.4, 4.2, 5.4),
## подбираются на плейтестах. Здесь — значения по умолчанию (тестовая комната, тесты):
## у игр каталога окна Ритма задаёт кривая сложности data/curves/<игра>.json по уровням,
## это проверяет тест контента.

# --- Ритм ---
## Окна по смещению жеста от доли: раньше — до perfect / good, позже — до perfect_late /
## good_late. Поздняя сторона шире: на звук жмут чуть позже его начала (слышно гласную,
## а не тихое «м»), а ЭМГ ещё и разгоняется до порога (подобрано на плейтесте).
var perfect := 0.09
var good := 0.18
var perfect_late := 0.15
var good_late := 0.3
## Тап: дать распознавателю подтвердить начало внутри окна до решения «нет ввода».
var tap_confirmation_s := 0.0
## Отпускание удержания позже окна, но в этих пределах — ещё «Хорошо».
var late_release := 0.6

# --- Ожидание ---
## Пауза между анонсом подсказки и её открытием.
var announce_s := 0.6
## Пауза после подсказки перед следующей.
var rest_s := 0.8
var hint_after_s := 8.0
var max_attempts := 3
var trap_s := 1.5
## Отпустить удержание чуть раньше сигнала — не ошибка.
var wait_release_early := 0.15
## Реакция на сигнал «отпусти»: окна шире, чем у начала жеста, — после долгого
## удержания мышце нужно время расслабиться (подобрано на плейтесте).
var wait_release_perfect := 0.8
var wait_release_good := 1.6
## Сколько ещё ждать отпускания после окна, прежде чем засчитать «передержал».
var over_hold_grace := 1.5
var grade_attempt_s := 3.0

# --- Градация и удержание ---
## Сколько держать уровень в зоне, чтобы попадание засчиталось.
var grade_dwell := 0.4
## Ритм: время после начала жеста, чтобы довести уровень до зоны.
var grade_settle := 0.6
var grade_overshoot := 0.03
## Уровень канала, ниже которого удержание считается провалом. По порогу канала.
var dip_levels := PackedFloat32Array([0.2, 0.2])


## Ритм: смещение жеста от доли попадает в окно «Хорошо».
func in_good(offset: float) -> bool:
	return offset >= -good and offset <= good_late


func in_perfect(offset: float) -> bool:
	return offset >= -perfect and offset <= perfect_late


## Можно ли задать поле из кривой сложности: только числовые поля.
static func is_tunable(key: String) -> bool:
	var probe := Timing.new()
	var value: Variant = probe.get(key)
	return typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT


## Применяет перекрытия из кривой сложности. Возвращает ключи, которых нет.
func apply_overrides(overrides: Dictionary) -> Array[String]:
	var unknown: Array[String] = []
	for key: String in overrides:
		var current: Variant = get(key)
		if typeof(current) == TYPE_FLOAT:
			set(key, float(overrides[key]))
		elif typeof(current) == TYPE_INT:
			set(key, roundi(float(overrides[key])))
		else:
			unknown.append(key)
	return unknown
