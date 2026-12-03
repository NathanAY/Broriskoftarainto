# The Death Aura, the only `AreaWeapon`: every `damageable` within `weapon_range`
# of the weapon's sprite is hit on every tick, and the visual is a ring drawn
# from that same sprite. These suites check both: who gets hit, and what is shown.
class_name DeathAuraTest
extends GdUnitTestSuite

const DEATH_AURA := "res://src/Resources/weapons/DeathAura.tres"
const BURST_SCENE := "res://src/Scenes/particles/area_damage_burst.tscn"

## Distance from the character to the near enemy in `TestScene.tscn`.
const NEAR_DISTANCE := 200.0

## The aura's reach in pixels. The sprite orbits the holder, so the distance the
## selector measures swings by `weapon_orbit_radius`: a target must sit well
## inside (or well outside) the range, or the result depends on the orbit phase.
func _aura_range_px() -> float:
	return Stats.meters_to_px(load(DEATH_AURA).weapon_range)

## Bursts seen since the last `_record_bursts`. Reset by that call, so each test
## starts from an empty list without having to thread one through every assert.
var spawned_bursts: Array[AreaDamageBurst] = []


## A stray single-target selector would turn the aura into a one-target weapon
## while every damage assertion below still passed.
func test_resource_is_an_area_weapon_aiming_at_everything() -> void:
	var aura := load(DEATH_AURA)
	assert_that(aura).is_instanceof(AreaWeapon)
	assert_that(aura.name).is_equal("DeathAura")
	assert_that(aura.target_selector).is_instanceof(AllTargetsInRangeSelector)


## The timer waits `1 / (base_attack_speed x holder attack_speed)`. Checked on the
## live timer, where the two speeds are multiplied, and by proportionality, so a
## timer hardcoded to a plausible cadence still fails.
func test_firing_timer_is_derived_from_the_weapons_own_rate() -> void:
	var runner := scene_runner(WeaponTestSupport.TEST_SCENE)
	var test_scene := runner.scene()
	get_tree().current_scene = test_scene

	var character: Character = test_scene.get_node("Character")
	var equipped := WeaponTestSupport.equip_only_weapon(character, DEATH_AURA)
	@warning_ignore("redundant_await")
	await runner.simulate_frames(2)

	var holder_speed: float = character.get_node("Stats").get_stat("attack_speed")
	var expected := 1.0 / maxf(0.001, equipped.base_attack_speed * holder_speed)
	assert_float(equipped.timer.wait_time).override_failure_message(
		"the firing timer does not wait 1 / (base_attack_speed x attack_speed), "
		+ "so the aura's declared rate is not reaching its timer"
	).is_equal_approx(expected, WAIT_TIME_TOLERANCE)

	equipped.base_attack_speed *= 2.0
	equipped._update_timer_wait()
	assert_float(equipped.timer.wait_time).override_failure_message(
		"doubling the weapon's rate did not halve its firing timer"
	).is_equal_approx(expected * 0.5, WAIT_TIME_TOLERANCE)

	test_scene.free()


## Float slack for comparing timer waits.
const WAIT_TIME_TOLERANCE := 0.001


func test_damages_an_enemy_in_range() -> void:
	var runner := scene_runner(WeaponTestSupport.TEST_SCENE)
	var test_scene := runner.scene()
	runner.set_time_factor(5)
	get_tree().current_scene = test_scene

	var enemy: Enemy = test_scene.get_node("Enemy")
	var character: Character = test_scene.get_node("Character")
	# Well inside the range at every point of the sprite's orbit.
	enemy.global_position = character.global_position + Vector2(NEAR_DISTANCE * 0.4, 0.0)
	var e_health := WeaponTestSupport.give_enemy_health(enemy)

	WeaponTestSupport.equip_only_weapon(character, DEATH_AURA)

	@warning_ignore("redundant_await")
	await runner.simulate_frames(WeaponTestSupport.FRAMES)

	var left := WeaponTestSupport.health_left(e_health)
	assert_float(left).override_failure_message(
		"the enemy died and freed its Health node").is_greater(0.0)
	assert_float(left).override_failure_message(
		"the aura dealt no damage to an enemy well inside its range").is_less(
		WeaponTestSupport.ENEMY_HEALTH)

	test_scene.free()


