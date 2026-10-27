class_name PathDriver
extends PathFollow2D
## Машинка на дороге: как PathWalker, но держит дистанцию до машины впереди на том же пути —
## тормозит, едет следом за медленной и снова разгоняется, сквозь соседей не проезжает.
## На перекрёстках (Crossroad) пропускает машины с других дорог и не въезжает, если за
## перекрёстком некуда встать.
## Как поставить: Path2D по середине дороги → в него PathFollow2D с этим скриптом → внутрь
## Sprite2D. По кругу (ping_pong = false) машина доезжает до конца пути, пропадает и через
## случайную паузу (respawn_min…respawn_max) выезжает из начала с новой скоростью — так
## догнавшие друг друга машины не ездят колонной вечно. Оба конца пути прячь за край карты или
## за дом. Туда-обратно встречные едут каждая по своей полосе (lane_offset), а на конце машина
## разворачивается, только когда полоса свободна.
## Отражение — под изометрию: как спрайт отражён в редакторе (Flip H), так машина выглядит на
## той диагонали дороги, где стоит в редакторе; на другую диагональ («/» ↔ «\») скрипт отражает
## её сам. Перед и зад одной картинкой не различить: по одной диагонали туда и обратно машина
## выглядит одинаково.

## Пиксели в секунду; у каждой машины чуть своя (speed_variation), новая на каждом конце пути.
@export var speed := 90.0
@export var speed_variation := 0.25
## Ближе этого к машине впереди не подъезжает, пиксели вдоль пути: длина машины с запасом.
## Тормозить начинает с двойного расстояния, у перекрёстка встаёт за полрасстояния до круга.
@export var gap := 110.0
## Разгон, пикселей в секунду за секунду; тормозит втрое резче.
@export var acceleration := 60.0
@export var ping_pong := false
## По кругу: сколько машина пропадает за концом пути, прежде чем выехать из начала, секунды.
@export var respawn_min := 1.0
@export var respawn_max := 6.0
## Стоять на концах пути перед разворотом (только в ping_pong), секунды.
@export var pause_at_ends := 1.5
## Расстояние между полосами туда и обратно (только в ping_pong), пиксели.
@export var lane_offset := 28.0
## Покачивание на ходу; стоящая машина не качается.
@export var bob_height := 0.0
## Покачиваний в секунду на полной скорости.
@export var bob_rate := 3.0
## Отражать спрайт, когда дорога переходит на другую диагональ.
@export var flip := true
## Откуда начать, доля пути 0…1; меньше нуля — машины пути встают через равные промежутки.
@export var start_ratio := -1.0

const BRAKE_FACTOR := 3.0
## Полос в секунду при развороте.
const LANE_CHANGE_RATE := 1.5
## Шаг поиска перекрёстков вдоль пути, пиксели.
const CROSSING_SAMPLE := 4.0

var _direction := 1.0
## Скорость без помех.
var _cruise := 0.0
var _speed := 0.0
var _wait := 0.0
## Уехала за конец пути (по кругу) и ждёт, чтобы выехать из начала.
var _gone := false
var _away := 0.0
## −1…1: полоса обратного и прямого хода.
var _lane := 1.0
## {crossroad, start, end}: участки пути внутри перекрёстков, progress.
var _crossings: Array[Dictionary] = []
var _crossings_found := false
## Перекрёстки, куда машине разрешили въехать и которые она ещё не проехала.
var _passing: Array[Crossroad] = []
var _body: Node2D
var _body_position := Vector2.ZERO
## Отражение из редактора и диагональ пути там, где машина стоит в редакторе.
var _base_flip := false
var _base_diagonal := 0.0
var _bob_phase := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	rotates = false
	loop = false
	_direction = 1.0 if _rng.randf() < 0.5 or not ping_pong else -1.0
	_lane = _direction
	_cruise = _roll_speed()
	_speed = _cruise
	for child in get_children():
		if child is Node2D:
			_body = child
			_body_position = _body.position
			_base_flip = _body.get("flip_h") == true
			break
	var path := get_parent() as Path2D
	if path != null and path.curve != null:
		_base_diagonal = diagonal_near(path.curve, progress)
		var ratio := start_ratio
		if ratio < 0.0:
			var drivers := _drivers()
			ratio = (drivers.find(self) + _rng.randf_range(0.0, 0.5)) / drivers.size()
		progress = ratio * path.curve.get_baked_length()


