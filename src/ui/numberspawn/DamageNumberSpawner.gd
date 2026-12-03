extends Node
class_name DamageNumberSpawner

const CRIT_COLOR := Color(1.0, 0.55, 0.1)   # orange: a crit with no element tag
const POISON_COLOR := Color(0, 1, 0)
const EXPLOSION_COLOR := Color.YELLOW

@export var event_manager: EventManager
@export var damage_number_scene: PackedScene   # assign DamageNumber.tscn in inspector
var spawn_offset: float = 20.0         # max random horizontal/vertical jitter

func _ready() -> void:
    event_manager.subscribe("after_deal_damage", Callable(self, "_show_damage"))

## Text colour for one hit. Element tags win over a crit, so a crit on poison
## stays green and a crit on an explosion stays yellow; only untagged crits go orange.
static func colour_for(tags: Array[String], is_crit: bool, base: Color) -> Color:
    if tags.has("explosion"):
        return EXPLOSION_COLOR
    if tags.has("poison"):
        return POISON_COLOR
    if is_crit:
        return CRIT_COLOR
    return base

func _spawn_parent() -> Node:
    var scene: Node = get_tree().current_scene
    if scene:
        return scene
    return get_parent()

func _show_damage(event: Dictionary) -> void:
    var ctx: DamageContext = event["damage_context"]
    var damage = ctx.final_amount + ctx.energy_shield_absorbed
    if is_zero_approx(damage):
        return   # a hit that deals nothing floats no "0"
    var body = ctx.target
    var dmg_num: FloatingNumber = damage_number_scene.instantiate()
    _spawn_parent().add_child(dmg_num)
    var random_offset = Vector2(
        randf_range(-spawn_offset, spawn_offset),
        randf_range(-spawn_offset, spawn_offset) - 10 # bias upward
    )
    dmg_num.color = colour_for(ctx.tags, ctx.is_crit, dmg_num.color)
    dmg_num.global_position = body.global_position + random_offset
    dmg_num.show_damage(damage, ctx.is_crit)
