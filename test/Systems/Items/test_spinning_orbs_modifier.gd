# SpinningOrbsModifier: one orb per direct hit, capped per stack. A hit at the cap
# refreshes the oldest orb instead of adding one, and only a weapon's hit can
# create an orb at all, so an orb's own damage never spawns more orbs.
class_name SpinningOrbsModifierTest
extends GdUnitTestSuite

const SCENE := "res://src/Systems/Items/modifiers/SpinningOrbsModifier.tscn"
const ORB := "res://src/Scenes/OrbitingOrb.tscn"


func _config() -> Dictionary:
	return GameConfig.section("spinning_orbs")


## The holder layout a modifier attaches to: EventManager and Stats siblings.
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


## A damage target with Health, so `Damage.deal()` can hit it.
func _build_target() -> Node2D:
	var target := Node2D.new()
	var em := EventManager.new()
	em.name = "EventManager"
	target.add_child(em)
	var stats := Stats.new()
	stats.name = "Stats"
	stats.event_manager = em
	target.add_child(stats)
	var health := Health.new()
	health.name = "Health"
	health.event_manager = em
	target.add_child(health)
	auto_free(target)
	add_child(target)
	stats.set_base_stat("health", 1000.0)
	health.current_health = 1000.0
	return target


## One stack from the shared attach contract, then one more per extra stack.
func _attach(holder: Node2D, stacks: int):
	var modifier = BaseModifier.attach(load(SCENE), holder, holder.get_node("EventManager"))
	for i in range(1, stacks):
		modifier.add_stack(true)
	return modifier


func _orbs(holder: Node) -> Array:
	return holder.get_children().filter(func(child): return child is SpinningOrb)


## A direct hit, emitted the way `Damage.deal()` emits `on_hit`: a weapon is behind it.
func _direct_hit(holder: Node2D) -> void:
	var ctx := DamageContext.new()
	ctx.weapon = BaseWeapon.new()
	holder.get_node("EventManager").emit_event("on_hit", {"damage_context": ctx})
	# The modifier spawns its orb deferred, so let the frame flush first.
	await await_idle_frame()


func test_each_direct_hit_adds_one_orb_until_the_stack_cap() -> void:
	var holder := _build_holder()
	_attach(holder, 2)
	var cap := int(_config()["orbs_per_stack"]) * 2
	for hit in cap:
		await _direct_hit(holder)
		assert_int(_orbs(holder).size()).is_equal(hit + 1)
	await _direct_hit(holder)
	assert_int(_orbs(holder).size()).is_equal(cap)


func test_hit_at_the_cap_refreshes_the_oldest_orb_not_a_new_one() -> void:
	var holder := _build_holder()
	_attach(holder, 1)
	var cap := int(_config()["orbs_per_stack"])
	for i in cap:
		await _direct_hit(holder)
	var orbs := _orbs(holder)
	var oldest: SpinningOrb = orbs[0]
	var newest: SpinningOrb = orbs[-1]
	oldest.life_left = 0.1
	newest.life_left = 0.1
	await _direct_hit(holder)
	assert_int(_orbs(holder).size()).is_equal(cap)
	assert_float(oldest.life_left).is_greater(float(_config()["duration"]) - 0.5)
	assert_float(newest.life_left).is_less(0.5)


func test_a_refresh_leaves_every_orb_where_it_is() -> void:
	# A refresh only resets a timer. The whole ring keeps spinning together, so
	# every orb moves by the same angle between the two reads and none jumps.
	var holder := _build_holder()
	_attach(holder, 1)
	var cap := int(_config()["orbs_per_stack"])
	for i in cap:
		await _direct_hit(holder)
	await await_idle_frame()
	var angles_before := _world_angles(holder)
	await _direct_hit(holder)
	await await_idle_frame()
	await await_idle_frame()
	var angles_after := _world_angles(holder)
	assert_int(angles_after.size()).is_equal(cap)
	var first: SpinningOrb = angles_before.keys()[0]
	var spun := fposmod(angles_after[first] - angles_before[first], 360.0)
	for orb in angles_before:
		var moved := fposmod(angles_after[orb] - angles_before[orb], 360.0)
		assert_float(moved).is_equal_approx(spun, 0.5)


