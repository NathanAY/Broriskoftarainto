# The role changes of the horde/special rework that are about stats, not spawning.
class_name EnemyRosterRolesTest
extends GdUnitTestSuite

const DIR := "res://src/Systems/enemies/"


func _hit(enemy: Enemy, amount: float, from: Vector2) -> float:
    var source: Node2D = auto_free(Node2D.new())
    add_child(source)
    source.global_position = from
    var health := enemy.get_node("Health") as Health
    var ctx := DamageContext.new()
    ctx.source = source
    ctx.target = enemy
    ctx.base_amount = amount
    ctx.final_amount = amount
    ctx.tags.append("melee")
    var before_hp := health.current_health
    health.apply_damage(ctx)
    return before_hp - health.current_health


## Armor is the whole defence: a hit from the front and one from behind both land
## reduced by the same armor step, and no front arc zeroes any of them.
func test_shieldbearer_armor_reduces_hits_from_every_side() -> void:
    var enemy: Enemy = auto_free(load(DIR + "EnemyShieldbearer.tscn").instantiate())
    add_child(enemy)
    enemy.stats.set_base_stat("health", 1000.0)
    enemy.get_node("Health").current_health = 1000.0
    enemy.get_node("Health").max_health = 1000.0
    var expected := 10.0 * Damage.armor_multiplier(enemy.stats.get_stat("armor"))

    assert_bool(enemy.get_node_or_null("FrontShield") == null).is_true()
    for from in [Vector2(300, 0), Vector2(-300, 0), Vector2(0, 300)]:
        assert_float(_hit(enemy, 10.0, from)).is_equal_approx(expected, 0.001)
    assert_float(expected).is_less(10.0)


## The Gunner shoots from `stop_distance`, so its weapon has to reach that far.
func test_gunner_weapon_reaches_its_stop_distance() -> void:
    var enemy: Enemy = auto_free(load(DIR + "EnemyGunner.tscn").instantiate())
    var weapon: BaseWeapon = (enemy.get_node("WeaponHolder").weapons[0]) as BaseWeapon
    var behaviour := enemy.get_node("MovementBehaviour")
    assert_float(weapon.get_range_px()).is_greater_equal(behaviour.stop_distance)
