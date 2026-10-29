extends Node2D
## Часы-кот: стрелка шагает по акцентным долям Conductor (сетка трека).
## На полном обороте хвост отражается относительно своей точки опоры.

## Стрелка: крутится вокруг своей точки опоры (её задаёт offset спрайта).
@export var hand: Node2D
## Хвост: отражается на каждом полном обороте стрелки.
@export var tail: Node2D
## Сколько акцентных долей занимает полный оборот.
@export_range(1, 60, 1) var beats_per_turn := 12

var _start := 0.0
var _step := 0


func _ready() -> void:
	if hand != null:
		_start = hand.rotation
	var ancestor := get_parent()
	while ancestor != null:
		if ancestor is MiniGameBase:
			(ancestor as MiniGameBase).conductor.beat.connect(_on_beat)
			break
		ancestor = ancestor.get_parent()


func _on_beat(index: int) -> void:
	# Conductor отбивает и отсчёт до начала сетки трека.
	if index < 0 or hand == null or beats_per_turn <= 0:
		return
	_step = (_step + 1) % beats_per_turn
	if _step == 0:
		if tail != null:
			tail.scale.x = -tail.scale.x
	hand.rotation = _start + TAU * _step / beats_per_turn
