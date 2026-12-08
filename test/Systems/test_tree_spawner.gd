class_name TreeSpawnerTest
extends GdUnitTestSuite

## Fruit trees: still, harmless targets that pay coins, always drop a fruit and
## sometimes an item, spawned by their own `TreeSpawner` at a flat rate and
## cleared when the wave ends.
##
## Balance numbers come from the `world.trees` config or are set by the test, so a
## rebalance keeps the suite green.

const STAGE_MANAGER := "res://src/Scripts/stage_manager.gd"
const TREE_SPAWNER := "res://src/Systems/tree_spawner.gd"
const HEAL_PICKUP := "res://src/Systems/Items/HealPickup.tscn"
const ITEM_PICKUP := "res://src/Systems/Items/ItemPickup.tscn"

var _root: Node = null
var _saved_scene: Node = null
var _character: Character = null
var _manager: StageManager = null
var _spawner: TreeSpawner = null


## The same runtime tree `StageManager` expects (`../Nodes/Enemies`, both enemy
## spawners), plus the tree spawner and its `Nodes/Trees` / `Nodes/pickups`
## containers. The manager is attached with its spawners in one subtree, because
## it calls `go_to_phase()` from `_ready()`.
func before_test() -> void:
	_saved_scene = get_tree().current_scene
	_root = auto_free(Node.new())
	_root.name = "TreeTestRoot"
	get_tree().root.add_child(_root)
	get_tree().current_scene = _root

	var nodes := Node.new()
	nodes.name = "Nodes"
	_root.add_child(nodes)
	for child_name in ["Enemies", "Trees", "pickups"]:
		var child := Node.new()
		child.name = child_name
		nodes.add_child(child)
	var ui := Node.new()
	ui.name = "UI"
	_root.add_child(ui)

	_character = load("res://src/Systems/Character.tscn").instantiate()
	_character.name = "Character"
	_root.add_child(_character)

	var factory: ItemFactory = load("res://src/Systems/Items/ItemFactory.tscn").instantiate()
	factory.name = "ItemFactory"
	_root.add_child(factory)

	_manager = load(STAGE_MANAGER).new()
	_manager.name = "StageManager"
	_manager.character = _character
	var boss_spawner: BossSpawner = load("res://src/Systems/BossSpawner.tscn").instantiate()
	boss_spawner.name = "BossSpawner"
	boss_spawner.character = _character
	_manager.add_child(boss_spawner)
	var enemy_spawner: EnemySpawner = load("res://src/Systems/EnemySpawner.tscn").instantiate()
	enemy_spawner.name = "EnemySpawner"
	enemy_spawner.character = _character
	enemy_spawner.spawn_active = false
	_manager.add_child(enemy_spawner)
	_spawner = load(TREE_SPAWNER).new()
	_spawner.name = "TreeSpawner"
	_spawner.character = _character
	_spawner.item_factory = factory
	_spawner.rng.seed = 1234
	_manager.add_child(_spawner)
	_root.add_child(_manager)
	# The wave's own roll timer would add trees behind the test's back.
	_spawner.stop_spawning()


func after_test() -> void:
	for tween in get_tree().get_processed_tweens():
		tween.kill()
	get_tree().current_scene = _saved_scene
	collect_orphan_node_details()


## Trees and their sprout effects share `Nodes/Trees`, so wave-end clearing
## catches a tree that is still on its way.
func _trees() -> Array[Node]:
	return _root.get_node("Nodes/Trees").get_children().filter(func(n: Node) -> bool: return n is Enemy and not n.is_queued_for_deletion())


func _sprouts() -> Array[Node]:
	return _root.get_node("Nodes/Trees").get_children().filter(func(n: Node) -> bool: return n is TreeSprout and not n.is_queued_for_deletion())


## Steps frames until `done` holds or `max_frames` pass. The runner uses a fixed
## 60 fps step, so this costs no real time.
func _frames_until(done: Callable, max_frames: int) -> void:
	for i in max_frames:
		if done.call():
			return
		await get_tree().process_frame


