class_name MittenGuide
extends Node2D
## Варежка на карте: стоит у выбранного места, перепрыгивает к новому по дуге и сжимается
## и раскрывается вместе с сигналом — видно, куда смотрит выбор и что датчик слышит.
## Пока нет арта — рисуется из кода.

const HOP_S := 0.45
const HOP_HEIGHT := 70.0
const SIZE := 0.42
const COLOR := Color("e76f51")
const SHADOW := Color(0.1, 0.08, 0.05, 0.18)

var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _hop := 1.0
var _levels := PackedFloat32Array([0.0, 0.0])


func _ready() -> void:
	EmgInput.frame_processed.connect(_on_frame)


## Прыгнуть к точке (ноги Варежки встанут в неё); instant — сразу, без прыжка.
func go_to(target: Vector2, instant: bool = false) -> void:
	_from = position if not instant else target
	_to = target
	_hop = 1.0 if instant else 0.0
	if instant:
		position = target


func is_hopping() -> bool:
	return _hop < 1.0


func _process(delta: float) -> void:
	if _hop < 1.0:
		_hop = minf(1.0, _hop + delta / HOP_S)
		var k := ease(_hop, -1.8)
		position = _from.lerp(_to, k) + Vector2(0.0, -sin(PI * _hop) * HOP_HEIGHT)
	queue_redraw()


func _on_frame(_t_usec: int, levels: PackedFloat32Array) -> void:
	_levels = levels


func _draw() -> void:
	var lift := _to.y - position.y if is_hopping() else 0.0
	var shadow_scale := clampf(1.0 - lift / (HOP_HEIGHT * 2.0), 0.5, 1.0)
	draw_set_transform(Vector2(0.0, lift), 0.0, Vector2(shadow_scale, shadow_scale * 0.35))
	draw_circle(Vector2.ZERO, 34.0, SHADOW)
	draw_set_transform(Vector2.ZERO)
	var breathe := 0.0 if is_hopping() else sin(Time.get_ticks_msec() / 1000.0 * 3.0) * 3.0
	var center := Vector2(0.0, -62.0 + breathe)
	Sketch.hand(self, center, _levels[Emg.A], _levels[Emg.B], COLOR, SIZE)
	Sketch.face(self, center + Vector2(0, 6), 22.0, &"calm" if is_hopping() else &"happy")