## What separates an aura from a single-target weapon: two enemies on opposite
## sides are both hit.
func test_damages_every_enemy_in_range_in_one_tick() -> void:
	var runner := scene_runner(WeaponTestSupport.TEST_SCENE)
	var test_scene := runner.scene()
	runner.set_time_factor(5)
	get_tree().current_scene = test_scene

	var enemy: Enemy = test_scene.get_node("Enemy")
	var character: Character = test_scene.get_node("Character")
	# Both well inside the range at every point of the sprite's orbit.
	enemy.global_position = character.global_position + Vector2(NEAR_DISTANCE * 0.4, 0.0)
	var behind := WeaponTestSupport.spawn_enemy_behind(
		test_scene, enemy, Vector2(0, -NEAR_DISTANCE * 0.4))
	var near_health := WeaponTestSupport.give_enemy_health(enemy)
	var far_health := WeaponTestSupport.give_enemy_health(behind)

	WeaponTestSupport.equip_only_weapon(character, DEATH_AURA)

	@warning_ignore("redundant_await")
	await runner.simulate_frames(WeaponTestSupport.FRAMES)

	var near_left := WeaponTestSupport.health_left(near_health)
	var far_left := WeaponTestSupport.health_left(far_health)
	assert_float(near_left).override_failure_message(
		"the near enemy died and freed its Health node").is_greater(0.0)
	assert_float(far_left).override_failure_message(
		"the far enemy died and freed its Health node").is_greater(0.0)
	assert_float(near_left).override_failure_message(
		"the near enemy was not damaged").is_less(WeaponTestSupport.ENEMY_HEALTH)
	assert_float(far_left).override_failure_message(
		"the aura only reached one target - it is not hitting everything in range"
	).is_less(WeaponTestSupport.ENEMY_HEALTH)

	test_scene.free()


## Without this, the tests above would also pass for a weapon that damages the
## whole scene. The target is placed past the range by more than the orbit.
func test_leaves_an_enemy_beyond_its_range_untouched() -> void:
	var runner := scene_runner(WeaponTestSupport.TEST_SCENE)
	var test_scene := runner.scene()
	runner.set_time_factor(5)
	get_tree().current_scene = test_scene

	var enemy: Enemy = test_scene.get_node("Enemy")
	var character: Character = test_scene.get_node("Character")
	var distant := WeaponTestSupport.spawn_enemy_behind(
		test_scene, enemy, Vector2(0, _aura_range_px() + 200.0))
	var d_health := WeaponTestSupport.give_enemy_health(distant)

	WeaponTestSupport.equip_only_weapon(character, DEATH_AURA)

	@warning_ignore("redundant_await")
	await runner.simulate_frames(WeaponTestSupport.FRAMES)

	assert_float(WeaponTestSupport.health_left(d_health)).override_failure_message(
		"an enemy beyond the aura's range was damaged").is_equal(WeaponTestSupport.ENEMY_HEALTH)

	test_scene.free()


## `area_size_multiplier` widens the aura: the same enemy that is out of reach at the
## stat's base is hit once it is raised. The enemy sits at twice the base reach so the
## orbit phase cannot decide the base case.
func test_area_size_multiplier_widens_the_aura_reach() -> void:
	var runner := scene_runner(WeaponTestSupport.TEST_SCENE)
	var test_scene := runner.scene()
	runner.set_time_factor(5)
	get_tree().current_scene = test_scene

	var enemy: Enemy = test_scene.get_node("Enemy")
	var character: Character = test_scene.get_node("Character")
	enemy.global_position = character.global_position + Vector2(_aura_range_px() * 2.0, 0.0)
	var e_health := WeaponTestSupport.give_enemy_health(enemy)
	var aura := WeaponTestSupport.equip_only_weapon(character, DEATH_AURA)
	var stats := character.get_node("Stats") as Stats
	var base_stat := stats.get_stat("area_size_multiplier")

	@warning_ignore("redundant_await")
	await runner.simulate_frames(WeaponTestSupport.FRAMES)
	assert_float(WeaponTestSupport.health_left(e_health)).override_failure_message(
		"the enemy was hit before the area stat was raised").is_equal(WeaponTestSupport.ENEMY_HEALTH)

	stats.set_base_stat("area_size_multiplier", base_stat * 3.0)
	assert_float(aura.get_range_px()).is_equal_approx(_aura_range_px() * 3.0, 0.01)
	@warning_ignore("redundant_await")
	await runner.simulate_frames(WeaponTestSupport.FRAMES)

	assert_float(WeaponTestSupport.health_left(e_health)).override_failure_message(
		"raising area_size_multiplier did not bring the enemy inside the aura").is_less(
		WeaponTestSupport.ENEMY_HEALTH)

	test_scene.free()


