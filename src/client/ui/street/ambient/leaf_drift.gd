@tool
class_name LeafDrift
extends Node2D
## Листья над парком: появляются в прямоугольнике area вокруг узла, медленно планируют
## вниз и вбок, покачиваются, поворачиваются и тают. Поставить узел на парк и подогнать area.

@export var area := Vector2(360, 220)
## Листьев на экране одновременно, примерно.
@export var count := 9
@export var lifetime := 5.0
@export var wind := Vector2(14, 10)
@export var colors: PackedColorArray = PackedColorArray([Color("8cc152"), Color("a0d468"), Color("f6bb42"), Color("e9a03b")])

## {position, age, life, sway, spin, angle, color, size}
var _leaves: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	for i in count:
		_spawn(_rng.randf() * lifetime)


func _process(delta: float) -> void:
	for leaf: Dictionary in _leaves:
		leaf.age += delta
		leaf.position += (wind + Vector2(sin(leaf.age * 1.7 + leaf.sway) * 18.0, 0.0)) * delta
		leaf.angle += leaf.spin * delta
	var alive := _leaves.filter(func(leaf: Dictionary) -> bool: return leaf.age < leaf.life)
	for i in _leaves.size() - alive.size():
		alive.append(_new_leaf(0.0))
	_leaves.assign(alive)
	queue_redraw()


func _spawn(age: float) -> void:
	_leaves.append(_new_leaf(age))


func _new_leaf(age: float) -> Dictionary:
	var life := lifetime * _rng.randf_range(0.7, 1.2)
	var start := Vector2(_rng.randf_range(-area.x, area.x), _rng.randf_range(-area.y, area.y)) / 2.0
	return {
		"position": start + wind * age, "age": age, "life": life,
		"sway": _rng.randf() * TAU, "spin": _rng.randf_range(-2.0, 2.0), "angle": _rng.randf() * TAU,
		"color": colors[_rng.randi() % colors.size()], "size": _rng.randf_range(5.0, 8.0),
	}


func _draw() -> void:
	for leaf: Dictionary in _leaves:
		var k: float = leaf.age / leaf.life
		var fade := minf(1.0, k * 5.0) * minf(1.0, (1.0 - k) * 4.0)
		var color: Color = leaf.color
		color.a *= fade
		var size: float = leaf.size
		draw_set_transform(leaf.position, leaf.angle, Vector2.ONE)
		draw_colored_polygon(PackedVector2Array([Vector2(-size, 0), Vector2(0, -size * 0.45), Vector2(size, 0), Vector2(0, size * 0.45)]), color)
		draw_line(Vector2(-size, 0), Vector2(size, 0), Color(color.darkened(0.35), color.a), 1.0)
	draw_set_transform(Vector2.ZERO)