func _exit_tree() -> void:
	_leave_crossroads()


func _process(delta: float) -> void:
	var path := get_parent() as Path2D
	if path == null or path.curve == null:
		return
	if not _crossings_found:
		_find_crossings(path)
	if _gone:
		_away -= delta
		if _away <= 0.0 and _start_clear():
			_return_to_road()
		return
	var length := path.curve.get_baked_length()
	var ahead := _distance_ahead()
	var free := minf(ahead - gap, _crossroad_limit(ahead))
	if _wait > 0.0:
		# Разворачивается, только когда впереди по новой полосе никого.
		_speed = 0.0
		if free >= 0.0:
			_wait -= delta
			_lane = move_toward(_lane, _direction, LANE_CHANGE_RATE * delta)
	else:
		var target := _cruise * clampf(free / gap, 0.0, 1.0)
		_speed = move_toward(_speed, target, acceleration * (1.0 if target > _speed else BRAKE_FACTOR) * delta)
		var step := minf(_speed * delta, maxf(0.0, free))
		if not ping_pong and progress + step >= length:
			_leave_road()
			return
		var moved := PathWalker.advance(progress, _direction, step, length, true)
		progress = moved.x
		if moved.y != _direction:
			_direction = moved.y
			_wait = maxf(pause_at_ends, 0.01)
			_cruise = _roll_speed()
		elif ping_pong:
			_lane = move_toward(_lane, _direction, LANE_CHANGE_RATE * delta)
	_release_passed()
	_bob_phase += delta * bob_rate * _speed / maxf(_cruise, 1.0)
	_pose(path.curve, length)


## Сколько пикселей вдоль пути от at до other по ходу direction; INF, если other позади.
static func distance_ahead(at: float, direction: float, other: float) -> float:
	var distance := (other - at) * direction
	return distance if distance > 0.0 else INF


## Участок пути внутри перекрёстка по ходу direction: (до въезда, до выезда) от at.
static func span_ahead(at: float, direction: float, start: float, end: float) -> Vector2:
	if direction > 0.0:
		return Vector2(start - at, end - at)
	return Vector2(at - end, at - start)


## Диагональ изометрической дороги по направлению: 1 — «/» (вправо-вверх или влево-вниз),
## −1 — «\» (вправо-вниз или влево-вверх), 0 — участок почти горизонтальный или вертикальный.
static func diagonal_of(direction: Vector2) -> float:
	var unit := direction.normalized()
	if absf(unit.x) < 0.2 or absf(unit.y) < 0.2:
		return 0.0
	return 1.0 if unit.x * unit.y < 0.0 else -1.0


## Диагональ пути в точке at, а если там участок по оси — ближайшая дальше по пути.
static func diagonal_near(curve: Curve2D, at: float) -> float:
	var length := curve.get_baked_length()
	var probe := clampf(at, 0.0, length)
	while probe <= length:
		var diagonal := diagonal_of(tangent_at(curve, probe, length))
		if diagonal != 0.0:
			return diagonal
		probe += 8.0
	return 0.0


## Направление пути вперёд в точке at.
static func tangent_at(curve: Curve2D, at: float, length: float) -> Vector2:
	return (curve.sample_baked(minf(length, at + 2.0)) - curve.sample_baked(maxf(0.0, at - 2.0))).normalized()


## До ближайшей машины впереди на этом пути: попутной или стоящей на развороте.
func _distance_ahead() -> float:
	var nearest := INF
	for other in _drivers():
		if other != self and not other._gone and (other._direction == _direction or other._wait > 0.0):
			nearest = minf(nearest, distance_ahead(progress, _direction, other.progress))
	return nearest