## Pickups have no class_name, so they are told apart by the scene they came from.
func _pickups_of(scene_path: String) -> int:
	return _root.get_node("Nodes/pickups").get_children().filter(func(p: Node) -> bool: return p.scene_file_path == scene_path).size()


func _kill(tree: Enemy) -> void:
	var ctx := DamageContext.new()
	ctx.target = tree
	ctx.base_amount = 1.0e6
	ctx.final_amount = 1.0e6
	tree.get_node("Health").apply_damage(ctx)


func test_a_tree_is_a_still_harmless_target_with_a_random_sprite_and_facing() -> void:
	var textures_seen := {}
	var flips_seen := {}
	var cfg := GameConfig.section("world.trees")
	var expected_health := float(cfg.get("health", 0.0)) * (1.0 + EnemySpawner.health_bonus(_manager.current_stage))
	for i in 40:
		var tree := _spawner.spawn_tree(Vector2(i * 200.0, 0.0))
		var sprite: Sprite2D = tree.get_node("Node2D/Sprite2D")
		assert_bool(tree.is_in_group("damageable")).is_true()
		# Out of "enemies": bounty marks, mines and the wave-end check are for monsters.
		assert_bool(tree.is_in_group("enemies")).is_false()
		assert_object(tree.contact_weapon).is_null()
		assert_float(tree.get_node("Health").max_health).is_equal_approx(expected_health, 0.001)
		assert_bool(_spawner.textures.has(sprite.texture)).is_true()
		textures_seen[sprite.texture] = true
		flips_seen[sprite.flip_h] = true
	assert_int(textures_seen.size()).is_greater(1)
	assert_int(flips_seen.size()).is_equal(2)
	assert_int(_trees().size()).is_equal(40)


func test_tree_health_follows_the_enemy_stage_scaling() -> void:
	var stage := 3
	_manager.current_stage = stage
	var tree := _spawner.spawn_tree(Vector2.ZERO)
	var expected := float(GameConfig.section("world.trees").get("health", 0.0)) * (1.0 + EnemySpawner.health_bonus(stage))
	assert_float(tree.get_node("Health").max_health).is_equal_approx(expected, 0.001)


func test_a_felled_tree_pays_coins_in_range_drops_fruit_and_maybe_an_item() -> void:
	var cfg := GameConfig.section("world.trees")
	var low := Wallet.coins_for(_character, float(cfg.get("coins_min", 0)))
	var high := Wallet.coins_for(_character, float(cfg.get("coins_max", 0)))
	for item_chance in [0.0, 1.0]:
		_spawner.item_drop_chance = item_chance
		var heals_before := _pickups_of(HEAL_PICKUP)
		var items_before := _pickups_of(ITEM_PICKUP)
		var money_before := Wallet.balance(_character)
		_kill(_spawner.spawn_tree(Vector2(300.0, 0.0)))
		await get_tree().process_frame # drops are spawned deferred, out of the physics flush
		var paid := Wallet.balance(_character) - money_before
		assert_float(paid).is_between(low, high)
		assert_int(_pickups_of(HEAL_PICKUP) - heals_before).is_equal(1)
		assert_int(_pickups_of(ITEM_PICKUP) - items_before).is_equal(int(item_chance))


func test_each_roll_starts_at_most_one_tree_and_only_while_the_wave_spawns() -> void:
	_spawner.spawn_chance = 1.0
	_spawner.on_roll()
	assert_int(_sprouts().size()).is_equal(0) # spawning is stopped in before_test

	_spawner.spawn_active = true
	for i in 5:
		_spawner.on_roll()
	assert_int(_sprouts().size()).is_equal(5)

	_spawner.spawn_chance = 0.0
	_spawner.on_roll()
	assert_int(_sprouts().size()).is_equal(5)