func test_orbs_spawned_at_different_times_still_sit_evenly() -> void:
	# Each orb used to keep its own spin clock from its spawn, so a second orb
	# spawned a second later sat on top of the first even with a 180 degree offset.
	var holder := _build_holder()
	_attach(holder, 1)
	await _direct_hit(holder)
	for i in 60:
		await await_idle_frame()
	await _direct_hit(holder)
	await await_idle_frame()
	await await_idle_frame()
	_assert_evenly_spaced(holder, int(_config()["orbs_per_stack"]))


func test_fast_hits_keep_every_orb_alive() -> void:
	var holder := _build_holder()
	_attach(holder, 1)
	var cap := int(_config()["orbs_per_stack"])
	for i in cap:
		await _direct_hit(holder)
	# Two orb lifetimes of a hit every frame (the runner runs at 60 fps). Each hit
	# refreshes one orb, so no orb ever runs out while the hits keep coming.
	var duration := float(_config()["duration"])
	for i in int(ceil(duration * 2.0 * 60.0)):
		await _direct_hit(holder)
	assert_int(_orbs(holder).size()).is_equal(cap)


func test_an_orb_that_is_not_refreshed_expires() -> void:
	var holder := _build_holder()
	_attach(holder, 1)
	await _direct_hit(holder)
	for orb in _orbs(holder):
		orb.life_left = 0.05
	for i in 10:
		await await_idle_frame()
	assert_int(_orbs(holder).size()).is_equal(0)


func test_damage_without_a_weapon_never_creates_an_orb() -> void:
	# An orb's own hit carries no weapon, so `Damage.deal()` never emits `on_hit`
	# for it, and it is tagged so the modifier would skip it anyway.
	var holder := _build_holder()
	var modifier = _attach(holder, 1)
	var ctx := DamageContext.new()
	ctx.target = _build_target()
	ctx.base_amount = 1.0
	ctx.final_amount = 1.0
	ctx.tags.append(str(modifier.get("modifier_meta")))
	Damage.deal(ctx, holder.get_node("EventManager"))
	await await_idle_frame()
	assert_int(_orbs(holder).size()).is_equal(0)


## The scene must ship every cut clip, or a hit spawns its orb silently.
func test_scene_has_every_cut_hit_sound() -> void:
	var modifier = auto_free(load(SCENE).instantiate())
	var clips := 0
	for file in DirAccess.get_files_at("res://src/Assets/sounds/spinning_orbs/hit"):
		if file.ends_with(".wav"):
			clips += 1
	assert_int(modifier.hit_sounds.size()).is_equal(clips)


## The sound belongs to the orb touching an enemy, not to the weapon hit that spawns
## it: the spawning hit itself stays silent.
func test_a_direct_hit_that_spawns_an_orb_plays_no_sound() -> void:
	SoundTestSupport.release_all_players()
	var holder := _build_holder()
	_attach(holder, 1)
	SoundManager.sounds_to_play.clear()
	var ctx := DamageContext.new()
	ctx.weapon = BaseWeapon.new()
	holder.get_node("EventManager").emit_event("on_hit", {"damage_context": ctx})
	assert_int(SoundManager.sounds_to_play.size()).is_equal(0)


