extends SceneTree
## Юнит-тесты без окна: make test
## (godot --headless --path src -s res://tests/run_tests.gd).
## Находит tests/**/test_*.gd, выполняет методы test_* и выходит с кодом 1 при падениях.

const ROOT := "res://tests"


func _initialize() -> void:
	var total := 0
	var failed := 0
	for path in _find_tests(ROOT):
		var script := load(path) as GDScript
		if script == null or not script.can_instantiate():
			print("✗ %s: скрипт не загрузился" % path)
			failed += 1
			continue
		for method in script.get_script_method_list():
			var method_name: String = method.name
			if not method_name.begins_with("test_"):
				continue
			total += 1
			var test: TestCase = script.new()
			test.call(method_name)
			test.cleanup()
			if test.assertions == 0:
				test.failures.append("ни одной проверки — тест упал до первой проверки?")
			if test.failures.is_empty():
				continue
			failed += 1
			print("✗ %s :: %s" % [path.trim_prefix(ROOT + "/"), method_name])
			for failure in test.failures:
				print("    " + failure)
	print("%d тестов, упало %d" % [total, failed])
	quit(1 if failed > 0 else 0)


func _find_tests(dir_path: String) -> Array[String]:
	var found: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return found
	for sub in dir.get_directories():
		found.append_array(_find_tests(dir_path.path_join(sub)))
	for file in dir.get_files():
		if file.begins_with("test_") and file.ends_with(".gd"):
			found.append(dir_path.path_join(file))
	found.sort()
	return found
