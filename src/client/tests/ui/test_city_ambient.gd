extends TestCase


func test_path_walker_bounces_and_loops() -> void:
	var turned := PathWalker.advance(90.0, 1.0, 20.0, 100.0, true)
	assert_near(turned.x, 100.0, 1e-6, "дошёл до конца")
	assert_eq(turned.y, -1.0, "и развернулся")
	var back := PathWalker.advance(10.0, -1.0, 20.0, 100.0, true)
	assert_near(back.x, 0.0, 1e-6)
	assert_eq(back.y, 1.0)
	var middle := PathWalker.advance(50.0, 1.0, 20.0, 100.0, true)
	assert_near(middle.x, 70.0, 1e-6)
	var looped := PathWalker.advance(90.0, 1.0, 20.0, 100.0, false)
	assert_near(looped.x, 10.0, 1e-6, "по кругу — с начала")
	assert_eq(looped.y, 1.0)


func test_path_driver_distance_ahead() -> void:
	assert_near(PathDriver.distance_ahead(100.0, 1.0, 250.0), 150.0, 1e-6)
	assert_eq(PathDriver.distance_ahead(250.0, 1.0, 100.0), INF, "позади — не мешает")
	assert_near(PathDriver.distance_ahead(250.0, -1.0, 100.0), 150.0, 1e-6, "назад по пути — впереди меньший progress")
	assert_eq(PathDriver.span_ahead(100.0, 1.0, 300.0, 400.0), Vector2(200, 300))
	assert_eq(PathDriver.span_ahead(500.0, -1.0, 300.0, 400.0), Vector2(100, 200), "назад по пути въезд — с дальнего края")


## Быстрая машина догоняет медленную и едет следом, но не ближе gap — по кругу и туда-обратно.
func test_path_drivers_keep_distance() -> void:
	for ping_pong: bool in [false, true]:
		var world := _world()
		var drivers := _road(world, Vector2.ZERO, Vector2(1000, 0), [200.0, 50.0, 120.0], ping_pong)
		var closest := INF
		for frame in 1800:
			for driver in drivers:
				driver._process(1.0 / 30.0)
			for a in drivers:
				for b in drivers:
					if a != b and not a._gone and not b._gone and a._direction == b._direction and a._wait <= 0.0 and b._wait <= 0.0:
						closest = minf(closest, PathDriver.distance_ahead(a.progress, a._direction, b.progress))
		assert_true(closest >= 99.5, "%s: машины сблизились до %.1f px" % ["туда-обратно" if ping_pong else "по кругу", closest])
		if not ping_pong:
			assert_true(closest < 150.0, "быстрая догнала медленную и едет следом")
		world.free()


## По кругу машина за концом пути пропадает на respawn_min…respawn_max и выезжает из начала
## с новой скоростью — колонна не слипается навсегда.
func test_path_driver_respawns_with_new_speed() -> void:
	var world := _world()
	var driver: PathDriver = _road(world, Vector2.ZERO, Vector2(300, 0), [100.0], false)[0]
	driver.speed_variation = 0.5
	driver.respawn_min = 2.0
	driver.respawn_max = 2.0
	driver.progress = 295.0
	driver._process(0.1)
	assert_true(driver._gone and not driver.visible, "доехала до конца — пропала")
	for i in 19:
		driver._process(0.1)
	assert_true(driver._gone, "ждёт respawn_min")
	var before := driver._cruise
	driver._process(0.2)
	assert_true(not driver._gone and driver.visible and driver.progress < 1.0, "выехала из начала")
	assert_true(driver._cruise != before, "с новой скоростью")
	world.free()


## Две дороги крест-накрест: машины с разных дорог не бывают в круге перекрёстка одновременно,
## и обе дороги проезжают — никто не застревает.
func test_crossroad_lets_roads_take_turns() -> void:
	var world := _world()
	var crossroad := Crossroad.new()
	crossroad.position = Vector2(500, 500)
	crossroad.radius = 60.0
	world.add_child(crossroad)
	crossroad._ready()
	var roads: Array = [
		_road(world, Vector2(0, 500), Vector2(1000, 500), [120.0, 90.0, 150.0], false),
		_road(world, Vector2(500, 0), Vector2(500, 1000), [100.0, 140.0], false),
	]
	var laps := [0, 0]
	var gone := {}
	var together := 0
	for frame in 30 * 90:
		var inside := [false, false]
		for r in 2:
			for driver: PathDriver in roads[r]:
				driver._process(1.0 / 30.0)
				if driver._gone and not gone.get(driver, false):
					laps[r] += 1
				gone[driver] = driver._gone
				if not driver._gone and driver.global_position.distance_to(crossroad.global_position) < crossroad.radius:
					inside[r] = true
		if inside[0] and inside[1]:
			together += 1
	assert_eq(together, 0, "кадров, когда в круге машины обеих дорог")
	assert_true(laps[0] >= 3 and laps[1] >= 3, "обе дороги проезжают: кругов %s" % str(laps))
	world.free()


