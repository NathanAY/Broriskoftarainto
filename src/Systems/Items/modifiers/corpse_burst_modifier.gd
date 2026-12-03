extends BaseModifier

## A kill makes the corpse burst: an explosion of item damage where the enemy died.
## See docs/plans/modifier-ideas.md §15.1.
##
## The burst's kills never burst again. The item-chain rule (`BaseModifier._guard_event`) already
## makes this modifier ignore every hit it dealt or caused, so a corpse chain cannot start and the
## idea's depth cap is not needed.

@export var display_name: String = "Corpse Burst"

var explosion_scene := preload("res://src/Scenes/Explosion.tscn")
var modifier_meta := "spawned_by_CorpseBurstModifier"


func attachEventManager(em: EventManager):
	_cache_holder(em)
	_subscribe("on_kill", Callable(self, "_on_kill"))


func get_tooltip_stats() -> String:
	return "Killed enemies burst (+%d%% damage per extra stack).\nThe burst deals %sx item damage." % [
		roundi(_setting("bonus_per_stack", 0.5) * 100.0), str(_damage_fraction())]


func crit_section() -> String:
	return "modifiers.corpse_burst"


## Share of `item_damage` the burst deals; the card turns it into a number.
func tooltip_item_damage_fraction() -> float:
	return _damage_fraction()


func _on_kill(event: Dictionary) -> void:
	var ctx := event["damage_context"] as DamageContext
	if stats == null or ctx == null or not is_instance_valid(ctx.target) or not (ctx.target is Node2D):
		return
	# Position and damage are read now: the corpse is gone by the time the deferred spawn runs.
	var stack_scale := 1.0 + _setting("bonus_per_stack", 0.5) * (_active_stacks() - 1)
	var damage := stats.get_stat("item_damage") * _damage_fraction() * stats.get_stat("damage") * stack_scale
	call_deferred("_spawn_burst", (ctx.target as Node2D).global_position, damage, Damage.causes_of(ctx))


func _spawn_burst(at: Vector2, damage: float, causes: Array[BaseModifier]) -> void:
	if not is_instance_valid(holder):
		return
	var explosion: Explosion = explosion_scene.instantiate()
	explosion.attachEventManager(event_manager)
	explosion.radius = _radius()
	explosion.damage = damage
	explosion.item_effect = self
	explosion.causes = causes
	explosion.set_meta(modifier_meta, true)
	var world: Node = get_tree().current_scene if get_tree().current_scene else get_tree().root
	world.add_child(explosion)
	explosion.global_position = at


func _radius() -> float:
	return _setting("radius", 0.3)


func _damage_fraction() -> float:
	return _setting("damage_fraction", 1.0)


func _setting(key: String, fallback: float) -> float:
	return float(GameConfig.section("modifiers.corpse_burst").get(key, fallback))


## Base blast radius in meters; the card prints it with the holder's scaled value in brackets.
func tooltip_explosion_radius() -> float:
	return _radius()
