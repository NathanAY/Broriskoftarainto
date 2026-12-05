extends BaseModifier

## Death Aura legendary: a poisoned enemy that dies passes part of its poison
## on to the bodies around it.
##
## It subscribes straight to `on_kill` instead of `_subscribe` on purpose. The
## kill that matters is usually a poison tick, and a tick's `DamageContext`
## carries no weapon, so the bound-weapon guard would reject exactly the deaths
## this trait exists for. The node is still attached and detached with the aura,
## so it is only live while that weapon is equipped.
##
## A spread can seed the next death, so a pack can chain - each generation is
## `stack_fraction` of the last, which lets the chain decay on its own.

@export var display_name: String = "Poison Spread"
@export_multiline var tooltip_text: String = "Poisoned enemies spread their stacks to nearby enemies on death."

## Share of the dying enemy's stacks each nearby enemy gains.
@export var stack_fraction: float = 0.5
## Spread radius in meters; converted at the boundary.
@export var radius: float = 1.5


func get_tooltip_stats() -> String:
    return "Poisoned enemies spread %d%% of their stacks on death (%s m)" % [
        roundi(stack_fraction * 100.0), ItemTooltip.format_value(radius)]


func attachEventManager(em: Node) -> void:
    _cache_holder(em)
    event_manager.subscribe("on_kill", Callable(self, "_on_kill"))


func _on_kill(event: Dictionary) -> void:
    if not is_instance_valid(holder):
        return
    var ctx := event.get("damage_context") as DamageContext
    if ctx == null or not is_instance_valid(ctx.target) or not (ctx.target is Node2D):
        return
    var health := ctx.target.get_node_or_null("Health")
    if health == null:
        return
    var dead: PoisonEffect = health.get_node_or_null("PoisonEffect")
    if dead == null:
        return
    var spread_stacks := int(floor(dead.stacks * stack_fraction))
    if spread_stacks <= 0:
        return

    var center := (ctx.target as Node2D).global_position
    var reach := Stats.meters_to_px(radius)
    for enemy in get_tree().get_nodes_in_group("enemies"):
        if enemy == ctx.target or not (enemy is Node2D):
            continue
        if (enemy as Node2D).global_position.distance_to(center) > reach:
            continue
        var target_health := enemy.get_node_or_null("Health")
        if target_health != null:
            _apply_poison(target_health, dead, spread_stacks)


## Adds `amount` stacks to `target_health`'s poison, reusing the target's own
## effect when it already has one so two sources keep sharing its damage and cap.
func _apply_poison(target_health: Node, dead: PoisonEffect, amount: int) -> void:
    var existing: PoisonEffect = target_health.get_node_or_null("PoisonEffect")
    if existing != null:
        for i in amount:
            existing.add_poison()
        return
    var poison := PoisonEffect.new()
    poison.name = "PoisonEffect"
    target_health.add_child(poison)
    poison.start_effect(target_health, dead.damage_per_tick, dead.duration,
            dead.tick_interval, dead.max_stacks, holder)
    for i in amount - 1:
        poison.add_poison()