## The queue drains in `_process`, so the clip is checked in the same call as the contact.
func test_an_orb_touching_an_enemy_queues_one_of_the_hit_sounds() -> void:
	SoundTestSupport.release_all_players()
	var holder := _build_holder()
	var modifier = _attach(holder, 1)
	var orb: SpinningOrb = load(ORB).instantiate()
	orb.orbit_center = holder
	orb.event_manager = holder.get_node("EventManager")
	orb.hit_sounds = modifier.hit_sounds
	holder.add_child(orb)
	orb.overlapping_bodies.append(_build_target())
	SoundManager.sounds_to_play.clear()
	orb._deal_contact_damage()
	assert_int(SoundManager.sounds_to_play.size()).is_equal(1)
	assert_bool(modifier.hit_sounds.has(SoundManager.sounds_to_play[0][SoundManager.SOUND])).is_true()
	SoundManager.sounds_to_play.clear()


func test_damage_without_a_weapon_stays_silent() -> void:
	SoundTestSupport.release_all_players()
	var holder := _build_holder()
	_attach(holder, 1)
	SoundManager.sounds_to_play.clear()
	holder.get_node("EventManager").emit_event("on_hit", {"damage_context": DamageContext.new()})
	assert_int(SoundManager.sounds_to_play.size()).is_equal(0)


func test_tooltip_states_the_damage_share_and_orbs_per_stack() -> void:
	# Crit is not in this line: the item card shows it with the holder's increase.
	var holder := _build_holder()
	var modifier = _attach(holder, 1)
	var expected := "Orbs hit for %d%% of item damage.\n+%d orbs per stack." % [
		roundi(float(_config()["damage_fraction"]) * 100.0),
		int(_config()["orbs_per_stack"]),
	]
	assert_str(modifier.get_tooltip_stats()).is_equal(expected)


## An orb's hit rolls the same crit a weapon's hit does, from the orb's own chance.
## The holder's increase is raised until the chance is certain, so the roll cannot miss.
func test_orb_hit_crits_once_its_chance_is_certain() -> void:
	var holder := _build_holder()
	var modifier = _attach(holder, 1)
	var base: float = modifier.item_crit_chance_with(null)
	holder.get_node("Stats").add_modifier({"critical_chance_increase": {"flat": float(ceili(1.0 / base))}})
	await _direct_hit(holder)
	var orb: SpinningOrb = _orbs(holder)[0]
	var crits: Array = []
	holder.get_node("EventManager").subscribe("on_crit", func(e): crits.append(e))
	orb.overlapping_bodies.append(_build_target())
	orb._deal_contact_damage()
	assert_array(crits).has_size(1)


func test_orbs_deal_damage_from_stats_that_were_set_before_attach() -> void:
	# The item's stats land before its effect attaches, so no on_stat_changes event
	# reaches the modifier. The orb must still read the live stat, not a cache that
	# was never filled, or the first orbs deal 0 damage (the sandbox case).
	var holder := _build_holder()
	var stats: Stats = holder.get_node("Stats")
	stats.set_base_stat("item_damage", 10.0)
	_attach(holder, 1)
	await _direct_hit(holder)
	var orb: SpinningOrb = _orbs(holder)[0]
	var expected := stats.get_stat("item_damage") * float(_config()["damage_fraction"]) * stats.get_stat("damage")
	assert_float(orb.damage).is_greater(0.0)
	assert_float(orb.damage).is_equal_approx(expected, 0.0001)


func test_orbs_are_evenly_spaced_around_the_orbit_as_they_are_added() -> void:
	var holder := _build_holder()
	_attach(holder, 2)
	var cap := int(_config()["orbs_per_stack"]) * 2
	for i in cap:
		await _direct_hit(holder)
		await await_idle_frame()
		assert_int(_orbs(holder).size()).is_equal(i + 1)
		_assert_evenly_spaced(holder, cap)


func test_a_burst_of_hits_spawns_orbs_at_distinct_even_positions() -> void:
	# Hits faster than a frame must not stack every orb on one spot.
	var holder := _build_holder()
	_attach(holder, 2)
	var cap := int(_config()["orbs_per_stack"]) * 2
	for i in cap:
		holder.get_node("EventManager").emit_event("on_hit", {"damage_context": _weapon_hit()})
	await await_idle_frame()
	await await_idle_frame()
	_assert_evenly_spaced(holder, cap)


