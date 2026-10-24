class_name TestCase
extends RefCounted
## База для тестов: методы test_* находит и запускает tests/run_tests.gd.
## Имя файла не начинается с test_, поэтому раннер не принимает его за тест.

var failures: Array[String] = []
var assertions := 0

var _temp_dirs: Array[String] = []


## Пустая папка в user:// для теста; раннер удаляет её после теста.
func temp_dir() -> String:
	var path := "user://tests/%d_%d" % [Time.get_ticks_usec(), randi()]
	DirAccess.make_dir_recursive_absolute(path)
	_temp_dirs.append(path)
	return path


func cleanup() -> void:
	for path in _temp_dirs:
		LocalStore.remove_dir(path)


func assert_true(condition: bool, message: String = "ожидалось true") -> void:
	assertions += 1
	if not condition:
		failures.append(message)


func assert_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	var equal := false
	if _is_number(actual) and _is_number(expected):
		equal = is_equal_approx(float(actual), float(expected))
	elif typeof(actual) == typeof(expected):
		equal = actual == expected
	assert_true(equal, "%sожидалось %s, получено %s" % [_prefix(message), var_to_str(expected), var_to_str(actual)])


## Поэлементное сравнение массивов (типизированные и обычные — одинаково).
func assert_items(actual: Array, expected: Array, message: String = "") -> void:
	var equal := actual.size() == expected.size()
	for i in mini(actual.size(), expected.size()):
		equal = equal and typeof(actual[i]) == typeof(expected[i]) and actual[i] == expected[i]
	assert_true(equal, "%sожидалось %s, получено %s" % [_prefix(message), expected, actual])


func assert_near(actual: float, expected: float, tolerance: float, message: String = "") -> void:
	assert_true(absf(actual - expected) <= tolerance,
		"%sожидалось %.4f ± %.4f, получено %.4f" % [_prefix(message), expected, tolerance, actual])


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT


static func _prefix(message: String) -> String:
	return message + ": " if message != "" else ""
