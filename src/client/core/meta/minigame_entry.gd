class_name MinigameEntry
extends RefCounted
## Запись каталога мини-игр (data/minigames.json).

var id := ""
var title := ""
var scene_path := ""
var curve_path := ""
var reviews_path := ""
## Чарт, если кривая сложности не выбрала другой.
var default_chart := ""
