extends BaseModifier

## Weapon-class Brawl tier 6: hits hold the target still for a moment.
##
## Implemented as a temporary `movement_speed` debuff sized to cancel the
## target's current speed, reusing the shared `Debuff` expiry bookkeeping. One
## debuff per target is refreshed by later hits, so a fast weapon cannot stack
## the target into negative speed.
##
## It stops movement, not attacks: a stunned body can still fire or hurt what is
## already touching it. That is the part of "stun" the movement system exposes
## without a per-enemy state machine.

@export var display_name: String = "Stun"
@export_multiline var tooltip_text: String = "Hits stun the target for a short time."
@export var trigger_event: String = "on_hit"

## Seconds the target is held still; another hit refreshes it.
@export var stun_duration: float = 0.4

## target instance id -> live `Debuff`.
var _active: Dictionary = {}


func get_tooltip_stats() -> String:
    return "Stuns for %ss" % ItemTooltip.format_value(stun_duration)


func attachEventManager(em: Node):
    _cache_holder(em)
    _subscribe(trigger_event, Callable(self, "_on_hit"))


func _on_hit(event: Dictionary) -> void:
    var ctx := event.get("damage_context") as DamageContext
    if ctx == null or not is_instance_valid(ctx.target):
        return
    var target: Node = ctx.target
    var target_stats := target.get_node_or_null("Stats") as Stats
    if target_stats == null:
        return

    var key := target.get_instance_id()
    var existing: Debuff = _active.get(key)
    if is_instance_valid(existing):
        if existing.timer != null:
            existing.timer.start()
        return

    var speed := target_stats.get_stat("movement_speed")
    if speed <= 0.0:
        return
    var instance := Debuff.new()
    instance.setup(holder, target, {"movement_speed": {"flat": -speed}}, stun_duration,
            self, display_name, get_tooltip_stats())
    target.add_child(instance)
    _active[key] = instance
