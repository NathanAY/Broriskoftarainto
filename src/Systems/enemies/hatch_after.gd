# Turns its owner into another enemy after `egg_layer.hatch_time` seconds. An
# optional child of the enemy scene, like `SplitOnDeath`: the egg is an ordinary
# enemy (it counts in the enemy container, takes damage, drops loot), and this
# node is the only part that knows it hatches.
#
# The last `egg_layer.hatch_telegraph` seconds swell and shake the owner's
# visual. A killed egg never hatches. A hatching egg frees itself with no death
# event, so it pays no kill reward.
extends Node
class_name HatchAfter

## What comes out. Set on the node's scene instance.
@export var hatchling_scene: PackedScene

var _elapsed: float = 0.0
var _hatched: bool = false


func _ready() -> void:
	var bus := get_parent().get_node_or_null("EventManager") as EventManager
	if bus != null:
		bus.subscribe("on_death", Callable(self, "_on_owner_died"))


func _on_owner_died(_event: Dictionary) -> void:
	set_process(false)


func _process(delta: float) -> void:
	_elapsed += delta
	var cfg := GameConfig.section("enemies.egg_layer")
	var hatch_time := float(cfg.get("hatch_time", 6.0))
	var telegraph := float(cfg.get("hatch_telegraph", 1.0))
	if _elapsed >= hatch_time:
		_hatch()
	elif _elapsed >= hatch_time - telegraph:
		_telegraph((_elapsed - (hatch_time - telegraph)) / maxf(telegraph, 0.001))


## Swells and shakes the visual container, more the closer the hatch is.
func _telegraph(progress: float) -> void:
	var visual := get_parent().get_node_or_null("Node2D") as Node2D
	if visual == null:
		return
	var swell := float(GameConfig.section("enemies.egg_layer").get("hatch_swell", 0.25))
	visual.position = Vector2(sin(_elapsed * 60.0), 0.0) * 4.0 * progress
	visual.scale = Vector2.ONE * (1.0 + swell * progress) * _base_scale(visual)


func _base_scale(visual: Node2D) -> float:
	if not visual.has_meta("hatch_base_scale"):
		visual.set_meta("hatch_base_scale", visual.scale.x)
	return float(visual.get_meta("hatch_base_scale"))


func _hatch() -> void:
	if _hatched:
		return
	_hatched = true
	set_process(false)
	var egg := get_parent() as Enemy
	var container := egg.get_parent() if egg != null else null
	if hatchling_scene == null or container == null:
		return
	var hatchling := hatchling_scene.instantiate() as Enemy
	hatchling.global_position = egg.global_position
	hatchling.set_target_position(egg.target)
	EnemySpawner.apply_damage_dealt_multiplier(hatchling)
	container.add_child(hatchling)
	egg.remove_from_group("enemies")
	egg.queue_free()
