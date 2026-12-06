# The project's single meter/pixel contract. `Stats.PIXELS_PER_METER` is the one
# place the world scale lives; every designer-facing distance (weapon range,
# knockback, explosion / bounce / homing / orbit radius) is authored in meters
# and converted to pixels only where it meets physics or a `Vector2`.
#
# A mixed-units bug is invisible to damage tests: a `.tres` that still says
# `range = 300` (pixels) reads as 300 meters. So the authored values are checked
# against a plausibility ceiling, never against their balance numbers, and the
# conversions are checked with inputs the test picks. See `docs/systems/stats.md`.
class_name UnitConversionsTest
extends GdUnitTestSuite

const WEAPONS_DIR := "res://src/Resources/weapons/"
const SHURIKEN_SCENE := "res://src/Scenes/SpinningShuriken.tscn"

const HOMING_MODIFIER := preload("res://src/Systems/Items/modifiers/homing_modifier.gd")
const HOMING_BEHAVIOR := preload("res://src/Systems/weapon/homing_behavior.gd")
const HOMING_ROCKET := preload("res://src/Systems/Items/modifiers/homing_rocket_modifier.gd")
const BOUNCE_MODIFIER := preload("res://src/Systems/Items/modifiers/projectile_bounce_modifier.gd")
const LIGHTNING_CHAIN_MODIFIER := preload("res://src/Systems/Items/modifiers/lightning_chain_projectile_modifier.gd")

## No authored distance comes near this many meters, while a value left in
## pixels is in the tens or hundreds. Not a balance number: it only separates
## the two units.
const MAX_PLAUSIBLE_METERS := 10.0


# --- conversion ---------------------------------------------------------------

func test_meters_to_px_and_back_round_trip() -> void:
	assert_float(Stats.meters_to_px(1.0)).is_equal(Stats.PIXELS_PER_METER)
	assert_float(Stats.meters_to_px(0.5)).is_equal(Stats.PIXELS_PER_METER * 0.5)
	assert_float(Stats.px_to_meters(Stats.meters_to_px(1.33))).is_equal_approx(1.33, 0.0001)


func test_weapon_range_px_is_the_converted_meter_range() -> void:
	var weapon := BaseWeapon.new()
	weapon.weapon_range = 1.5
	assert_float(weapon.get_range_px()).is_equal_approx(Stats.meters_to_px(1.5), 0.0001)


func test_knockback_controller_converts_meters_to_pixels() -> void:
	var controller := KnockbackController.new()
	controller.start_knockback(Vector2.RIGHT * 1.0, 0.2)
	assert_float(controller.knockback_velocity.length()).override_failure_message(
		"1 m/s must reach the physics step as PIXELS_PER_METER px/s").is_equal(Stats.PIXELS_PER_METER)
	controller.free()


# --- authored values are meters -----------------------------------------------

func test_every_weapon_authors_range_and_knockback_in_meters() -> void:
	var checked := 0
	for file in DirAccess.get_files_at(WEAPONS_DIR):
		if not file.ends_with(".tres"):
			continue
		var weapon := load(WEAPONS_DIR + file) as BaseWeapon
		if weapon == null:
			continue
		_assert_meters(weapon.weapon_range, file + " weapon_range")
		if weapon.modifiers.has("knockback"):
			_assert_meters(float(weapon.modifiers["knockback"]["strength"]), file + " knockback")
		checked += 1
	assert_int(checked).is_greater(0)


func test_modifier_and_orbit_distances_are_meters() -> void:
	var homing = HOMING_MODIFIER.new()
	var homing_behavior = HOMING_BEHAVIOR.new()
	var homing_rocket = HOMING_ROCKET.new()
	var bounce = BOUNCE_MODIFIER.new()
	var lightning_chain = LIGHTNING_CHAIN_MODIFIER.new()
	var holder := WeaponHolder.new()
	var shuriken: SpinningShuriken = load(SHURIKEN_SCENE).instantiate()
	_assert_meters(homing.homing_range, "homing range")
	_assert_meters(homing_behavior.homing_range, "homing behavior range")
	_assert_meters(homing_rocket.homing_range, "homing rocket range")
	_assert_meters(bounce.bounce_range, "bounce range")
	_assert_meters(lightning_chain.bounce_range, "lightning chain range")
	_assert_meters(holder.weapon_orbit_radius, "weapon orbit radius")
	_assert_meters(shuriken.orbit_radius, "shuriken orbit radius")
	_assert_meters(float(GameConfig.section("modifiers.spinning_shurikens")["orbit_radius"]), "spinning shurikens orbit_radius")
	for node in [homing, homing_behavior, homing_rocket, bounce, lightning_chain, holder, shuriken]:
		node.free()


func _assert_meters(value: float, label: String) -> void:
	assert_float(value).override_failure_message(
		"%s is %s: a pixel value in a meter field?" % [label, value]
	).is_between(0.0, MAX_PLAUSIBLE_METERS)

# --- explosion and orbit radii ------------------------------------------------

func test_explosion_radius_is_authored_in_meters() -> void:
	var explosion := _make_explosion()
	explosion.radius = 1.0
	add_child(explosion)
	var shape := explosion.get_node("CollisionShape2D").shape as CircleShape2D
	assert_float(shape.radius).override_failure_message(
		"the collision radius must be the meter value converted to pixels").is_equal(Stats.PIXELS_PER_METER)
	explosion.free()


func test_explosion_radius_scales_by_area_size_multiplier_in_pixels() -> void:
	var holder := Node.new()
	var em := EventManager.new()
	em.name = "EventManager"
	holder.add_child(em)
	var stats := Stats.new()
	stats.name = "Stats"
	stats.event_manager = em
	holder.add_child(stats)
	stats.set_base_stat("area_size_multiplier", 2.0)
	add_child(holder)

	var explosion := _make_explosion()
	explosion.stats = stats
	explosion.radius = 0.5
	holder.add_child(explosion)
	var shape := explosion.get_node("CollisionShape2D").shape as CircleShape2D
	# 0.5 m * 2.0 = 1.0 m = 300 px
	assert_float(shape.radius).is_equal(Stats.PIXELS_PER_METER)
	holder.free()


## An `Explosion` with the one child `_ready` requires. Built by hand rather
## than from the scene so the test is not coupled to whatever else
## `Explosion.tscn` happens to instance.
func _make_explosion() -> Explosion:
	var explosion := Explosion.new()
	var shape := CollisionShape2D.new()
	shape.name = "CollisionShape2D"
	shape.shape = CircleShape2D.new()
	explosion.add_child(shape)
	return explosion


func test_spinning_shuriken_places_itself_with_a_meter_radius() -> void:
	var shuriken: SpinningShuriken = load(SHURIKEN_SCENE).instantiate()
	var center := Node2D.new()
	add_child(center)
	shuriken.orbit_center = center
	shuriken.orbit_radius = 0.3
	shuriken.orbit_angle = 0.0
	add_child(shuriken)

	shuriken._process(0.016)

	# The shuriken sits exactly at the angle it was given: 0 degrees is straight right.
	assert_float(shuriken.global_position.x).is_equal_approx(center.global_position.x + Stats.meters_to_px(0.3), 0.001)
	assert_float(shuriken.global_position.y).is_equal_approx(center.global_position.y, 0.001)
	center.free()


func test_weapon_holder_places_a_single_weapon_at_its_meter_radius() -> void:
	var holder := WeaponHolder.new()
	holder.weapon_orbit_radius = 0.5
	assert_float(holder._get_weapon_position(0, 1).length()).is_equal_approx(Stats.meters_to_px(0.5), 0.001)
	holder.free()