## Сколько можно проехать до стоп-линии ближайшего перекрёстка, куда въезжать пока нельзя;
## INF — можно ехать. ahead — расстояние до машины впереди: если за перекрёстком ей не
## освободилось места, машина ждёт у края, а не встаёт посреди перекрёстка.
func _crossroad_limit(ahead: float) -> float:
	var spans: Array[Dictionary] = []
	for crossing in _crossings:
		var span := span_ahead(progress, _direction, crossing.start, crossing.end)
		if span.y + gap * 0.5 > 0.0:
			spans.append({"crossroad": crossing.crossroad, "span": span})
	spans.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.span.x < b.span.x)
	for entry in spans:
		var crossroad: Crossroad = entry.crossroad
		if _passing.has(crossroad):
			continue
		var span: Vector2 = entry.span
		var stop := span.x - gap * 0.5
		if stop > gap * 2.0:
			break
		# Уже в круге (выехала из начала пути прямо на перекрёсток) — пускают без очереди.
		var inside := span.x <= 0.0
		var room := ahead - gap >= span.y + gap * 0.5
		if inside or room:
			if crossroad.request(self, get_parent(), inside):
				_passing.append(crossroad)
				continue
		else:
			crossroad.leave(self)
		return stop
	return INF


func _release_passed() -> void:
	for crossing in _crossings:
		var crossroad: Crossroad = crossing.crossroad
		if _passing.has(crossroad) and span_ahead(progress, _direction, crossing.start, crossing.end).y + gap * 0.5 <= 0.0:
			crossroad.leave(self)
			_passing.erase(crossroad)


func _leave_crossroads() -> void:
	for crossroad in _passing:
		if is_instance_valid(crossroad):
			crossroad.leave(self)
	_passing.clear()


## Где путь проходит через перекрёстки сцены: один участок на перекрёсток, от первого входа
## в круг до последнего выхода.
func _find_crossings(path: Path2D) -> void:
	_crossings_found = true
	if not is_inside_tree():
		return
	var length := path.curve.get_baked_length()
	for node in get_tree().get_nodes_in_group(Crossroad.GROUP):
		var crossroad := node as Crossroad
		var center := crossroad.global_position
		var radius := crossroad.global_radius()
		var start := INF
		var end := -INF
		var at := 0.0
		while at <= length:
			if path.to_global(path.curve.sample_baked(at)).distance_to(center) <= radius:
				start = minf(start, at)
				end = maxf(end, at)
			at += CROSSING_SAMPLE
		if start <= end:
			_crossings.append({"crossroad": crossroad, "start": start, "end": end})


func _drivers() -> Array[PathDriver]:
	var drivers: Array[PathDriver] = []
	for child in get_parent().get_children():
		if child is PathDriver:
			drivers.append(child)
	return drivers


func _roll_speed() -> float:
	return speed * _rng.randf_range(1.0 - speed_variation, 1.0 + speed_variation)


func _leave_road() -> void:
	_gone = true
	visible = false
	_away = _rng.randf_range(respawn_min, respawn_max)
	_leave_crossroads()
	progress = 0.0


## Начало пути свободно: выезжающей машине есть куда встать.
func _start_clear() -> bool:
	for other in _drivers():
		if other != self and not other._gone and other.progress < gap * 1.5:
			return false
	return true


func _return_to_road() -> void:
	_gone = false
	visible = true
	_cruise = _roll_speed()
	_speed = _cruise


func _pose(curve: Curve2D, length: float) -> void:
	if _body == null:
		return
	var tangent := tangent_at(curve, progress, length)
	# Правостороннее движение: полоса справа по ходу.
	var shift := -tangent.orthogonal() * lane_offset * 0.5 * _lane if ping_pong else Vector2.ZERO
	shift.y -= absf(sin(_bob_phase * PI)) * bob_height * minf(1.0, _speed / maxf(_cruise, 1.0))
	_body.position = _body_position + shift.rotated(-rotation)
	var diagonal := diagonal_of(tangent)
	if flip and _speed > 1.0 and diagonal != 0.0 and _base_diagonal != 0.0 and "flip_h" in _body:
		_body.set("flip_h", _base_flip != (diagonal != _base_diagonal))
