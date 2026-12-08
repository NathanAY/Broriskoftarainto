extends BaseModifier

@export var display_name: String = "Projectile Bounce"
@export var trigger_event: String = "on_attack"

## Extra targets per stack. The default is a tuned number, so it lives in
## game_config.json (`modifiers.projectile_bounce`); a weapon `.tres` or class
## tier that declares `bounce` applies its own value after construction.
@export var max_bounces: int = 3

func _init() -> void:
    max_bounces = int(GameConfig.section("modifiers.projectile_bounce").get("max_bounces", max_bounces))

## How far (in meters) a bounce may search for its next target. The behavior
## node converts it at the point it queries the selector.
@export var bounce_range: float = 3.33

func get_tooltip_stats() -> String:
    return "Bounces to %d extra targets per stack" % max_bounces

## The card states the bounce count as a stat row, the way the regen modifiers
## state their rate, instead of effect prose that repeats the same number.
func tooltip_stat() -> Dictionary:
    return {"stat_name": "projectile_bounce", "value": max_bounces}

func attachEventManager(em: EventManager):
    _cache_holder(em)
    _publish_bounce_count()
    # `_subscribe` rather than `em.subscribe`: it wraps the listener in the
    # bound-weapon / bound-class guard, so a set-bonus bounce only reaches shots
    # from the class that earned it.
    _subscribe(trigger_event, Callable(self, "_on_attack"))

## Publish the total bounce count for the holder, so the stat panels list it.
## `_active_stacks()` is the same multiplier `_on_attack`'s loop applies, so the
## panel and the behaviors cannot disagree.
func _publish_bounce_count() -> void:
    _publish_stat_value("projectile_bounce", float(max_bounces * _active_stacks()))

func _on_stacks_changed() -> void:
    _publish_bounce_count()

func _on_attack(data: Dictionary):
    if !data.has("projectile"):
        return
    var projectile: Projectile = data["projectile"]

    var active_count = _active_stacks()
    for i in range(active_count):
        var bounce = preload("res://src/Systems/weapon/projectile_bounce_behavior.gd").new()
        bounce.holder = holder
        bounce.max_bounces = max_bounces
        bounce.bounce_range = bounce_range
        bounce.target_selector = data.get("weapon", null).target_selector if data.has("weapon") else null
        projectile.add_child(bounce)
