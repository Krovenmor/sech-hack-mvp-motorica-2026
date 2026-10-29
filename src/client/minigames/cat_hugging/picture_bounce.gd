extends Node2D
## Прикрепить к Sprite2D картины или Node2D с её частями внутри cat_hugging_lvl.
## В Ритме подпрыгивает на каждой акцентной доле; звучащий cue усиливает прыжок.

## Высота в локальных координатах родителя картины.
@export_range(0.0, 100.0, 0.5) var jump_height := 4.0
@export_range(1.0, 8.0, 0.1) var cue_multiplier := 2.5
## Длительность прыжка как часть доли: успевает приземлиться до следующей.
@export_range(0.1, 0.95, 0.05) var jump_fraction := 0.6

var _rest_y := 0.0
var _game: MiniGameBase
var _jump: Tween


func _ready() -> void:
	_rest_y = position.y
	var ancestor := get_parent()
	while ancestor != null:
		if ancestor is MiniGameBase:
			_game = ancestor as MiniGameBase
			_game.conductor.beat.connect(_on_beat)
			break
		ancestor = ancestor.get_parent()


func _on_beat(index: int) -> void:
	if index < 0:
		return
	var strong := _game.has_method("is_cat_cue_playing") and bool(_game.call("is_cat_cue_playing"))
	bounce(strong, _game.conductor.seconds_per_beat())


## Можно вызвать вручную для предпросмотра отдельно от игры.
func bounce(strong: bool = false, beat_s: float = 0.7289) -> void:
	if _jump != null:
		_jump.kill()
	position.y = _rest_y
	var height := jump_height * (cue_multiplier if strong else 1.0)
	var duration := maxf(0.01, beat_s * jump_fraction)
	_jump = create_tween()
	_jump.tween_property(self, "position:y", _rest_y - height, duration * 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_jump.tween_property(self, "position:y", _rest_y, duration * 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
