extends AnimatedSprite2D

@export var standing_time := 5.0
@export var idle_anim := "idle"
@export var special_anim := "clocks"

var elapsed := 0.0

func _ready() -> void:
	animation_finished.connect(_on_animation_finished)
	play(idle_anim)

func _process(delta: float) -> void:
	if animation == idle_anim:
		elapsed += delta
		if elapsed >= standing_time:
			elapsed = 0.0
			play(special_anim)

func _on_animation_finished() -> void:
	if animation == special_anim:
		play(idle_anim)