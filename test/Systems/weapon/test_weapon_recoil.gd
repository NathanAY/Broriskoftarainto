# Recoil is a per-weapon feel setting on the weapon sprite: when a weapon fires,
# its sprite leaves the orbit slot backward along the aim line and eases home
# over `recoil_duration`. The kick starts after the shot is built, so it is feel
# only and never moves the shot's origin or the holder.
class_name WeaponRecoilTest
extends GdUnitTestSuite

const PISTOL := "res://src/Resources/weapons/Pistol.tres"
const SMG := "res://src/Resources/weapons/Smg.tres"
const SHOTGUN := "res://src/Resources/weapons/Shotgun.tres"
const DEATH_AURA := "res://src/Resources/weapons/DeathAura.tres"


## A weapon with an explicit kick, so the assertion owns its inputs instead of
## depending on how a `.tres` is balanced today.
func test_play_recoil_kicks_the_sprite_backward_then_eases_it_home() -> void:
	var runner := scene_runner(WeaponTestSupport.TEST_SCENE)
	var test_scene := runner.scene()
	get_tree().current_scene = test_scene
	var character: Character = test_scene.get_node("Character")
	var weapon := WeaponTestSupport.equip_only_weapon(character, PISTOL)
	# Keep the weapon's own timer out: this test drives the kick directly.
	character.weapon_holder.hold_fire = true
	weapon.recoil_strength = 7.0
	weapon.recoil_duration = 0.2
	@warning_ignore("redundant_await")
	await runner.simulate_frames(2)

	var visual: WeaponVisual = weapon.sprite_node
	var home := visual.base_position
	# Face the fixture's enemy, so the kick has a non-zero aim line to follow.
	weapon.aim()
	var expected := home - Vector2.RIGHT.rotated(visual.rotation) * weapon.recoil_strength
	weapon.play_recoil()

	assert_vector(visual.position).override_failure_message(
		"the recoil kick did not leave the orbit slot along the backward aim line"
	).is_equal_approx(expected, Vector2(0.001, 0.001))

	@warning_ignore("redundant_await")
	await runner.simulate_frames(int(weapon.recoil_duration * 60.0) + 6)
	assert_vector(visual.position).override_failure_message(
		"the recoil did not ease the sprite back onto its orbit slot"
	).is_equal_approx(home, Vector2(0.01, 0.01))

	test_scene.free()


## `play_recoil` existing is not enough: the normal attack path has to call it.
func test_firing_through_the_weapon_timeout_starts_a_recoil() -> void:
	var runner := scene_runner(WeaponTestSupport.TEST_SCENE)
	var test_scene := runner.scene()
	get_tree().current_scene = test_scene
	var character: Character = test_scene.get_node("Character")
	var weapon := WeaponTestSupport.equip_only_weapon(character, PISTOL)
	weapon.recoil_strength = 6.0
	weapon.recoil_duration = 0.3
	@warning_ignore("redundant_await")
	await runner.simulate_frames(2)

	var visual: WeaponVisual = weapon.sprite_node
	var home := visual.position
	# Aim at the fixture's in-range enemy, then fire the real timeout.
	weapon.aim()
	weapon._on_timeout()

	assert_float(visual.position.distance_to(home)).override_failure_message(
		"firing through BaseWeapon._on_timeout did not kick the weapon sprite"
	).is_greater(0.0)

	test_scene.free()


## The four named weapons are meant to feel different: the shotgun is strong and
## slow, the SMG light and snappy, the pistol light but slow, the Death Aura
## strong and abrupt. These are relationships, not balance values, so retuning a
## number is fine while losing a weapon's character is not.
func test_the_named_weapons_keep_their_distinct_recoil_profiles() -> void:
	var pistol: BaseWeapon = load(PISTOL)
	var smg: BaseWeapon = load(SMG)
	var shotgun: BaseWeapon = load(SHOTGUN)
	var aura: BaseWeapon = load(DEATH_AURA)

	assert_float(shotgun.recoil_strength).override_failure_message(
		"the shotgun no longer kicks harder than the SMG").is_greater(smg.recoil_strength)
	assert_float(shotgun.recoil_strength).override_failure_message(
		"the shotgun no longer kicks harder than the pistol").is_greater(pistol.recoil_strength)
	assert_float(aura.recoil_strength).override_failure_message(
		"the Death Aura no longer kicks harder than the SMG").is_greater(smg.recoil_strength)
	assert_float(aura.recoil_strength).override_failure_message(
		"the Death Aura no longer kicks harder than the pistol").is_greater(pistol.recoil_strength)

	assert_float(shotgun.recoil_duration).override_failure_message(
		"the shotgun no longer has the long recoil").is_greater(smg.recoil_duration)
	assert_float(pistol.recoil_duration).override_failure_message(
		"the pistol no longer has a long recoil").is_greater(smg.recoil_duration)
	assert_float(aura.recoil_duration).override_failure_message(
		"the Death Aura no longer has the short recoil").is_less(shotgun.recoil_duration)
	assert_float(aura.recoil_duration).override_failure_message(
		"the Death Aura no longer has the short recoil").is_less(pistol.recoil_duration)