## The ring is drawn at the scaled reach and the card prints "base (scaled)" in meters, so the
## player reads the number the aura really has.
func test_scaled_aura_draws_the_ring_and_the_card_at_the_scaled_range() -> void:
	var runner := scene_runner(WeaponTestSupport.TEST_SCENE)
	var test_scene := runner.scene()
	get_tree().current_scene = test_scene

	var character: Character = test_scene.get_node("Character")
	var aura := WeaponTestSupport.equip_only_weapon(character, DEATH_AURA)
	var stats := character.get_node("Stats") as Stats
	stats.set_base_stat("area_size_multiplier", 2.0)
	@warning_ignore("redundant_await")
	await runner.simulate_frames(2)

	assert_float(aura.visual_radius_px()).is_equal_approx(aura.get_range_px(), 0.01)
	assert_float(aura.get_range_px()).is_greater(Stats.meters_to_px(aura.weapon_range))
	var range_row := ""
	for row in ItemTooltip.weapon_card_rows(aura):
		if row.label == "Range":
			range_row = row.value
	var scaled := ItemTooltip.format_value(snappedf(aura.weapon_range * stats.get_stat("area_size_multiplier"), 0.01))
	assert_str(range_row).contains("(%s m)" % scaled)

	test_scene.free()


## The burst is centred on the weapon sprite the selector measures from, and sized
## to the weapon's reach. `try_shoot` is called directly because a burst frees
## itself quickly, so a sample at the end of a timer window can miss it.
func test_a_tick_places_its_burst_on_the_weapon_sprite() -> void:
	var runner := scene_runner(WeaponTestSupport.TEST_SCENE)
	var test_scene := runner.scene()
	get_tree().current_scene = test_scene

	var character: Character = test_scene.get_node("Character")
	var aura := WeaponTestSupport.equip_only_weapon(character, DEATH_AURA)
	@warning_ignore("redundant_await")
	await runner.simulate_frames(2)

	_record_bursts(character)
	aura.try_shoot(_one(test_scene.get_node("Enemy")))

	assert_int(spawned_bursts.size()).override_failure_message(
		"the aura tick spawned no damage burst").is_equal(1)

	var burst := spawned_bursts[0]
	assert_float(burst.radius).override_failure_message(
		"the burst is not the weapon's visual radius").is_equal(
		aura.visual_radius_px(_one(test_scene.get_node("Enemy"))))
	assert_float(burst.radius).override_failure_message(
		"the burst draws a circle smaller than the damage reaches").is_greater_equal(
		aura.get_range_px())
	assert_vector(burst.global_position).override_failure_message(
		"the burst is not centred on the weapon sprite the selector measures from"
	).is_equal(aura.sprite_node.global_position)
	assert_vector(burst.global_position).override_failure_message(
		"the burst was placed on the character instead of the orbiting sprite"
	).is_not_equal(character.global_position)

	test_scene.free()


## The firing timer, not just a direct call, spawns bursts. Counted through
## `child_entered_tree`, because a burst is gone before a later look would see it.
func test_the_timer_spawns_a_burst_per_tick() -> void:
	var runner := scene_runner(WeaponTestSupport.TEST_SCENE)
	var test_scene := runner.scene()
	runner.set_time_factor(5)
	get_tree().current_scene = test_scene

	var character: Character = test_scene.get_node("Character")
	var enemy: Enemy = test_scene.get_node("Enemy")
	enemy.global_position = character.global_position + Vector2(NEAR_DISTANCE * 0.4, 0.0)
	WeaponTestSupport.give_enemy_health(enemy)
	var aura := WeaponTestSupport.equip_only_weapon(character, DEATH_AURA)
	@warning_ignore("redundant_await")
	await runner.simulate_frames(2)
	_record_bursts(character)

	# Six ticks, derived from the aura's own wait time so a rate change cannot
	# shrink the window below one tick.
	@warning_ignore("redundant_await")
	await runner.simulate_frames(int(aura.timer.wait_time * 60.0 * 6.0))

	assert_int(spawned_bursts.size()).override_failure_message(
		"the weapon timer fired without spawning any damage burst").is_greater(1)

	test_scene.free()


