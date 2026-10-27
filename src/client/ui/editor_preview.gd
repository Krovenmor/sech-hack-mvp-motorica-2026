@tool
extends Node2D
## Арт экрана под сценой интерфейса — только в редакторе, чтобы расставлять кнопки и панели
## поверх него. Арт не сохраняется в сцену интерфейса, а в игре узел сразу удаляется: арт
## грузит сам экран (и без ассетов экран тоже работает).

@export_file("*.tscn") var scene := ""


func _ready() -> void:
	if not Engine.is_editor_hint():
		queue_free()
		return
	if scene != "" and ResourceLoader.exists(scene):
		# Без owner: в редакторе виден, в файл сцены не попадает.
		add_child((load(scene) as PackedScene).instantiate())
