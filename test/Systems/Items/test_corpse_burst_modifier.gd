# CorpseBurstModifier: a kill makes an explosion of item damage where the enemy died. The
# blast is an item-effect hit, so it is credited and crit-rolled as the modifier, and its
# radius follows `area_size_multiplier` like every other `Explosion`.
class_name CorpseBurstModifierTest
extends GdUnitTestSuite

const SCENE := "res://src/Systems/Items/modifiers/CorpseBurstModifier.tscn"
## Set on every blast the modifier spawns, so the suite finds its own and no others.
const META := "spawned_by_CorpseBurstModifier"


func _config() -> Dictionary:
	return GameConfig.section("modifiers.corpse_burst")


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


## A kill of a body standing at `at`, emitted the way `Damage.deal()` emits `on_kill`.
func _kill(holder: Node2D, at: Vector2, ctx: DamageContext = null) -> void:
	var victim := Node2D.new()
	auto_free(victim)
	add_child(victim)
	victim.global_position = at
	if ctx == null:
		ctx = DamageContext.new()
	ctx.target = victim
	holder.get_node("EventManager").emit_event("on_kill", {"damage_context": ctx})
	# The blast is spawned deferred, so let the frame flush before looking for it.
	await await_idle_frame()


func _blasts() -> Array:
	return get_tree().root.find_children("*", "Explosion", true, false).filter(
		func(node): return node.has_meta(META))


func after_test() -> void:
	for blast in _blasts():
		blast.queue_free()


func test_a_kill_bursts_where_the_enemy_died() -> void:
	var holder := _build_holder()
	_attach(holder, 1)

	await _kill(holder, Vector2(120, 80))

	assert_int(_blasts().size()).is_equal(1)
	assert_vector(_blasts()[0].global_position).is_equal(Vector2(120, 80))


## Item damage times the configured fraction times the `damage` stat. A stack adds
## `bonus_per_stack` of that, so the second stack hits harder, not twice as often.
func test_burst_damage_is_item_damage_times_the_fraction_and_grows_per_stack() -> void:
	var holder := _build_holder()
	var stats := holder.get_node("Stats") as Stats
	_attach(holder, 2)
	var cfg := _config()

	await _kill(holder, Vector2.ZERO)

	var one_stack := 10.0 * float(cfg["damage_fraction"]) * stats.get_stat("damage")
	assert_float(_blasts()[0].damage).is_equal_approx(one_stack * (1.0 + float(cfg["bonus_per_stack"])), 0.001)


## The blast's radius is the configured meters scaled by the holder's area stat, so doubling
## the stat doubles the blast (and a hard-coded radius would fail).
func test_burst_radius_follows_area_size_multiplier() -> void:
	var holder := _build_holder()
	var stats := holder.get_node("Stats") as Stats
	stats.set_base_stat("area_size_multiplier", 1.0)
	_attach(holder, 1)
	await _kill(holder, Vector2.ZERO)
	var plain_radius: float = _blasts()[0].radius
	assert_float(plain_radius).is_equal_approx(float(_config()["radius"]), 0.0001)
	_blasts()[0].queue_free()
	await await_idle_frame()

	stats.set_base_stat("area_size_multiplier", 2.0)
	await _kill(holder, Vector2.ZERO)

	var live := _blasts().filter(func(node): return not node.is_queued_for_deletion())
	assert_float(live[0].radius).is_equal_approx(plain_radius * 2.0, 0.0001)


## The blast is credited and crit-rolled as this modifier, and the hit that killed is one of
## its causes: the item-chain rule keys on both.
func test_the_blast_carries_the_modifier_and_the_causes_of_the_kill() -> void:
	var holder := _build_holder()
	var modifier := _attach(holder, 1)
	var other := BaseModifier.new()
	auto_free(other)
	var ctx := DamageContext.new()
	ctx.causes = [other]

	await _kill(holder, Vector2.ZERO, ctx)

	var blast: Explosion = _blasts()[0]
	assert_object(blast.item_effect).is_same(modifier)
	assert_array(blast.causes).contains([other])


## A kill the modifier's own burst made must not burst again, or one kill would chain through a pack
## forever. The idea's depth cap is not needed because of this rule.
func test_a_kill_made_by_its_own_burst_does_not_burst_again() -> void:
	var holder := _build_holder()
	var modifier := _attach(holder, 1)
	var ctx := DamageContext.new()
	ctx.item_effect = modifier

	await _kill(holder, Vector2.ZERO, ctx)

	assert_array(_blasts()).is_empty()


## What a blast does to a body: an item-effect hit that fires `on_hit`, so the crit and the
## Stage Damage credit work like the other item effects.
func test_a_blast_hit_is_an_item_effect_hit() -> void:
	var holder := _build_holder()
	var modifier := _attach(holder, 1)
	await _kill(holder, Vector2.ZERO)
	var blast: Explosion = _blasts()[0]
	var hits: Array = []
	holder.get_node("EventManager").subscribe("on_hit", func(event): hits.append(event["damage_context"]))

	var enemy: Enemy = auto_free(load(WeaponTestSupport.ENEMY_SCENE).instantiate())
	add_child(enemy)
	WeaponTestSupport.give_enemy_health(enemy)
	blast.do_damage(enemy)

	assert_int(hits.size()).is_equal(1)
	assert_object(hits[0].item_effect).is_same(modifier)
	assert_bool(hits[0].tags.has("explosion")).is_true()


## The card gives the player the radius in meters, scaled by their area stat, and the damage as
## a multiple of item damage.
func test_tooltip_states_the_radius_in_meters_and_the_damage_multiple() -> void:
	var holder := _build_holder()
	var stats := holder.get_node("Stats") as Stats
	stats.set_base_stat("area_size_multiplier", 2.0)
	var modifier := _attach(holder, 1)
	var cfg := _config()

	var text := ItemTooltip.effect_row(ItemTooltip.display_from_node(modifier, "corpse"), stats).text

	var base := ItemTooltip.format_value(snappedf(float(cfg["radius"]), 0.01))
	var scaled := ItemTooltip.format_value(snappedf(float(cfg["radius"]) * 2.0, 0.01))
	assert_str(text).contains("%s (%s) m radius" % [base, scaled])
	assert_str(modifier.get_tooltip_stats()).contains("%sx item damage" % str(float(cfg["damage_fraction"])))
	# A template that failed to format comes back with its placeholders still in it.
	assert_str(text).not_contains("%s")
	assert_str(text).not_contains("%d")


## Every effect that explodes prints its radius as "base (scaled) m", through the shop path (a display
## read off the bare scene, then the holder's stats applied). Looped: one rule, three modifiers.
func test_every_explosion_effect_card_shows_base_and_scaled_radius() -> void:
	var holder := _build_holder()
	var stats := holder.get_node("Stats") as Stats
	stats.set_base_stat("area_size_multiplier", 2.0)
	for path in [SCENE,
			"res://src/Systems/Items/modifiers/bombOnHitModifier.tscn",
			"res://src/Systems/Items/modifiers/ProjectileExplosionModifier.tscn"]:
		var display := ItemTooltip.resolve_effect_display(load(path))
		var base := float(display["explosion_radius"])
		assert_float(base).override_failure_message("%s reports no blast radius" % path).is_greater(0.0)
		var text := ItemTooltip.effect_row(display, stats).text
		var expected := "%s (%s) m radius" % [
			ItemTooltip.format_value(snappedf(base, 0.01)), ItemTooltip.format_value(snappedf(base * 2.0, 0.01))]
		assert_str(text).override_failure_message(path).contains(expected)
