class_name CloudShadows
extends Node2D
## Тени облаков: большие мягкие пятна медленно ползут по карте и дают ей объём.
## Уходят за правый край — появляются слева.

@export var count := 3
## Пиксели в секунду.
@export var speed := 12.0
@export var opacity := 0.24
@export var area := Rect2(0, 0, 1920, 1080)

var _texture: GradientTexture2D
## {position, size, speed}
var _clouds: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0)])
	_texture = GradientTexture2D.new()
	_texture.gradient = gradient
	_texture.fill = GradientTexture2D.FILL_RADIAL
	_texture.fill_from = Vector2(0.5, 0.5)
	_texture.fill_to = Vector2(1.0, 0.5)
	_rng.randomize()
	for i in count:
		var width := _rng.randf_range(560.0, 900.0)
		_clouds.append({
			"position": Vector2(_rng.randf_range(area.position.x - width, area.end.x), _rng.randf_range(area.position.y, area.end.y)),
			"size": Vector2(width, width * _rng.randf_range(0.45, 0.6)),
			"speed": speed * _rng.randf_range(0.7, 1.3),
		})


func _process(delta: float) -> void:
	for cloud: Dictionary in _clouds:
		cloud.position.x += cloud.speed * delta
		if cloud.position.x > area.end.x:
			cloud.position = Vector2(area.position.x - cloud.size.x, _rng.randf_range(area.position.y, area.end.y))
	queue_redraw()


func _draw() -> void:
	for cloud: Dictionary in _clouds:
		draw_texture_rect(_texture, Rect2(cloud.position - cloud.size / 2.0, cloud.size), false, Color(0.16, 0.18, 0.3, opacity))
