# The territorial giant: calm until the player steps inside its ring, angry
# until the player has stayed beyond the leash for a while, and gone (without a
# reward) when the wave's spawning stops, so avoiding it cannot hold a wave open.
# Driven by hand with its own physics off; numbers come from the config block.
class_name TerritorialGiantTest
extends GdUnitTestSuite

const SCENE := "res://src/Systems/enemies/EnemyTerritorialGiant.tscn"

var _saved: Dictionary = {}
var _root: Node2D = null


func before_test() -> void:
	_saved = GameConfig.section("enemies.territorial_giant").duplicate()
	GameConfig.section("enemies.territorial_giant").merge({
		"aggro_radius": 300.0, "leash_radius": 500.0, "calm_down_time": 1.0, "burrow_time": 0.3}, true)
	_root = auto_free(Node2D.new())
	add_child(_root)


func after_test() -> void:
	var block := GameConfig.section("enemies.territorial_giant")
	block.clear()
	block.merge(_saved)


func _giant(player_at: Vector2) -> Dictionary:
	var giant: Enemy = load(SCENE).instantiate()
	_root.add_child(giant)
	giant.set_physics_process(false)
	giant.global_position = Vector2.ZERO
	var player: Node2D = auto_free(Node2D.new())
	_root.add_child(player)
	player.global_position = player_at
	giant.set_target_position(player)
	return {"giant": giant, "player": player, "behaviour": giant.behaviour}


func _step(ctx: Dictionary, seconds: float) -> void:
	var giant: Enemy = ctx["giant"]
	for _i in roundi(seconds / 0.1):
		ctx["behaviour"].process_movement(giant, 0.1)


func test_it_stays_calm_until_the_player_enters_the_aggro_radius() -> void:
	var ctx := _giant(Vector2(400, 0))
	_step(ctx, 1.0)
	assert_int(ctx["behaviour"].state).is_equal(TerritorialMovementBehaviour.State.CALM)

	(ctx["player"] as Node2D).global_position = Vector2(250, 0)
	_step(ctx, 0.1)
	assert_int(ctx["behaviour"].state).is_equal(TerritorialMovementBehaviour.State.ANGRY)
	assert_float((ctx["giant"] as Enemy).velocity.x).is_greater(0.0)


func test_it_calms_only_after_the_player_stays_beyond_the_leash() -> void:
	var ctx := _giant(Vector2(250, 0))
	_step(ctx, 0.1)
	var player: Node2D = ctx["player"]

	# Between aggro and leash it stays angry however long the player waits.
	player.global_position = Vector2(400, 0)
	_step(ctx, 3.0)
	assert_int(ctx["behaviour"].state).is_equal(TerritorialMovementBehaviour.State.ANGRY)

	# Past the leash but not for long enough yet.
	player.global_position = Vector2(900, 0)
	_step(ctx, 0.5)
	assert_int(ctx["behaviour"].state).is_equal(TerritorialMovementBehaviour.State.ANGRY)
	_step(ctx, 1.0)
	assert_int(ctx["behaviour"].state).is_equal(TerritorialMovementBehaviour.State.CALM)


## The spawner resolves its enemy container with `get_node("../../Nodes/Enemies")`,
## so it needs the tree its contract describes. The long interval keeps it from
## spawning: these tests only read its `spawn_active` flag.
func _spawner(active: bool) -> EnemySpawner:
	var root := Node.new()
	root.name = "SpawnerRoot"
	var nodes := Node.new()
	nodes.name = "Nodes"
	var enemies := Node.new()
	enemies.name = "Enemies"
	nodes.add_child(enemies)
	root.add_child(nodes)
	var phase := Node.new()
	phase.name = "StageManager"
	root.add_child(phase)
	add_child(root)
	auto_free(root)
	var spawner: EnemySpawner = EnemySpawner.new()
	spawner.spawn_active = active
	spawner.spawn_interval = 3600.0
	spawner.add_to_group("enemy_spawner")
	phase.add_child(spawner)
	return spawner


func test_a_calm_giant_burrows_away_without_a_reward_when_spawning_stops() -> void:
	var spawner := _spawner(true)
	var ctx := _giant(Vector2(2000, 0))
	var deaths := [0]
	(ctx["giant"] as Enemy).event_manager.subscribe("on_death", func(_e: Dictionary) -> void: deaths[0] += 1)
	_step(ctx, 0.5)
	assert_bool(is_instance_valid(ctx["giant"])).is_true()

	spawner.spawn_active = false
	_step(ctx, 0.1)
	assert_bool((ctx["giant"] as Enemy).is_in_group("enemies")).override_failure_message(
		"a burrowing giant still counts as a target").is_false()
	_step(ctx, 0.5)
	await get_tree().process_frame

	assert_bool(is_instance_valid(ctx["giant"])).is_false()
	assert_int(deaths[0]).is_equal(0)


func test_an_angry_giant_does_not_burrow_until_it_has_calmed() -> void:
	var spawner := _spawner(true)
	var ctx := _giant(Vector2(250, 0))
	_step(ctx, 0.1)
	spawner.spawn_active = false

	_step(ctx, 1.0)
	assert_int(ctx["behaviour"].state).is_equal(TerritorialMovementBehaviour.State.ANGRY)

	(ctx["player"] as Node2D).global_position = Vector2(2000, 0)
	_step(ctx, 1.2) # calms
	_step(ctx, 0.5) # burrows
	assert_int(ctx["behaviour"].state).is_equal(TerritorialMovementBehaviour.State.BURROW)