func test_orbs_respace_when_one_expires() -> void:
	var holder := _build_holder()
	_attach(holder, 1)
	var cap := int(_config()["orbs_per_stack"])
	for i in cap:
		await _direct_hit(holder)
	await await_idle_frame()
	_orbs(holder)[0].life_left = 0.01
	for i in 3:
		await await_idle_frame()
	# The next hit refills the expired slot, and the new orb must not land on a survivor.
	await _direct_hit(holder)
	_assert_evenly_spaced(holder, cap)


## Where each live orb is drawn, as degrees around the holder.
func _world_angles(holder: Node2D) -> Dictionary:
	var angles := {}
	for orb in _orbs(holder):
		var from_centre: Vector2 = orb.global_position - holder.global_position
		angles[orb] = fposmod(rad_to_deg(from_centre.angle()), 360.0)
	return angles


## The orbit has `cap` evenly spaced slots, so the live orbs must be as far apart as
## the count allows: 2 orbs on a 4-slot orbit are 180 degrees apart, 4 are 90 apart.
## Checked on drawn positions, since that is what the player sees.
func _assert_evenly_spaced(holder: Node2D, cap: int) -> void:
	var angles: Array = _world_angles(holder).values()
	angles.sort()
	var count := angles.size()
	if count < 2:
		return
	var min_gap := 360.0 * floori(float(cap) / count) / cap
	for i in count:
		var gap := fposmod(angles[(i + 1) % count] - angles[i], 360.0)
		assert_float(gap).is_greater_equal(min_gap - 0.5)


func _weapon_hit() -> DamageContext:
	var ctx := DamageContext.new()
	ctx.weapon = BaseWeapon.new()
	return ctx


## The orb's damage is the item's own stage damage: it is credited to the item that
## holds the orb, and that item is the only place the number is read from.
## The modifier must sit under an ItemHolder for the credit to find its item.
func test_orb_damage_is_credited_to_the_item_that_holds_it() -> void:
	var holder := _build_holder()
	var item_holder := ItemHolder.new()
	item_holder.name = "ItemHolder"
	holder.add_child(item_holder)
	var item := Item.new()
	item.name = "Spinning Orbs"
	item.effect_scene = [load(SCENE)]
	item_holder.add_item(item)
	await _direct_hit(holder)
	var orb: SpinningOrb = _orbs(holder)[0]
	var target := _build_target()
	var health: Health = target.get_node("Health")
	var before := health.current_health
	orb.overlapping_bodies.append(target)
	orb._deal_contact_damage()
	var dealt := before - health.current_health
	assert_float(dealt).is_greater(0.0)
	assert_float(item.damage_this_stage).is_equal_approx(dealt, 0.001)


## Two copies of the same damaging item share one orb modifier, and each copy reports
## the full damage its modifier dealt: the number is global to the modifier, not split.
func test_every_copy_of_a_damaging_item_reports_the_full_damage() -> void:
	var holder := _build_holder()
	var item_holder := ItemHolder.new()
	item_holder.name = "ItemHolder"
	holder.add_child(item_holder)
	var first := Item.new()
	first.name = "Spinning Orbs"
	first.effect_scene = [load(SCENE)]
	var second := Item.new()
	second.name = "Spinning Orbs"
	second.effect_scene = [load(SCENE)]
	item_holder.add_item(first)
	item_holder.add_item(second)
	await _direct_hit(holder)
	var orb: SpinningOrb = _orbs(holder)[0]
	var target := _build_target()
	var health: Health = target.get_node("Health")
	var before := health.current_health
	orb.overlapping_bodies.append(target)
	orb._deal_contact_damage()
	var dealt := before - health.current_health
	assert_float(first.damage_this_stage).is_equal_approx(dealt, 0.001)
	assert_float(second.damage_this_stage).is_equal_approx(dealt, 0.001)
