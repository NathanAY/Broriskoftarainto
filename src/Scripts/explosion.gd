extends Area2D
class_name Explosion

## Blast radius in **meters**, the unit a designer authors and the tooltip would
## show. `get_radius_px()` is the only pixel form - the collision shape and the
## particle burst both take it, so neither can drift from the authored number.
@export var radius: float = 0.33
@export var damage: float = 10

## How long the blast **damages**, in seconds. The `CollisionShape2D` is switched
## off the moment this elapses, so a lingering explosion cannot go on hurting
## things that walk into the smoke.
@export var duration: float = 0.15

## How long the node stays alive to play its visual, in seconds. Longer than
## [member duration] because the burst's smoke outlives the flash; the node
## exists only because it is the burst's parent.
@export var visual_duration: float = 0.9

var time_passed: float = 0.0
var damage_tags: Array[String] = []

## Set when the blast is an item's own damage (Corpse Burst): the hit is credited to
## that item, crits from its numbers, and the modifiers in `causes` ignore it
## (see `DamageContext.item_effect` and `.causes`).
var item_effect: BaseModifier = null
var causes: Array[BaseModifier] = []

## The blast visual. Parented to the explosion rather than spawned beside it, so
## the node's own lifetime is what keeps it alive for as long as the particles
## need and not a frame longer.
@export var burst_scene: PackedScene = preload("res://src/Scenes/particles/explosion_burst.tscn")

var event_manager: EventManager = null 
var holder: Node = null
var stats: Stats = null
var _burst: ExplosionBurst = null
var _shape: CollisionShape2D = null

## [member radius] in pixels. A getter rather than a cached field so the shape
## keeps matching after `area_size_multiplier` rewrites `radius` in `_ready`.
func get_radius_px() -> float:
    return Stats.meters_to_px(radius)

## A blast radius in meters as `holder_stats` sees it: the authored radius times
## `area_size_multiplier`. The one place that rule lives, so the blast itself and
## every tooltip that prints its radius cannot disagree.
static func radius_with(base_radius: float, holder_stats: Stats) -> float:
    if not is_instance_valid(holder_stats):
        return base_radius
    return base_radius * holder_stats.get_stat("area_size_multiplier")

func _ready():
    radius = radius_with(radius, stats)
    _shape = get_node_or_null("CollisionShape2D")
    if _shape != null:
        _shape.shape.radius = get_radius_px()
    connect("body_entered", Callable(self, "_on_body_entered"))
    _spawn_burst()

## Plays the blast at the same radius the collision shape took.
##
## `radius` is set after `add_child` by every spawner, and `_ready` is what
## converts it to pixels, so this has to happen in `_ready` rather than in the
## spawner - otherwise the burst would be drawn at the authored radius while the
## damage used the `area_size_multiplier`-scaled one.
func _spawn_burst():
    if burst_scene == null:
        return
    _burst = burst_scene.instantiate() as ExplosionBurst
    if _burst == null:
        return
    _burst.radius = get_radius_px()
    add_child(_burst)
    # The scene's own layer lifetimes are the floor; `visual_duration` only has to
    # cover them. A layer retuned longer in the editor extends the explosion with
    # it rather than getting truncated by a stale number over here.
    visual_duration = maxf(visual_duration, _burst.get_longest_lifetime())

func attachEventManager(em: EventManager):
    event_manager = em
    holder = em.get_parent()
    stats = holder.get_node_or_null("Stats")

## Runs to [member visual_duration], not [member duration]: the blast visual's
## smoke lives well past the damage window, and the node has to stay parented
## to it until then.
func _process(delta: float):
    time_passed += delta
    if time_passed >= duration and _shape != null and not _shape.disabled:
        _shape.set_deferred("disabled", true)
    if time_passed >= maxf(duration, visual_duration):
        queue_free()

func _on_body_entered(body: Node):
    # The blast never hurts whoever fired it (a shotgun's explosive shot at point-blank range).
    if body == holder:
        return
    if body.has_node("Health"):
        do_damage(body)
    else:
        print("Explosion.gd: Body has no Health node!")

func do_damage(body):
    var ctx = DamageContext.new()
    ctx.source = self
    ctx.target = body
    ctx.base_amount = damage
    ctx.final_amount = damage
    ctx.tags.append("explosion")
    ctx.tags.append_array(damage_tags)
    ctx.item_effect = item_effect if is_instance_valid(item_effect) else null
    ctx.causes = causes
    Damage.deal(ctx, event_manager)
