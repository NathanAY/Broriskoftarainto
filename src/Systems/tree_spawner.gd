extends Node
class_name TreeSpawner

## Spawns fruit trees during a wave: still, harmless targets that pay coins,
## always drop a fruit and sometimes an item. Kept apart from `EnemySpawner` on
## purpose: the tree count is a flat roll every `trees.roll_interval` seconds and
## never scales with the stage or the wave size. Only the tree's health follows
## the enemy stage curve. `StageManager` starts it with each wave and clears the
## leftover trees when the stage's boss is killed. See `docs/systems/trees.md`.

@export var character: Character
@export var item_factory: ItemFactory
@export var tree_scene: PackedScene = preload("res://src/Systems/enemies/EnemyTree.tscn")
@export var heal_scene: PackedScene = preload("res://src/Systems/Items/HealPickup.tscn")
@export var pickup_scene: PackedScene = preload("res://src/Systems/Items/ItemPickup.tscn")
## Every PNG in this folder is a tree sprite; each spawn picks one at random.
@export_dir var sprite_dir: String = "res://src/Assets/trees"

## Read from the `world.trees` config in `_ready()`; tests set them directly.
var spawn_chance: float = 0.0
var item_drop_chance: float = 0.0
## Seconds a rolled tree's `TreeSprout` plays before the tree appears.
var sprout_time: float = 1.0
var spawn_active: bool = false
var textures: Array[Texture2D] = []
var rng := RandomNumberGenerator.new()
var _timer: Timer
## Half the tree's drawn width, so the sprout's glow and roots match the tree.
var _sprout_radius: float = 0.0


func _ready() -> void:
	var cfg := _cfg()
	spawn_chance = float(cfg.get("spawn_chance", 0.15))
	item_drop_chance = float(cfg.get("item_drop_chance", 0.1))
	sprout_time = float(cfg.get("sprout_time", 1.0))
	var probe := tree_scene.instantiate() as Enemy
	_sprout_radius = probe.art_width * 0.5
	probe.free()
	for file in ResourceLoader.list_directory(sprite_dir):
		if file.get_extension() == "png":
			textures.append(load(sprite_dir.path_join(file)))
	_timer = Timer.new()
	_timer.wait_time = float(cfg.get("roll_interval", 2.0))
	_timer.timeout.connect(on_roll)
	add_child(_timer)


static func _cfg() -> Dictionary:
	return GameConfig.section("world.trees")


func start_wave() -> void:
	spawn_active = true
	if _timer != null:
		_timer.start()


func stop_spawning() -> void:
	spawn_active = false
	if _timer != null:
		_timer.stop()


## Sinks every grown tree back into the ground with the spawn effect reversed,
## and frees every sprout still growing one, so leftovers pay nothing. Called by
## `StageManager` when the stage's boss is killed.
func clear_trees() -> void:
	var trees := _trees_node()
	if trees == null:
		return
	for child in trees.get_children():
		if child is Enemy:
			TreeSprout.despawn(child)
		else:
			child.queue_free()


## One roll of the timer: at most one tree, and only while the wave spawns.
func on_roll() -> void:
	if spawn_active and rng.randf() < spawn_chance:
		start_sprout(_pick_position())


## Plays a `TreeSprout` at `at` and grows the tree when it finishes. The sprout
## lives in the trees container, so `clear_trees()` cancels a tree still on its
## way: a freed sprout never emits `sprouted`.
func start_sprout(at: Vector2) -> TreeSprout:
	var trees := _trees_node()
	if trees == null:
		return null
	var sprout := TreeSprout.play(trees, at, sprout_time, _sprout_radius)
	sprout.sprouted.connect(func(spot: Vector2) -> void: TreeSprout.grow_in(spawn_tree(spot)))
	return sprout


func spawn_tree(spawn_position: Vector2) -> Enemy:
	var tree := tree_scene.instantiate() as Enemy
	tree.global_position = spawn_position
	var sprite := tree.get_node("Node2D/Sprite2D") as Sprite2D
	if not textures.is_empty():
		sprite.texture = textures[rng.randi_range(0, textures.size() - 1)]
	sprite.flip_h = rng.randf() < 0.5
	var health := float(_cfg().get("health", 20.0)) * (1.0 + EnemySpawner.health_bonus(StageManager.stage_of(self)))
	tree.get_node("Stats").set_base_stat("health", health)
	_trees_node().add_child(tree)
	# Out of the monster group: wave-end checks, bounty marks and mines are for enemies.
	tree.remove_from_group("enemies")
	tree.event_manager.subscribe("on_death", _on_tree_died)
	return tree


func _on_tree_died(event: Dictionary) -> void:
	var tree := event.get("self") as Node2D
	if is_instance_valid(character) and character.stats != null:
		var coins := rng.randi_range(int(_cfg().get("coins_min", 3)), int(_cfg().get("coins_max", 6)))
		Wallet.earn(character, Wallet.coins_for(character, float(coins)), "tree")
	# Deferred: the death lands inside a physics callback, where adding areas errors.
	call_deferred("_drop_loot", tree.global_position)


func _drop_loot(at: Vector2) -> void:
	var pickups := get_node_or_null("../../Nodes/pickups")
	if pickups == null:
		return
	var heal := heal_scene.instantiate() as Node2D
	heal.global_position = at
	pickups.add_child(heal)
	if item_factory != null and rng.randf() < item_drop_chance:
		var pickup := pickup_scene.instantiate()
		pickup.global_position = at
		pickup.item = item_factory.get_item_from_pool_or_generate()
		pickups.add_child(pickup)


## A random spot in the arena at least `trees.min_player_distance` from the
## player, so a tree never lands on top of them. Without an arena, a point on
## that ring around the player.
func _pick_position() -> Vector2:
	var cfg := _cfg()
	var min_distance := float(cfg.get("min_player_distance", 250.0))
	var origin := character.global_position if is_instance_valid(character) else Vector2.ZERO
	var arena := get_tree().get_first_node_in_group("arena") as Arena
	if arena == null:
		return origin + Vector2.RIGHT.rotated(rng.randf() * TAU) * min_distance
	var margin := float(cfg.get("arena_margin", 120.0))
	var spot := arena.get_random_point_inside(margin)
	for _attempt in int(cfg.get("spawn_attempts", 10)):
		if spot.distance_to(origin) >= min_distance:
			break
		spot = arena.get_random_point_inside(margin)
	return spot


func _trees_node() -> Node:
	return get_node_or_null("../../Nodes/Trees")
