extends BaseModifier

var explosion_scene := preload("res://src/Scenes/Explosion.tscn")
var bomb_scene := preload("res://src/Scenes/Bomb.tscn") # optional, for visuals

## Blast radius in meters (64 px); `Explosion` converts at its own boundary.
var explosion_radius := 0.21
var explosion_damage := 0.3 #30% of initional damage
var detonation_delay := 3.0

@export var display_name: String = "Bomb"
@export var trigger_event: String = "on_hit"
@export var bonus_per_stack: float = 0.2 # +20% explosion damage per stack

var _tag = "bomb_modifier"

func get_tooltip_stats() -> String:
    return "Bomb explodes for %d%% of hit damage after %ss" % [int(round(explosion_damage * 100.0)), str(detonation_delay)]

## Base blast radius in meters; the card prints it with the holder's scaled value in brackets.
func tooltip_explosion_radius() -> float:
    return explosion_radius

func attachEventManager(em: Node):
    _cache_holder(em)
    event_manager.subscribe(trigger_event, Callable(self, "_on_hit"))

func _on_hit(event: Dictionary):
    var ctx: DamageContext = event.get("damage_context")
    if not ctx or not ctx.target:
        return
    if ctx.tags.has(_tag):
        return
    _attach_bomb(ctx.target, ctx.final_amount)

func _attach_bomb(target: Node, damage: float):
    # ensure target has a place to attach
    if not is_instance_valid(target):
        return

    var bomb_visual = bomb_scene.instantiate()
    target.add_child(bomb_visual)
    var position: Vector2 = target.global_position
    position.x = position.x + randi_range(-20, 20)
    position.y = position.y + randi_range(-20, 20)
    bomb_visual.global_position = position

    # create a timer to detonate
    var timer = Timer.new()
    timer.one_shot = true
    timer.wait_time = detonation_delay
    timer.connect("timeout", Callable(self, "_detonate").bind(target, damage, bomb_visual, timer))
    add_child(timer)
    timer.start()

# Untyped on purpose: the target can die during the fuse, and a typed Node parameter rejects
# a freed object before this body runs, so the validity checks below would never be reached.
func _detonate(target, damage: int, bomb_visual, timer):
    if bomb_visual and is_instance_valid(bomb_visual):
        bomb_visual.queue_free()
    timer.queue_free()

    if not is_instance_valid(target):
        return

    var stacks_multiplier = 1.0 + (bonus_per_stack * (_active_stacks() - 1))# +20% per stack
    # spawn explosion at target position
    var explosion: Explosion = explosion_scene.instantiate()
    explosion.attachEventManager(event_manager)
    explosion.damage_tags.append(_tag)
    explosion.global_position = target.global_position
    explosion.radius = explosion_radius
    explosion.damage = damage * explosion_damage * stacks_multiplier
    get_tree().current_scene.add_child(explosion)