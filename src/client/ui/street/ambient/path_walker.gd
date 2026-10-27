class_name PathWalker
extends PathFollow2D
## Ходок по тротуару — человечек (ГДД: «на улицах появляются жители»).
## Как поставить: Path2D по тротуару → в него PathFollow2D с этим скриптом →
## внутрь Sprite2D или AnimatedSprite2D. Ходит туда-обратно (ping_pong) или по кругу,
## спрайт смотрит по ходу движения (flip), люди покачиваются на шаг (bob_height).
## Ходоки проходят друг сквозь друга — для машин есть PathDriver, он держит дистанцию.
## Несколько ходоков на одном пути расходятся сами: start_ratio < 0 — случайная точка старта.

## Пиксели в секунду; у каждого ходока чуть своя (speed_variation).
@export var speed := 40.0
@export var speed_variation := 0.2
@export var ping_pong := true
## Стоять на концах пути, секунды.
@export var pause_at_ends := 0.8
@export var bob_height := 2.5
## Шагов в секунду.
@export var bob_rate := 4.0
@export var flip := true
## Откуда начать, доля пути 0…1; меньше нуля — случайно.
@export var start_ratio := -1.0

var _direction := 1.0
var _speed := 0.0
var _wait := 0.0
var _body: Node2D
var _body_y := 0.0
var _step_phase := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	rotates = false
	loop = not ping_pong
	progress_ratio = start_ratio if start_ratio >= 0.0 else _rng.randf()
	_direction = 1.0 if _rng.randf() < 0.5 or not ping_pong else -1.0
	_speed = speed * _rng.randf_range(1.0 - speed_variation, 1.0 + speed_variation)
	for child in get_children():
		if child is Node2D:
			_body = child
			_body_y = _body.position.y
			break


func _process(delta: float) -> void:
	var path := get_parent() as Path2D
	if path == null or path.curve == null:
		return
	if _wait > 0.0:
		_wait -= delta
		_pose(0.0)
		return
	var before := global_position
	var moved := advance(progress, _direction, _speed * delta, path.curve.get_baked_length(), ping_pong)
	progress = moved.x
	if moved.y != _direction:
		_direction = moved.y
		_wait = pause_at_ends
	_step_phase += delta * bob_rate
	_pose(global_position.x - before.x)


## Шаг по пути: новый progress и направление (−1 / 1) после step пикселей; в ping_pong
## на концах разворачивается, иначе идёт по кругу.
static func advance(at: float, direction: float, step: float, length: float, bounce: bool) -> Vector2:
	if length <= 0.0:
		return Vector2(at, direction)
	var next := at + direction * step
	if not bounce:
		return Vector2(fposmod(next, length), direction)
	if next >= length:
		return Vector2(length, -1.0)
	if next <= 0.0:
		return Vector2(0.0, 1.0)
	return Vector2(next, direction)


func _pose(dx: float) -> void:
	if _body == null:
		return
	_body.position.y = _body_y - absf(sin(_step_phase * PI)) * bob_height * (0.0 if _wait > 0.0 else 1.0)
	if flip and absf(dx) > 0.01 and "flip_h" in _body:
		_body.set("flip_h", dx < 0.0)
