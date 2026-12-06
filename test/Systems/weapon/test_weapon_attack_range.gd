extends GdUnitTestSuite
## A weapon's reach is its own authored `weapon_range`, and the holder's
## `attack_range_multiplier` scales it. Expectations are derived from the weapon
## under test, never from a `.tres` balance number.

const PISTOL_WEAPON := "res://src/Resources/weapons/Pistol.tres"


func _make_stats() -> Stats:
    var event_manager := EventManager.new()
    var stats := Stats.new()
    stats.event_manager = event_manager
    stats.add_child(event_manager)
    return auto_free(stats)


func test_attack_range_multiplier_scales_the_reach_the_targets_are_found_with() -> void:
    var weapon: BaseWeapon = load(PISTOL_WEAPON).duplicate()
    var stats := _make_stats()
    weapon.stats = stats
    var base_px := weapon.get_range_px()

    stats.set_base_stat("attack_range_multiplier", 2.0)

    # get_range_px is what the target scan measures against, so it must follow the stat.
    assert_float(weapon.get_range_px()).is_equal_approx(base_px * 2.0, 0.01)
    assert_float(weapon.range_with(stats)).is_equal_approx(weapon.weapon_range * 2.0, 0.0001)


func test_unbound_or_unscaled_weapon_keeps_its_authored_range() -> void:
    var weapon: BaseWeapon = load(PISTOL_WEAPON).duplicate()
    var authored := weapon.weapon_range
    # Not equipped: no holder stats to read, so the authored reach stands.
    assert_float(weapon.range_with(null)).is_equal(authored)
    # Equipped with the neutral multiplier (1.0): still the authored reach.
    weapon.stats = _make_stats()
    assert_float(weapon.get_range_px()).is_equal_approx(Stats.meters_to_px(authored), 0.0001)
