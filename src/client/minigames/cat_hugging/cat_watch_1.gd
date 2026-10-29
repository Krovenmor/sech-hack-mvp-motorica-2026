extends Node2D
## Часы-кот: стрелка идёт по кругу, и каждый раз, когда она делает полный оборот и снова встаёт
## на 12 (туда, где стояла при запуске), хвост перекидывается на другую сторону — отражается
## по горизонтали относительно своей точки опоры.

## Стрелка: крутится вокруг своей точки опоры (её задаёт offset спрайта).
@export var hand: Node2D
## Хвост: отражается на каждом полном обороте стрелки.
@export var tail: Node2D
## За сколько секунд стрелка проходит полный круг.
@export var turn_s := 6.0

var _start := 0.0
## Сколько стрелка прошла с последнего «12», радианы.
var _turned := 0.0


func _ready() -> void:
	if hand != null:
		_start = hand.rotation


func _process(delta: float) -> void:
	if hand == null or turn_s <= 0.0:
		return
	_turned += TAU * delta / turn_s
	if _turned >= TAU:
		_turned = fmod(_turned, TAU)
		if tail != null:
			tail.scale.x = -tail.scale.x
	hand.rotation = _start + _turned
