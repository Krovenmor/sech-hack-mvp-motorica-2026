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
