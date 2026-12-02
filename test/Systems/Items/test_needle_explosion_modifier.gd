# NeedleExplosionModifier: a landed hit fires a ring of needles, one per slot, on an
# internal cooldown. Each needle is an item-effect projectile whose damage is item damage
# plus a share of armor. A hit that never lands (only `before_take_damage`) fires nothing.
class_name NeedleExplosionModifierTest
extends GdUnitTestSuite

const SCENE := "res://src/Systems/Items/modifiers/NeedleExplosionModifier.tscn"
## Set on every needle the modifier spawns, so the suite finds its own needles and no others.
const META := "spawned_by_NeedleExplosionModifier"


func _config() -> Dictionary:
	return GameConfig.section("needle_explosion")


## The holder layout a modifier attaches to: an EventManager and Stats as siblings.
func _build_holder() -> Node2D:
	var holder := Node2D.new()
	holder.name = "Holder"
	var em := EventManager.new()
	em.name = "EventManager"
	holder.add_child(em)
	var stats := Stats.new()
	stats.name = "Stats"
	stats.event_manager = em
	holder.add_child(stats)
	auto_free(holder)
	add_child(holder)
	stats.set_base_stat("item_damage", 10.0)
	return holder


func _attach(holder: Node2D, stacks: int) -> BaseModifier:
	var modifier := BaseModifier.attach(load(SCENE), holder, holder.get_node("EventManager"))
	for i in range(1, stacks):
		modifier.add_stack(true)
	return modifier


## A hit that landed on the holder, emitted the way `Health.apply_damage()` emits it.
func _landed_hit(holder: Node2D) -> void:
	holder.get_node("EventManager").emit_event("after_take_damage", {"damage_context": DamageContext.new()})
	# Needles are spawned deferred, so let the frame flush before counting them.
	await await_idle_frame()


func _needles() -> Array:
	return get_tree().root.find_children("*", "Projectile", true, false).filter(
		func(node): return node.has_meta(META))


func after_test() -> void:
	for needle in _needles():
		needle.queue_free()


## The needle count the design gives: `needles_base + needles_per_stack × (stacks − 1)`.
func _expected_needles(stacks: int) -> int:
	var cfg := _config()
	return int(cfg["needles_base"]) + int(cfg["needles_per_stack"]) * (stacks - 1)


func test_a_landed_hit_fires_one_needle_per_ring_slot_and_each_stack_adds_slots() -> void:
	var holder := _build_holder()
	_attach(holder, 2)

	await _landed_hit(holder)

	assert_int(_needles().size()).is_equal(_expected_needles(2))


func test_needles_are_spread_evenly_around_the_ring() -> void:
	var holder := _build_holder()
	_attach(holder, 1)

	await _landed_hit(holder)

	var count := _needles().size()
	var angles: Array = _needles().map(func(needle): return needle.direction.angle())
	angles.sort()
	for i in range(1, count):
		assert_float(angles[i] - angles[i - 1]).is_equal_approx(TAU / count, 0.001)


## Only a hit that landed is the trigger. A hit rejected before it lands emits no
## `after_take_damage`, so the needle ring has nothing to answer.
func test_a_hit_that_never_lands_fires_no_needles() -> void:
	var holder := _build_holder()
	_attach(holder, 1)

	holder.get_node("EventManager").emit_event("before_take_damage", {"damage_context": DamageContext.new()})
	await await_idle_frame()

	assert_array(_needles()).is_empty()


func test_the_cooldown_blocks_a_second_burst_until_it_has_passed() -> void:
	var holder := _build_holder()
	var modifier := _attach(holder, 1)
	var per_burst := _expected_needles(1)

	await _landed_hit(holder)
	await _landed_hit(holder)
	assert_array(_needles()).has_size(per_burst)

	modifier._process(float(_config()["cooldown"]) + 0.1)
	await _landed_hit(holder)
	assert_array(_needles()).has_size(per_burst * 2)


## A needle deals its item damage times `damage_fraction`, plus `armor_ratio` of the
## holder's armor. Armor only ever adds: a negative armor counts as zero.
func test_needle_damage_is_item_damage_plus_a_share_of_armor_times_the_fraction() -> void:
	var holder := _build_holder()
	var stats := holder.get_node("Stats") as Stats
	stats.set_base_stat("armor", 10.0)
	_attach(holder, 1)
	var cfg := _config()

	await _landed_hit(holder)

	var expected := (10.0 + 10.0 * float(cfg["armor_ratio"])) * float(cfg["damage_fraction"]) * stats.get_stat("damage")
	for needle in _needles():
		assert_float(needle.damage).is_equal_approx(expected, 0.001)


func test_negative_armor_adds_nothing_to_needle_damage() -> void:
	var holder := _build_holder()
	var stats := holder.get_node("Stats") as Stats
	stats.set_base_stat("armor", -10.0)
	_attach(holder, 1)
	var cfg := _config()

	await _landed_hit(holder)

	var expected := 10.0 * float(cfg["damage_fraction"]) * stats.get_stat("damage")
	for needle in _needles():
		assert_float(needle.damage).is_equal_approx(expected, 0.001)


## The needle's hit is credited and crit-rolled as this modifier, so it crits from the
## modifier's own crit numbers.
func test_needles_carry_the_modifier_as_their_item_effect() -> void:
	var holder := _build_holder()
	var modifier := _attach(holder, 1)

	await _landed_hit(holder)

	assert_array(_needles()).is_not_empty()
	for needle in _needles():
		assert_object(needle.item_effect).is_same(modifier)


## The card's "Damage: base (final)" row is what the player reads before buying, so its
## final number must include the armor share the needles really deal. Armor raises the
## final number only: the base stays the item damage alone.
func test_card_final_damage_includes_the_armor_share() -> void:
	var holder := _build_holder()
	var stats := holder.get_node("Stats") as Stats
	stats.set_base_stat("armor", 10.0)
	var modifier := _attach(holder, 1)
	var cfg := _config()

	var display := ItemTooltip.display_from_node(modifier, "needle")
	var text := ItemTooltip.effect_row(display, stats).text

	var fraction := float(cfg["damage_fraction"])
	var base := 10.0 * fraction
	var final := (10.0 + 10.0 * float(cfg["armor_ratio"])) * fraction * stats.get_stat("damage")
	var expected := "Damage: %s (%s)" % [
		ItemTooltip.format_value(snappedf(base, 0.01)),
		ItemTooltip.format_value(snappedf(final, 0.01))]
	assert_str(text).contains(expected)


## The tooltip must say what a needle deals as a multiple of item damage, so the player can
## read it without knowing the formula. The multiplier is the configured fraction.
func test_tooltip_states_the_needle_damage_as_a_multiple_of_item_damage() -> void:
	var holder := _build_holder()
	var modifier := _attach(holder, 1)
	var multiple := str(float(_config()["damage_fraction"]))
	var text: String = modifier.get_tooltip_stats()

	assert_str(text).contains("deals %sx item damage" % multiple)
	# A template that failed to format comes back with its placeholders still in it.
	assert_str(text).not_contains("%d")
	assert_str(text).not_contains("%.1f")
