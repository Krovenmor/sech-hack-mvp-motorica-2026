@tool
class_name PathSparkles
extends Path2D
## Блики вдоль пути — для реки: в случайных точках кривой (плюс разброс поперёк на width)
## вспыхивают и гаснут маленькие звёздочки. Нарисовать Path2D по руслу, повесить этот скрипт.

## Бликов в секунду.
@export var rate := 4.0
@export var life := 0.9
## Разброс поперёк пути — примерно ширина русла, пиксели.
@export var width := 40.0
@export var size := 7.0
@export var color := Color(1, 1, 1, 0.9)

## {position, age}
var _sparkles: Array[Dictionary] = []
var _carry := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


func _process(delta: float) -> void:
	var length := curve.get_baked_length() if curve != null else 0.0
	if length > 0.0:
		_carry += rate * delta
		while _carry >= 1.0:
			_carry -= 1.0
			_sparkles.append({"position": _random_point(length), "age": 0.0})
	for sparkle: Dictionary in _sparkles:
		sparkle.age += delta
	_sparkles.assign(_sparkles.filter(func(sparkle: Dictionary) -> bool: return sparkle.age < life))
	queue_redraw()


func _random_point(length: float) -> Vector2:
	var offset := _rng.randf() * length
	var point := curve.sample_baked(offset)
	var ahead := curve.sample_baked(minf(length, offset + 2.0))
	var normal := (ahead - point).orthogonal().normalized()
	return point + normal * _rng.randf_range(-width, width) / 2.0


func _draw() -> void:
	for sparkle: Dictionary in _sparkles:
		var k: float = sparkle.age / life
		var radius := size * sin(PI * k)
		var tint := Color(color, color.a * sin(PI * k))
		var center: Vector2 = sparkle.position
		draw_line(center + Vector2(-radius, 0), center + Vector2(radius, 0), tint, 1.6)
		draw_line(center + Vector2(0, -radius * 0.7), center + Vector2(0, radius * 0.7), tint, 1.6)