## Two bursts must not share one `process_material`.
##
## `ParticleProcessMaterial` is a sub-resource of the `PackedScene`, so every
## instance gets the *same* object. Writing the ring radius onto it would make
## the second weapon in a run inherit the first one's range, and would write
## that range back to the scene on disk the next time the scene is saved.
func test_bursts_do_not_share_their_process_material() -> void:
	var runner := scene_runner(WeaponTestSupport.TEST_SCENE)
	var test_scene := runner.scene()
	get_tree().current_scene = test_scene

	var character: Character = test_scene.get_node("Character")
	var aura := WeaponTestSupport.equip_only_weapon(character, DEATH_AURA)
	# a second aura at a clearly different range, so a shared material shows up
	# as one of the two bursts drawing the other's circle
	var second_template := load(DEATH_AURA).duplicate(true)
	second_template.weapon_range = aura.weapon_range * 2.0
	character.weapon_holder.add_weapon(second_template)
	@warning_ignore("redundant_await")
	await runner.simulate_frames(2)
	# `add_weapon` equips a duplicate; the live one is the last entry.
	var second: AreaWeapon = character.weapon_holder.weapons[-1]
	assert_float(second.weapon_range).override_failure_message(
		"the second aura did not keep its own range").is_equal(
		aura.weapon_range * 2.0)

	_record_bursts(character)
	var enemy: Node = test_scene.get_node("Enemy")
	aura.try_shoot(_one(enemy))
	second.try_shoot(_one(enemy))

	assert_int(spawned_bursts.size()).is_equal(2)
	var first := spawned_bursts[0].get_node("Rim") as GPUParticles2D
	var last := spawned_bursts[1].get_node("Rim") as GPUParticles2D
	
	assert_object(first.process_material).override_failure_message(
		"two bursts share one ParticleProcessMaterial, so the second weapon's "
		+ "range overwrites the first's").is_not_same(
		last.process_material)
	# The ring starts `START_FRACTION` of the way out; the shards travel the rest.
	assert_float(_rim_radius(first)).override_failure_message(
		"the rim shards were not scaled to the weapon's own range"
	).is_equal_approx(aura.visual_radius_px(_one(enemy)) * AreaDamageBurst.START_FRACTION, RADIUS_TOLERANCE)
	assert_float(_rim_radius(last)).override_failure_message(
		"the second weapon's burst drew the first weapon's range"
	).is_equal_approx(second.visual_radius_px(_one(enemy)) * AreaDamageBurst.START_FRACTION, RADIUS_TOLERANCE)

	test_scene.free()


## The rim shards must be able to reach the aura's edge: no damping, and
## start radius + speed * lifetime equals the weapon's range.
func test_rim_shards_reach_the_weapon_range() -> void:
	var runner := scene_runner(WeaponTestSupport.TEST_SCENE)
	var test_scene := runner.scene()
	get_tree().current_scene = test_scene

	var character: Character = test_scene.get_node("Character")
	var aura: AreaWeapon = WeaponTestSupport.equip_only_weapon(character, DEATH_AURA)

	_record_bursts(character)
	aura.try_shoot(_one(test_scene.get_node("Enemy")))
	assert_int(spawned_bursts.size()).is_equal(1)

	var rim := spawned_bursts[0].get_node("Rim") as GPUParticles2D
	var ring := rim.process_material as ParticleProcessMaterial
	assert_float(ring.damping_max).override_failure_message(
		"damping makes the shards stop short of the aura's range").is_equal(0.0)
	assert_float(ring.emission_ring_radius + ring.initial_velocity_max * rim.lifetime) \
		.is_equal_approx(aura.visual_radius_px(_one(test_scene.get_node("Enemy"))), 0.1)

	test_scene.free()


## A burst frees itself once its particles are gone.
##
## It is spawned on every tick of every aura, so one that outlives its effect
## accumulates for the length of a run.
func test_burst_frees_itself_after_its_particles_finish() -> void:
	var runner := scene_runner(WeaponTestSupport.TEST_SCENE)
	var test_scene := runner.scene()
	get_tree().current_scene = test_scene

	var character: Character = test_scene.get_node("Character")
	WeaponTestSupport.equip_only_weapon(character, DEATH_AURA)

	var burst: Node = load(BURST_SCENE).instantiate()
	character.add_child(burst)

	@warning_ignore("redundant_await")
	await runner.simulate_frames(90)

	assert_bool(is_instance_valid(burst)).override_failure_message(
		"the burst outlived its particles and is leaking a node per tick").is_false()

	test_scene.free()


## Particle radii are stored as 32-bit floats, so exact equality cannot hold.
const RADIUS_TOLERANCE := 0.001

## The radius the burst's rim shards are emitted on. Not the aura's full range:
## `AreaDamageBurst.START_FRACTION` of the way out, with the rest travelled.
func _rim_radius(emitter: GPUParticles2D) -> float:
	return (emitter.process_material as ParticleProcessMaterial).emission_ring_radius


## A one-element `Array[Node]`, the shape `try_shoot` declares. A bare literal
## is an untyped `Array` and is rejected at the call.
func _one(node: Node) -> Array[Node]:
	var single: Array[Node] = [node]
	return single


## Records every `AreaDamageBurst` parented under `node` into [member spawned_bursts].
func _record_bursts(node: Node) -> void:
	spawned_bursts.clear()
	node.child_entered_tree.connect(_on_burst_entered)


func _on_burst_entered(child: Node) -> void:
	if child is AreaDamageBurst:
		spawned_bursts.append(child)