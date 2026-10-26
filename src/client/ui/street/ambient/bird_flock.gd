class_name BirdFlock
extends Node2D
## Стайка птиц изредка пролетает над картой: машет крыльями, чуть покачиваясь по волне.

## Между стайками, секунды.
@export var gap_min := 10.0
@export var gap_max := 22.0
@export var area := Rect2(0, 0, 1920, 1080)
@export var color := Color(0.22, 0.22, 0.28, 0.85)
## Пиксели в секунду.
@export var speed := 130.0

## {position, phase, direction}
var _birds: Array[Dictionary] = []
var _next_at := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_next_at = _rng.randf_range(2.0, gap_min)


func _process(delta: float) -> void:
	_next_at -= delta
	if _next_at <= 0.0:
		_spawn()
		_next_at = _rng.randf_range(gap_min, gap_max)
	for bird: Dictionary in _birds:
		bird.phase += delta
		bird.position += Vector2(bird.direction * speed * delta, sin(bird.phase * 1.3) * 12.0 * delta)
	_birds = _birds.filter(func(bird: Dictionary) -> bool:
		return bird.position.x > area.position.x - 200.0 and bird.position.x < area.end.x + 200.0)
	queue_redraw()


## Стайка клином с одной стороны карты на другую, в верхней части.
func _spawn() -> void:
	var direction := 1.0 if _rng.randf() < 0.5 else -1.0
	var start := Vector2(area.position.x - 60.0 if direction > 0.0 else area.end.x + 60.0, _rng.randf_range(area.position.y + 80.0, area.position.y + area.size.y * 0.55))
	for i in _rng.randi_range(3, 5):
		var row := ceili(i / 2.0)
		var side := 1.0 if i % 2 == 1 else -1.0
		_birds.append({
			"position": start + Vector2(-direction * row * 34.0, side * row * 20.0),
			"phase": _rng.randf() * TAU,
			"direction": direction,
		})


func _draw() -> void:
	for bird: Dictionary in _birds:
		var flap := sin(bird.phase * 11.0) * 6.0
		var center: Vector2 = bird.position
		draw_polyline(PackedVector2Array([center + Vector2(-10, -flap), center + Vector2(0, 2), center + Vector2(10, -flap)]), color, 2.5, true)