func test_a_rolled_tree_grows_out_of_its_sprout_and_settles_at_full_size() -> void:
	_spawner.spawn_chance = 1.0
	_spawner.spawn_active = true
	_spawner.on_roll()
	_spawner.stop_spawning()
	var sprout: TreeSprout = _sprouts()[0]
	var spot := sprout.global_position
	assert_int(_trees().size()).is_equal(0) # the tree waits for the sprout

	await _frames_until(func() -> bool: return not _trees().is_empty(), 600)
	assert_int(_trees().size()).is_equal(1)
	var tree: Enemy = _trees()[0]
	assert_vector(tree.global_position).is_equal(spot)
	# The grow-in pop squashes the art; it must hand back the fitted scale.
	var fitted := AssetSizes.scale_for(tree.sprite.texture, tree.art_width)
	await _frames_until(func() -> bool: return _sprouts().is_empty(), 600)
	await get_tree().create_timer(0.5).timeout
	assert_vector(tree.visual.scale).is_equal_approx(Vector2.ONE * fitted, Vector2.ONE * 0.001)
	assert_vector(tree.visual.position).is_equal_approx(Vector2.ZERO, Vector2.ONE * 0.01)
	assert_array(_sprouts()).is_empty() # the effect frees itself


func test_clearing_mid_sprout_grows_no_tree() -> void:
	_spawner.spawn_chance = 1.0
	_spawner.spawn_active = true
	_spawner.on_roll()
	_spawner.stop_spawning()
	_spawner.clear_trees()
	# Past the moment the sprout would have grown its tree.
	var sprout_frames := ceili(float(GameConfig.section("world.trees").get("sprout_time", 1.0)) * 60.0) + 30
	await _frames_until(func() -> bool: return false, sprout_frames)
	assert_array(_trees()).is_empty()
	assert_array(_sprouts()).is_empty()


## The roll is the only thing that decides how many trees appear, so a later
## stage must roll exactly like the first: same seed, same trees.
func test_tree_count_does_not_grow_with_the_stage() -> void:
	_spawner.spawn_active = true
	var counts: Array[int] = []
	for stage in [1, 10]:
		_manager.current_stage = stage
		_spawner.clear_trees()
		await get_tree().process_frame
		_spawner.rng.seed = 99
		for i in 50:
			_spawner.on_roll()
		counts.append(_sprouts().size())
	assert_int(counts[1]).is_equal(counts[0])


## The trees stay up for the boss fight. When the boss dies they leave the way
## they arrived: a wither sprout sinks each one and pays nothing, and a shot
## landing during the sink cannot fell it.
func test_the_boss_death_sinks_the_leftover_trees_without_loot() -> void:
	_spawner.spawn_tree(Vector2(400.0, 0.0))
	_spawner.spawn_tree(Vector2(-400.0, 0.0))
	var money_before := Wallet.balance(_character)

	# The wave runs out; the trees stay on screen for the whole boss fight.
	_manager.phase_time_elapsed = _manager.phase_duration
	_manager._process(0.0)
	assert_int(_manager.current_phase).is_equal(StageManager.PHASE_BOSS)
	assert_int(_trees().size()).is_equal(2)
	assert_array(_sprouts()).is_empty()
	assert_bool(_spawner.spawn_active).is_false()

	# The boss dies: now the trees leave.
	_manager._end_phase()
	assert_int(_manager.current_phase).is_equal(StageManager.PHASE_SHOP)
	# Not gone on the spot: both trees are sinking under a wither effect.
	assert_int(_trees().size()).is_equal(2)
	assert_int(_sprouts().size()).is_equal(2)
	_kill(_trees()[0])
	await get_tree().process_frame
	assert_float(Wallet.balance(_character)).is_equal(money_before)
	assert_int(_pickups_of(HEAL_PICKUP)).is_equal(0)
	await _frames_until(func() -> bool: return _trees().is_empty() and _sprouts().is_empty(), 300)
	assert_array(_trees()).is_empty()
	assert_array(_sprouts()).is_empty()


func test_a_new_wave_starts_rolling_again() -> void:
	_manager.go_to_phase(StageManager.PHASE_WAVE)
	assert_bool(_spawner.spawn_active).is_true()
