## Weapons equipped together used to fire on the exact same frame, because every
## firing timer was started in the same tick with the same `wait_time`. That is
## most visible when six slow weapons (pistols, shotguns) all report their first
## volley at once. The fix offsets only the *first* shot by the weapon's slot, so
## the sustained rate is unchanged.
##
## Two things are pinned here: the offset exists and grows with the slot, and the
## sustained cadence is still exactly `1 / attack_speed` after the staggered first
## shot. Measuring the gaps *after* the opening shot is what separates "staggered"
## from "slowed down": `Timer.start(time_sec)` writes `wait_time`, so an
## implementation that skipped the restore would still pass a first-shot-only
## check while quietly reducing the fire rate.
class_name WeaponFirstShotStaggerTest
extends GdUnitTestSuite

const FIST := "res://src/Resources/weapons/Fist.tres"
const PISTOL := "res://src/Resources/weapons/Pistol.tres"

## Frame-step the runners use, so a wait in seconds is a count of simulated frames.
const FRAMES_PER_SECOND := 60.0


## A bare holder with the children `apply_to` looks for, plus a `WeaponHolder`, so
## `apply_to` can find this weapon's slot on `weapons`.
func _holder() -> Node2D:
	var holder: Node2D = auto_free(Node2D.new())
	holder.name = "Holder"
	var event_manager := EventManager.new()
	event_manager.name = "EventManager"
	holder.add_child(event_manager)
	var stats := Stats.new()
	stats.name = "Stats"
	stats.event_manager = event_manager
	holder.add_child(stats)
	var weapon_holder := WeaponHolder.new()
	weapon_holder.name = "WeaponHolder"
	holder.add_child(weapon_holder)
	return holder


## The live weapon `path` equipped into `holder` through the real holder path, so
## the slot and the timer are built exactly as in the game.
func _equip(holder: Node2D, path: String) -> BaseWeapon:
	holder.get_node("WeaponHolder").add_weapon(load(path).duplicate(true))
	return holder.get_node("WeaponHolder").weapons[-1]


## A lone weapon (slot 0) keeps its original first-shot timing: no offset.
func test_a_lone_weapon_has_no_first_shot_offset() -> void:
	var holder := _holder()
	add_child(holder)
	await await_millis(1)
	var weapon := _equip(holder, FIST)

	assert_float(weapon._first_shot_delay).override_failure_message(
		"a lone weapon must start exactly as it did before the stagger existed"
	).is_equal(0.0)


## Each slot past the first waits a little longer, so the opening volley spreads.
func test_the_first_shot_delay_grows_with_the_slot() -> void:
	var holder := _holder()
	add_child(holder)
	await await_millis(1)
	var first := _equip(holder, FIST)
	var second := _equip(holder, FIST)
	var third := _equip(holder, FIST)

	assert_float(first._first_shot_delay).is_equal(0.0)
	assert_float(second._first_shot_delay).override_failure_message(
		"the second weapon got no stagger, so it fires with the first"
	).is_greater(0.0)
	assert_float(third._first_shot_delay).override_failure_message(
		"the stagger does not grow with the slot"
	).is_greater(second._first_shot_delay)


## The offset is a share of the weapon's own cycle, so it scales with cadence
## rather than being a fixed number of seconds.
func test_the_delay_is_a_fraction_of_the_weapons_own_cycle() -> void:
	var holder := _holder()
	add_child(holder)
	await await_millis(1)
	_equip(holder, FIST)
	var weapon := _equip(holder, FIST)
	var stagger: float = GameConfig.section("weapons").get("first_shot_stagger", 0.1)

	assert_float(weapon._first_shot_delay).override_failure_message(
		"the first-shot delay is not slot * stagger * the weapon's wait_time"
	).is_equal_approx(stagger * 1.0 * weapon.timer.wait_time, 0.0001)


## The whole point of the guard: the longer first countdown must not become the
## timer's permanent wait. `Timer.start(time_sec)` writes `wait_time`, so an
## implementation that does not restore it leaves every later shot slowed.
func test_the_sustained_cycle_is_unchanged_after_the_staggered_first_shot() -> void:
	var holder := _holder()
	add_child(holder)
	await await_millis(1)
	_equip(holder, FIST)
	var weapon := _equip(holder, FIST)
	var cycle := weapon.timer.wait_time
	assert_float(weapon._first_shot_delay).override_failure_message(
		"fixture: the second weapon must carry a stagger for this to mean anything"
	).is_greater(0.0)

	assert_float(weapon.timer.wait_time).override_failure_message(
		"the staggered first countdown was written into wait_time, slowing every later shot"
	).is_equal_approx(cycle, 0.0001)


## Process frames at which this suite's pistol timer fired, in order. Recorded
## through a method rather than a lambda: a GDScript lambda captures locals by
## value, so a captured counter would never advance.
var _fire_frames: Array[int] = []


func _record_fire() -> void:
	_fire_frames.append(Engine.get_process_frames())


## End to end through the real timer: the opening shot lands later than one
## cycle, and the gaps between the shots after it are one cycle again.
func test_shots_after_the_first_run_at_the_full_rate() -> void:
	var holder := _holder()
	add_child(holder)
	await await_millis(1)
	_equip(holder, FIST)
	var weapon := _equip(holder, PISTOL)

	# Only the pistol's timeouts are counted; the fist has no target here, and its
	# own timer is not the one under test.
	var cycle := weapon.timer.wait_time
	var delay := weapon._first_shot_delay
	_fire_frames.clear()
	weapon.timer.timeout.connect(_record_fire)
	var start := Engine.get_process_frames()

	# Long enough for the staggered first shot plus two full cycles, sampled until
	# two fires are in hand (or the budget runs out).
	var budget := int((cycle + delay) * FRAMES_PER_SECOND) + int(cycle * FRAMES_PER_SECOND * 2.0)
	for _i in range(budget):
		if _fire_frames.size() >= 2:
			break
		await get_tree().process_frame

	assert_int(_fire_frames.size()).override_failure_message(
		"the pistol never fired twice through its timer").is_greater_equal(2)
	var first_after_start := _fire_frames[0] - start
	var first_gap := _fire_frames[1] - _fire_frames[0]

	# A frame or two of slack: the timer was started mid-frame, so the timeout does
	# not land on the exact frame the arithmetic predicts. Kept tight enough that a
	# missing delay (one cycle early) or a slowed cycle (one delay late) still fails.
	var slack := 2.0

	# The first shot waits `cycle + delay`; asserting that alone would pass for an
	# implementation that slowed the timer instead of only delaying the first shot.
	var expected_first := (cycle + delay) * FRAMES_PER_SECOND
	assert_float(float(first_after_start)).override_failure_message(
		"the first shot did not wait one cycle plus the stagger").is_equal_approx(
		expected_first, slack)

	# One cycle, not one cycle plus the stagger.
	assert_float(float(first_gap)).override_failure_message(
		"the gap after the first shot is longer than one cycle, so the stagger "
		+ "is slowing every shot instead of only the opening one"
	).is_equal_approx(cycle * FRAMES_PER_SECOND, slack)
