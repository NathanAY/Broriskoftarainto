# The Gunner holds a firing distance. Once it has stopped it must not creep
# after a target that drifts only slightly farther away: that made it step,
# stop, step, which read as lag.
class_name ChaseDistanceMovementBehaviourTest
extends GdUnitTestSuite

const GUNNER_SCENE := "res://src/Systems/enemies/EnemyGunner.tscn"

var _root: Node2D = null


func after_test() -> void:
    if is_instance_valid(_root):
        _root.free()


func _make_gunner() -> Dictionary:
    _root = Node2D.new()
    add_child(_root)
    var enemy: Enemy = load(GUNNER_SCENE).instantiate()
    _root.add_child(enemy)
    enemy.set_physics_process(false)
    var target := Node2D.new()
    _root.add_child(target)
    enemy.set_target_position(target)
    enemy.global_position = Vector2.ZERO
    return {"enemy": enemy, "behaviour": enemy.get_node("MovementBehaviour"), "target": target}


func _velocity_at(ctx: Dictionary, dist: float) -> Vector2:
    var enemy: Enemy = ctx["enemy"]
    (ctx["target"] as Node2D).global_position = Vector2(dist, 0)
    (ctx["behaviour"] as MovementBehaviour).process_movement(enemy, 0.016)
    return enemy.velocity


func test_a_holding_gunner_ignores_a_target_that_drifts_just_past_its_stop_distance() -> void:
    var ctx := _make_gunner()
    var stop: float = ctx["behaviour"].stop_distance
    var resume: float = ctx["behaviour"].resume_distance()
    assert_float(resume).is_greater(stop)

    assert_vector(_velocity_at(ctx, stop - 1.0)).is_equal(Vector2.ZERO)
    # Inside the gap: still holding.
    assert_vector(_velocity_at(ctx, (stop + resume) / 2.0)).is_equal(Vector2.ZERO)
    # Past the gap: walks at the target again.
    assert_float(_velocity_at(ctx, resume + 1.0).x).is_greater(0.0)
    # Back inside the gap on the way in: keeps walking until it reaches stop_distance.
    assert_float(_velocity_at(ctx, (stop + resume) / 2.0).x).is_greater(0.0)
    assert_vector(_velocity_at(ctx, stop - 1.0)).is_equal(Vector2.ZERO)
