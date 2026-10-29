extends Node
## Мигалка: раз в interval_s секунд переключает видимость. Вешается прямо на спрайт/Control —
## тогда мигает он сам; или отдельным дочерним узлом — тогда мигает родитель (если у него уже
## есть свой скрипт). Можно перечислить узлы в targets — мигают они, все разом.

## Сколько секунд узел виден (и скрыт, если hidden_s не задан).
@export var interval_s := 1.0
## Сколько секунд узел скрыт; 0 — столько же, сколько виден.
@export var hidden_s := 0.0
## Кого мигать; пусто — себя, а если сам не рисуется — родителя.
@export var targets: Array[CanvasItem] = []

var _left := 0.0


func _ready() -> void:
	if targets.is_empty():
		var me: Node = self
		var item := me as CanvasItem
		if item == null:
			item = get_parent() as CanvasItem
		if item != null:
			targets = [item]
	_left = _phase()


func _process(delta: float) -> void:
	if targets.is_empty() or interval_s <= 0.0:
		return
	_left -= delta
	if _left > 0.0:
		return
	for item in targets:
		if is_instance_valid(item):
			item.visible = not item.visible
	_left += _phase()


## Длительность текущей фазы: видимой или скрытой — по первому из targets.
func _phase() -> float:
	if hidden_s > 0.0 and not targets.is_empty() and is_instance_valid(targets[0]) \
			and not targets[0].visible:
		return hidden_s
	return interval_s
