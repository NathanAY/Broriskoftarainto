# Walks at the target until it is within `stop_distance`, then holds. It only
# starts walking again once the target is past `resume_distance()`, a bit
# farther out. With a single cutoff, a target circling just outside the stop
# distance flipped the enemy between walking and idle every frame, which
# looked like stuttering steps.
extends MovementBehaviour

@export var target: NodePath
@export var stop_distance: float = 200.0

var _holding := false


## How far the target has to get before a holding enemy walks again.
func resume_distance() -> float:
    return stop_distance * 1.1


func process_movement(creature_self: CharacterBody2D, _delta: float) -> void:
    var node = creature_self.target
    if not node: return

    var target_pos = node.global_position
    var dist = creature_self.global_position.distance_to(target_pos)

    if dist <= stop_distance:
        _holding = true
    elif dist > resume_distance():
        _holding = false

    if _holding:
        creature_self.velocity = Vector2.ZERO
        creature_self.anim_player.play("idle")
    else:
        var direction = (target_pos - creature_self.global_position).normalized()
        creature_self.velocity = direction * creature_self.stats.get_movement_speed_px()
        creature_self.anim_player.play("move")
        creature_self.sprite.flip_h = direction.x < 0
