@tool
class_name Crossroad
extends Node2D
## Перекрёсток для машин PathDriver: круг radius вокруг узла. Машины с разных путей проезжают
## его по очереди: пока внутри машины одной дороги, остальные ждут у края круга. Машины одной
## дороги въезжают следом друг за другом, но если с другой дороги кто-то ждёт, новые не
## въезжают — очередь переходит к ждущим. Круг виден только в редакторе.
## Как поставить: узел Crossroad в сцену карты, центр — на пересечение дорог, radius — чтобы
## круг накрыл само пересечение. Машины найдут его сами.

const GROUP := &"crossroads"

@export var radius := 60.0:
	set(value):
		radius = value
		queue_redraw()

## машина → её дорога (Path2D): въехали или им уже разрешили въехать.
var _inside: Dictionary = {}
## машина → {road, ticket}: ждут у края; ticket — номер в очереди.
var _waiting: Dictionary = {}
var _ticket := 0


func _ready() -> void:
	add_to_group(GROUP)


## Можно ли машине car с дороги road въехать. Если нельзя — она встаёт в очередь.
## force — машина уже внутри круга (выехала из начала пути на перекрёсток): пускаем без очереди.
func request(car: Node, road: Node, force: bool = false) -> bool:
	if _inside.has(car):
		return true
	_drop_stale()
	var other_inside := _inside.values().any(func(other: Node) -> bool: return other != road)
	var first := _first_waiting_road()
	if force or (not other_inside and (first == null or first == road)):
		_inside[car] = road
		_waiting.erase(car)
		return true
	if not _waiting.has(car):
		_ticket += 1
		_waiting[car] = {"road": road, "ticket": _ticket}
	return false


## Машина проехала перекрёсток или передумала въезжать.
func leave(car: Node) -> void:
	_inside.erase(car)
	_waiting.erase(car)


## Радиус в координатах карты.
func global_radius() -> float:
	return radius * absf(global_scale.x)


func _first_waiting_road() -> Node:
	var first: Dictionary = {}
	for entry: Dictionary in _waiting.values():
		if first.is_empty() or entry.ticket < first.ticket:
			first = entry
	return first.get("road")


func _drop_stale() -> void:
	for car in _inside.keys():
		if not is_instance_valid(car):
			_inside.erase(car)
	for car in _waiting.keys():
		if not is_instance_valid(car):
			_waiting.erase(car)


func _draw() -> void:
	if Engine.is_editor_hint():
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(1.0, 0.75, 0.2, 0.9), 2.0)
		draw_line(Vector2(-8, 0), Vector2(8, 0), Color(1.0, 0.75, 0.2, 0.9), 2.0)
		draw_line(Vector2(0, -8), Vector2(0, 8), Color(1.0, 0.75, 0.2, 0.9), 2.0)
