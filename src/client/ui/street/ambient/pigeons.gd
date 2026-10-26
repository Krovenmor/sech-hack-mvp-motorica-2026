@tool
class_name Pigeons
extends Node2D
## Голуби на площади: клюют и переступают в овале spread вокруг узла, иногда вся стайка
## вспархивает и садится в другом месте. Поставить узел на площадь и подогнать spread.

@export var count := 5
## Полуоси овала, где гуляют голуби, пиксели.
@export var spread := Vector2(90, 36)
## Между взлётами стайки, секунды.
@export var flutter_min := 7.0
@export var flutter_max := 15.0
@export var body_color := Color(0.62, 0.64, 0.7)
@export var head_color := Color(0.42, 0.44, 0.52)

const FLY_S := 1.1
const FLY_HEIGHT := 46.0

## {at, from, to, fly, peck_phase, facing}
var _birds: Array[Dictionary] = []
var _flutter_in := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	for i in count:
		var spot := _random_spot()
		_birds.append({"at": spot, "from": spot, "to": spot, "fly": 1.0, "peck_phase": _rng.randf() * TAU, "facing": 1.0 if _rng.randf() < 0.5 else -1.0})
	_flutter_in = _rng.randf_range(flutter_min, flutter_max)


func _process(delta: float) -> void:
	_flutter_in -= delta
	if _flutter_in <= 0.0:
		_flutter_in = _rng.randf_range(flutter_min, flutter_max)
		for bird: Dictionary in _birds:
			_take_off(bird, _random_spot())
	for bird: Dictionary in _birds:
		if bird.fly < 1.0:
			bird.fly = minf(1.0, bird.fly + delta / FLY_S)
			bird.at = (bird.from as Vector2).lerp(bird.to, bird.fly)
		else:
			bird.peck_phase += delta * _rng.randf_range(2.0, 4.0)
			# Изредка переступает на шаг в сторону.
			if _rng.randf() < delta * 0.25:
				_take_off(bird, bird.at + Vector2(_rng.randf_range(-14.0, 14.0), _rng.randf_range(-5.0, 5.0)), true)
	queue_redraw()


func _take_off(bird: Dictionary, target: Vector2, step: bool = false) -> void:
	bird.from = bird.at
	bird.to = target
	bird.fly = 0.6 if step else 0.0
	bird.facing = signf(target.x - bird.at.x) if absf(target.x - bird.at.x) > 0.5 else bird.facing


func _random_spot() -> Vector2:
	var angle := _rng.randf() * TAU
	var radius := sqrt(_rng.randf())
	return Vector2(cos(angle) * spread.x, sin(angle) * spread.y) * radius


func _draw() -> void:
	for bird: Dictionary in _birds:
		var flying: bool = bird.fly < 0.6
		var lift := sin(PI * minf(1.0, bird.fly / 0.6)) * FLY_HEIGHT if flying else 0.0
		var base: Vector2 = bird.at
		draw_set_transform(base, 0.0, Vector2(1.0, 0.35))
		draw_circle(Vector2.ZERO, 7.0, Color(0, 0, 0, 0.12))
		draw_set_transform(Vector2.ZERO)
		var body := base + Vector2(0.0, -7.0 - lift)
		var facing: float = bird.facing
		var peck := 0.0 if flying else maxf(0.0, sin(bird.peck_phase)) * 4.0
		draw_set_transform(body, 0.0, Vector2(1.0, 0.7))
		draw_circle(Vector2.ZERO, 7.0, body_color)
		draw_set_transform(Vector2.ZERO)
		var head := body + Vector2(facing * 6.0, -5.0 + peck)
		draw_circle(head, 3.6, head_color)
		draw_line(head + Vector2(facing * 3.0, 0.0), head + Vector2(facing * 6.0, 1.0), Color("e9a03b"), 1.6)
		if flying:
			var flap := sin(bird.fly * 40.0) * 7.0
			draw_polyline(PackedVector2Array([body + Vector2(-9, -flap), body, body + Vector2(9, -flap)]), head_color, 2.0, true)
