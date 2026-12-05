extends BaseModifier

## Weapon-class Precision tier 6: a crit blasts the area around what it hit.
##
## Unlike `explosive_shot`, this fires only for `DamageContext.is_crit` and for
## any weapon type, so a melee Fist crit explodes as well as a Pistol's. The blast
## is secondary damage (no `weapon`), so it cannot re-enter the crit path or
## trigger this modifier again.

@export var display_name: String = "Crit Explosion"
@export_multiline var tooltip_text: String = "Crits explode, dealing area damage."
@export var trigger_event: String = "on_hit"

## Share of the triggering crit's damage the blast deals.
@export var damage_fraction_of_hit: float = 0.2

## Blast radius in meters; `Explosion` converts and scales it.
var explosion_radius: float = 0.21

const EXPLOSION_SCENE := preload("res://src/Scenes/Explosion.tscn")


func get_tooltip_stats() -> String:
    return "Crits explode for %d%% of hit damage" % int(round(damage_fraction_of_hit * 100.0))


func tooltip_explosion_radius() -> float:
    return explosion_radius


func attachEventManager(em: Node):
    _cache_holder(em)
    _subscribe(trigger_event, Callable(self, "_on_hit"))


func _on_hit(event: Dictionary) -> void:
    var ctx := event.get("damage_context") as DamageContext
    if ctx == null or not ctx.is_crit:
        return
    var base_damage := maxf(ctx.base_amount, ctx.final_amount) * damage_fraction_of_hit
    call_deferred("_spawn_explosion", _blast_position(ctx), base_damage)


## Where the blast lands: the body that was hit, else the projectile that hit it,
## else the holder.
func _blast_position(ctx: DamageContext) -> Vector2:
    if ctx.target is Node2D and is_instance_valid(ctx.target):
        return (ctx.target as Node2D).global_position
    if ctx.source is Node2D and is_instance_valid(ctx.source):
        return (ctx.source as Node2D).global_position
    if holder is Node2D and is_instance_valid(holder):
        return (holder as Node2D).global_position
    return Vector2.ZERO


func _spawn_explosion(position: Vector2, base_damage: float) -> void:
    if not is_instance_valid(event_manager):
        return
    var explosion: Explosion = EXPLOSION_SCENE.instantiate()
    explosion.attachEventManager(event_manager)
    explosion.global_position = position
    explosion.radius = explosion_radius
    explosion.damage = base_damage
    get_tree().current_scene.add_child(explosion)