func test_path_driver_diagonals() -> void:
	assert_eq(PathDriver.diagonal_of(Vector2(1, -0.6)), 1.0, "вправо-вверх — «/»")
	assert_eq(PathDriver.diagonal_of(Vector2(-1, 0.6)), 1.0, "влево-вниз — тоже «/»")
	assert_eq(PathDriver.diagonal_of(Vector2(1, 0.6)), -1.0, "вправо-вниз — «\\»")
	assert_eq(PathDriver.diagonal_of(Vector2(1, 0.05)), 0.0, "почти горизонтально — не диагональ")


## На диагонали, где машина стоит в редакторе, она отражена как в редакторе, на другой — наоборот.
func test_path_driver_keeps_editor_flip_per_diagonal() -> void:
	var world := _world()
	var road := Path2D.new()
	road.curve = Curve2D.new()
	for point in [Vector2(0, 0), Vector2(300, 150), Vector2(600, 0)]:
		road.curve.add_point(point)
	var driver := PathDriver.new()
	driver.start_ratio = 0.0
	driver.speed_variation = 0.0
	var body := Sprite2D.new()
	body.flip_h = true
	driver.add_child(body)
	road.add_child(driver)
	world.add_child(road)
	driver._ready()
	var down: Array[bool] = []
	var up: Array[bool] = []
	for frame in 300:
		driver._process(1.0 / 30.0)
		if driver._gone:
			break
		if driver.progress > 40.0 and driver.progress < 300.0:
			down.append(body.flip_h)
		elif driver.progress > 380.0:
			up.append(body.flip_h)
	assert_true(not down.is_empty() and down.all(func(flipped: bool) -> bool: return flipped), "вправо-вниз, как в редакторе — отражена")
	assert_true(not up.is_empty() and up.all(func(flipped: bool) -> bool: return not flipped), "вправо-вверх — без отражения")
	world.free()


## Мир в дереве сцены: перекрёсткам нужны глобальные координаты и группа. Раннер тестов
## работает до готовности корня, поэтому _ready добавленным узлам вызываем сами.
func _world() -> Node2D:
	var world := Node2D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(world)
	return world


## Дорога-отрезок с машинами без разброса скорости, через равные промежутки.
func _road(world: Node2D, from: Vector2, to: Vector2, speeds: Array, ping_pong: bool) -> Array[PathDriver]:
	var road := Path2D.new()
	road.curve = Curve2D.new()
	road.curve.add_point(from)
	road.curve.add_point(to)
	var drivers: Array[PathDriver] = []
	for i in speeds.size():
		var driver := PathDriver.new()
		driver.speed = speeds[i]
		driver.speed_variation = 0.0
		driver.gap = 100.0
		driver.respawn_min = 0.5
		driver.respawn_max = 3.0
		driver.ping_pong = ping_pong
		driver.start_ratio = i * 0.25
		road.add_child(driver)
		drivers.append(driver)
	world.add_child(road)
	for driver in drivers:
		driver._ready()
	return drivers


## Узлы, которые художник ставит в сцену карты сам: создаются и отрабатывают кадры без ошибок.
func test_ambient_nodes_run() -> void:
	var nodes: Array[Node] = [CloudShadows.new(), BirdFlock.new(), Pigeons.new(), LeafDrift.new(), MittenGuide.new()]
	var sparkles := PathSparkles.new()
	sparkles.curve = Curve2D.new()
	sparkles.curve.add_point(Vector2.ZERO)
	sparkles.curve.add_point(Vector2(300, 80))
	nodes.append(sparkles)
	for node in nodes:
		node._ready()
		for i in 60:
			node._process(0.05)
	assert_true(not (nodes[2] as Pigeons)._birds.is_empty(), "голуби на месте")
	assert_true(not sparkles._sparkles.is_empty(), "блики вспыхивают")
	for node in nodes:
		node.free()


func test_drop_in_scenes_load() -> void:
	for path in ["res://ui/street/chimney_smoke.tscn", "res://ui/street/ambient/pigeons.tscn", "res://ui/street/ambient/leaf_drift.tscn"]:
		var packed: PackedScene = load(path)
		assert_true(packed != null, "%s загружается" % path)
		if packed != null:
			packed.instantiate().free()
