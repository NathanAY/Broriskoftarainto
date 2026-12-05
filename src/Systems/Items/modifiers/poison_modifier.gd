extends BaseModifier

# Preload the PoisonEffect script (change path if you saved it elsewhere)
const _PoisonEffect = preload("res://src/Systems/Items/Buffs/poison_effect.gd")

@export var display_name: String = "Poison"
@export var trigger_event: String = "on_hit"

@export var poison_chance: float = 0.9993
@export var duration: float = 3.0
@export var tick_interval: float = 1.0
@export var max_stacks: int = 500
@export var damage_per_stack: float = 0.5 # +50% tick damage per stack

## Scales the tick damage taken from the triggering hit's damage_context.
## 1.0 = 100% of the hit's base damage, 2.0 = 200% (twice the weapon damage).
@export var damage_multiplier: float = 1.0

## Poison damage per tick equals `damage_multiplier` of the triggering hit's base
## damage, then grows by `damage_per_stack` for every extra modifier stack.
func get_tooltip_stats() -> String:
    var pct := int(round(damage_multiplier * 100.0))
    return "Poison: %d%% of hit damage per tick, %ss" % [pct, str(duration)]

func attachEventManager(em: Node):
    _cache_holder(em)
    # subscribe to on_hit (so poison is applied only on successful hits)
    _subscribe(trigger_event, Callable(self, "_on_hit"))

func _on_hit(event: Dictionary) -> void:
    var ctx := event.get("damage_context") as DamageContext
    var body: Node = ctx.target if ctx else null
    if not is_instance_valid(body):
        return
    if not body.has_node("Health"):
        return

    # chance roll
    if randf() > poison_chance:
        return

    var health_node = body.get_node("Health")
    # Check existing PoisonEffect on the Health node
    var existing: PoisonEffect = health_node.get_node_or_null("PoisonEffect")
    var hit_damage := float(event["damage_context"].base_amount) * damage_multiplier
    var base_damage := hit_damage * (1.0 + (damage_per_stack * (_active_stacks() - 1)))
    if existing:
        # All poison sources on a target share one `PoisonEffect`, so a source
        # with a higher cap (the Ward set bonus) must raise the live cap, or its
        # extra stacks would never be reachable once another source applied first.
        existing.max_stacks = maxi(existing.max_stacks, max_stacks)
        existing.add_poison()
    else:
        var p = PoisonEffect.new()
        p.name = "PoisonEffect"
        health_node.add_child(p)
        p.tick_interval = tick_interval
        p.duration = duration
        p.max_stacks = max_stacks
        p.source = holder
        p.start_effect(health_node, base_damage, duration, tick_interval, max_stacks, holder)