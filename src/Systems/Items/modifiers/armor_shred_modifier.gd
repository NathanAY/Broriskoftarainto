extends BaseModifier

## Weapon-class Spray tier 6: hits tear armor off the target for a while.
##
## One `Debuff` node per target is kept alive instead of spawning one per bullet:
## an SMG would otherwise strip a body's whole armor in a fraction of a second.
## Another hit while the debuff is live only refreshes its timer.
##
## Uses the shared `Debuff` bookkeeping, so the stat is removed on expiry and the
## target's own HUD can show it like any other debuff.

@export var display_name: String = "Armor Shred"
@export_multiline var tooltip_text: String = "Hits shred armor for a short time."
@export var trigger_event: String = "on_hit"

## Armor removed while the shred lasts.
@export var shred_amount: float = 2.0
## Seconds the shred lasts; another hit refreshes it.
@export var shred_duration: float = 2.0

## target instance id -> live `Debuff`, so a burst of hits refreshes one shred.
var _active: Dictionary = {}


func get_tooltip_stats() -> String:
    return "Shreds %s armor for %ss" % [
        ItemTooltip.format_value(shred_amount),
        ItemTooltip.format_value(shred_duration)]


func attachEventManager(em: Node):
    _cache_holder(em)
    _subscribe(trigger_event, Callable(self, "_on_hit"))


func _on_hit(event: Dictionary) -> void:
    var ctx := event.get("damage_context") as DamageContext
    if ctx == null or not is_instance_valid(ctx.target):
        return
    var target: Node = ctx.target
    if target.get_node_or_null("Stats") == null:
        return

    var key := target.get_instance_id()
    var existing: Debuff = _active.get(key)
    if is_instance_valid(existing):
        if existing.timer != null:
            existing.timer.start()
        return

    var instance := Debuff.new()
    instance.setup(holder, target, {"armor": {"flat": -shred_amount}}, shred_duration,
            self, display_name, get_tooltip_stats())
    target.add_child(instance)
    _active[key] = instance
