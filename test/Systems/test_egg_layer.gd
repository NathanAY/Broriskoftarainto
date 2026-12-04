# The egg layer never chases: it keeps away from the player and drops eggs, and
# an egg that is left alone hatches into a hatchling. The numbers come from the
# `enemies.egg_layer` config block, so each test swaps in its own and restores the
# original.
class_name EggLayerTest
extends GdUnitTestSuite

const DIR := "res://src/Systems/enemies/"

var _saved: Dictionary = {}
var _container: Node2D = null


func before_test() -> void:
	_saved = GameConfig.section("enemies.egg_layer").duplicate()
	_container = auto_free(Node2D.new())
	add_child(_container)


func after_test() -> void:
	var block := GameConfig.section("enemies.egg_layer")
	block.clear()
	block.merge(_saved)


func _cfg(values: Dictionary) -> void:
	GameConfig.section("enemies.egg_layer").merge(values, true)


func _spawn(scene_name: String, pos: Vector2 = Vector2.ZERO) -> Enemy:
	var enemy: Enemy = load(DIR + scene_name).instantiate()
	enemy.global_position = pos
	_container.add_child(enemy)
	return enemy


func _kill(enemy: Enemy) -> void:
	var ctx := DamageContext.new()
	ctx.source = enemy
	ctx.target = enemy
	ctx.base_amount = 1000.0
	ctx.final_amount = 1000.0
	ctx.tags.append("melee")
	(enemy.get_node("Health") as Health).apply_damage(ctx)


func _count(scene_name: String) -> int:
	var path := DIR + scene_name
	return _container.get_children().filter(
		func(c: Node) -> bool: return c.scene_file_path == path and not c.is_queued_for_deletion()).size()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func test_an_egg_hatches_into_a_hatchling_after_the_hatch_time() -> void:
	_cfg({"hatch_time": 0.3, "hatch_telegraph": 0.1})
	var player: Node2D = auto_free(Node2D.new())
	add_child(player)
	var egg := _spawn("EnemyEgg.tscn", Vector2(100, 50))
	egg.set_target_position(player)

	await _wait(0.6)

	assert_int(_count("EnemyEgg.tscn")).is_equal(0)
	assert_int(_count("EnemyHatchling.tscn")).is_equal(1)
	var hatchling := _container.get_children().filter(func(c: Node) -> bool: return c is Enemy and c.scene_file_path.ends_with("EnemyHatchling.tscn"))[0] as Enemy
	assert_object(hatchling.target).is_same(player)
	assert_vector(hatchling.global_position).is_equal_approx(Vector2(100, 50), Vector2(1, 1))


func test_a_killed_egg_never_hatches() -> void:
	_cfg({"hatch_time": 0.3, "hatch_telegraph": 0.1})
	var egg := _spawn("EnemyEgg.tscn")
	_kill(egg)

	await _wait(0.8)

	assert_int(_count("EnemyHatchling.tscn")).is_equal(0)


func test_a_hatching_egg_pays_no_kill_reward() -> void:
	_cfg({"hatch_time": 0.2, "hatch_telegraph": 0.1})
	var egg := _spawn("EnemyEgg.tscn")
	var deaths := [0]
	egg.event_manager.subscribe("on_death", func(_e: Dictionary) -> void: deaths[0] += 1)

	await _wait(0.5)

	assert_int(deaths[0]).is_equal(0)


## The layer is driven by hand (its own physics process off), so the test owns
## the clock: every step is one second of layer time.
func _layer_with_target(target_pos: Vector2) -> Dictionary:
	var layer := _spawn("EnemyEggLayer.tscn")
	layer.set_physics_process(false)
	var player: Node2D = auto_free(Node2D.new())
	add_child(player)
	player.global_position = target_pos
	layer.set_target_position(player)
	return {"layer": layer, "player": player}


func test_the_layer_never_drops_more_eggs_than_its_cap() -> void:
	_cfg({"egg_interval": 0.1, "lay_pause": 0.1, "max_eggs": 2, "hatch_time": 999.0, "keep_away": 10.0})
	var layer: Enemy = _layer_with_target(Vector2(5000, 5000))["layer"]

	for _i in 200:
		layer.behaviour.process_movement(layer, 0.1)

	assert_int(_count("EnemyEgg.tscn")).is_equal(2)


func test_a_destroyed_egg_frees_a_slot_for_the_next_one() -> void:
	_cfg({"egg_interval": 0.1, "lay_pause": 0.1, "max_eggs": 1, "hatch_time": 999.0, "keep_away": 10.0})
	var layer: Enemy = _layer_with_target(Vector2(5000, 5000))["layer"]
	for _i in 40:
		layer.behaviour.process_movement(layer, 0.1)
	var first := _container.get_children().filter(func(c: Node) -> bool: return c.scene_file_path.ends_with("EnemyEgg.tscn"))[0] as Enemy

	_kill(first)
	for _i in 40:
		layer.behaviour.process_movement(layer, 0.1)

	var eggs := _container.get_children().filter(func(c: Node) -> bool: return c.scene_file_path.ends_with("EnemyEgg.tscn") and c.is_in_group("enemies"))
	assert_int(eggs.size()).is_equal(1)
	assert_bool(eggs[0] == first).is_false()


func test_a_freed_egg_does_not_hide_the_live_ones() -> void:
	_cfg({"egg_interval": 0.1, "lay_pause": 0.1, "max_eggs": 5, "hatch_time": 999.0, "keep_away": 10.0})
	var layer: Enemy = _layer_with_target(Vector2(5000, 5000))["layer"]
	for _i in 200:
		layer.behaviour.process_movement(layer, 0.1)
	var eggs := _container.get_children().filter(
		func(c: Node) -> bool: return c.scene_file_path.ends_with("EnemyEgg.tscn"))
	var count_before := eggs.size()

	# Free one for real. A freed node is a plain Object, not a `Node`, so a typed
	# filter() over it used to throw and wipe every still-live egg from the count.
	eggs[0].queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

	assert_int(layer.behaviour._live_egg_count()).is_equal(count_before - 1)


func test_the_layer_runs_away_from_a_player_inside_keep_away() -> void:
	_cfg({"keep_away": 400.0, "egg_interval": 999.0})
	var ctx := _layer_with_target(Vector2(-100, 0))
	var layer: Enemy = ctx["layer"]

	layer.behaviour.process_movement(layer, 0.016)

	# The player is to the left, so the layer heads right.
	assert_float(layer.velocity.x).is_greater(0.0)
