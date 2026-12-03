extends Node2D
class_name SpinningShuriken

@export var orbit_center: Node2D

## Distance from the centre the shuriken travels, in **meters** (the unit the
## spawning modifier configures). Converted to pixels only where it places the
## shuriken, since a `Vector2` offset is pixels.
@export var orbit_radius: float = 0.2
## Where the shuriken sits on its orbit, in degrees. The spawning modifier sets it every
## frame, so the whole ring turns together and each shuriken keeps its spacing.
@export var orbit_angle := 0.0
@export var damage := 3.0

@onready var area: Area2D = $Area2D
@onready var collision_shape: CollisionShape2D = $Area2D/CollisionShape2D

var event_manager: EventManager
## The spawning modifier, credited with the shuriken's damage so its item shows it.
var source_modifier: BaseModifier
## The modifiers whose hits led to this shuriken (see DamageContext.causes).
var causes: Array[BaseModifier] = []
var ignore_groups: Array[StringName] = []
## One of these clips plays for each enemy the shuriken touches. Set by the spawning modifier.
var hit_sounds: Array[AudioStream] = []
var overlapping_bodies: Array = []
var modifier_meta := "spawned_by_SpinningShuriken"
## Seconds until the shuriken expires. The spawning modifier sets it; a hit at its cap
## resets the oldest shuriken's value instead of spawning a new shuriken.
var life_left: float = INF

func _ready():
    if area:
        area.body_entered.connect(_on_body_entered)
        area.body_exited.connect(_on_body_exited)

func _process(delta: float):
    if not is_instance_valid(orbit_center):
        queue_free()
        return

    life_left -= delta
    if life_left <= 0.0:
        queue_free()
        return

    var angle_rad = deg_to_rad(orbit_angle)
    var center_pos = orbit_center.global_position
    var offset := Vector2(cos(angle_rad), sin(angle_rad)) * Stats.meters_to_px(orbit_radius)
    global_position = center_pos + offset

    # Deal contact damage every frame
    _deal_contact_damage()

func _on_body_entered(body: Node):
    if not body:
        return
    if body in overlapping_bodies:
        return
    for group in ignore_groups:
        if body.is_in_group(group):
            return true
    overlapping_bodies.append(body)

func _on_body_exited(body: Node):
    if not body:
        return
    overlapping_bodies.erase(body)

func _deal_contact_damage():
    if overlapping_bodies.is_empty():
        return

    for body in overlapping_bodies:
        if not is_instance_valid(body):
            continue

        var ctx := DamageContext.new()
        ctx.source = orbit_center
        ctx.target = body
        ctx.base_amount = damage
        ctx.final_amount = damage
        ctx.tags.append(modifier_meta)
        ctx.item_effect = source_modifier
        ctx.causes = causes
        Damage.deal(ctx, event_manager)
        SoundManager.play(hit_sounds.pick_random(), float(GameConfig.section("modifiers.spinning_shurikens").get("hit_sound_db", -20.0)), 0.0)
    overlapping_bodies.clear()
