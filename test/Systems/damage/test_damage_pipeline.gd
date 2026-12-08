# `Damage.deal()`, the one entry point every damage source
# uses, and the rules it owns: crit, armor, listener phases, and which hits
# count as a direct hit (`on_hit`).
class_name DamagePipelineTest
extends GdUnitTestSuite

const PISTOL := "res://src/Resources/weapons/Pistol.tres"
const BIG_HEALTH := 1000.0

var _log: Array[String] = []


## An entity the way every scene builds one: EventManager, Stats and Health
## siblings under one node.
func _entity(entity_name: String) -> Node2D:
	var entity := Node2D.new()
	entity.name = entity_name
	var bus := EventManager.new()
	bus.name = "EventManager"
	entity.add_child(bus)
	var stats := Stats.new()
	stats.name = "Stats"
	stats.event_manager = bus
	entity.add_child(stats)
	var health := Health.new()
	health.name = "Health"
	health.event_manager = bus
	entity.add_child(health)
	auto_free(entity)
	add_child(entity)
	stats.set_base_stat("health", BIG_HEALTH)
	health.current_health = BIG_HEALTH
	return entity


func _bus(entity: Node) -> EventManager:
	return entity.get_node("EventManager")


func _stats(entity: Node) -> Stats:
	return entity.get_node("Stats")


func _health(entity: Node) -> Health:
	return entity.get_node("Health")


func _record(bus: EventManager, events: Array, prefix: String) -> void:
	for event_name in events:
		bus.subscribe(event_name, func(_e): _log.append(prefix + event_name))


func _hit(target: Node, amount: float, weapon: BaseWeapon = null) -> DamageContext:
	var ctx := DamageContext.new()
	ctx.target = target
	ctx.base_amount = amount
	ctx.final_amount = amount
	ctx.weapon = weapon
	return ctx


## A weapon that crits on every hit, for tests that are about what happens after
## the crit roll and must not depend on the roll.
func _certain_crit_weapon(crit_multiplier: float = 2.0) -> BaseWeapon:
	var weapon := BaseWeapon.new()
	weapon.crit_chance = 1.0
	weapon.crit_multiplier = crit_multiplier
	return weapon


func before_test() -> void:
	_log.clear()


# ---------------- order and direct hits ----------------

func test_events_run_in_pipeline_order() -> void:
	var attacker := _entity("Attacker")
	var target := _entity("Target")
	_record(_bus(attacker), ["before_deal_damage", "on_crit", "after_deal_damage", "on_hit", "on_kill"], "a:")
	_record(_bus(target), ["before_take_damage", "after_take_damage", "on_death"], "t:")

	var ctx := _hit(target, BIG_HEALTH * 10.0, _certain_crit_weapon())
	assert_bool(Damage.deal(ctx, _bus(attacker))).is_true()

	assert_array(_log).is_equal([
		"a:before_deal_damage", "a:on_crit",
		"t:before_take_damage", "t:on_death", "t:after_take_damage",
		"a:after_deal_damage", "a:on_hit", "a:on_kill"])
	assert_object(ctx.attacker).is_same(attacker)


func test_hit_without_a_weapon_is_not_a_direct_hit() -> void:
	var attacker := _entity("Attacker")
	var target := _entity("Target")
	_record(_bus(attacker), ["after_deal_damage", "on_hit", "on_kill"], "")

	Damage.deal(_hit(target, BIG_HEALTH * 10.0), _bus(attacker))

	# An explosion, shuriken or poison tick still reports damage and kills, but never
	# procs on-hit effects, so secondary damage cannot chain into more of itself.
	assert_array(_log).is_equal(["after_deal_damage", "on_kill"])


## An item modifier's own hit is a direct hit like a weapon's: it fires `on_hit`, so
## every on-hit listener (shurikens, poison, knockback) can react to it.
func test_item_effect_hit_fires_on_hit_like_a_weapon_hit() -> void:
	var attacker := _entity("Attacker")
	var target := _entity("Target")
	_record(_bus(attacker), ["after_deal_damage", "on_hit", "on_kill"], "")

	var ctx := _hit(target, BIG_HEALTH * 10.0)
	ctx.item_effect = _item_effect(SHURIKEN_MODIFIER)
	Damage.deal(ctx, _bus(attacker))

	assert_array(_log).is_equal(["after_deal_damage", "on_hit", "on_kill"])


func test_dead_target_is_rejected_silently() -> void:
	var attacker := _entity("Attacker")
	var target := _entity("Target")
	Damage.deal(_hit(target, BIG_HEALTH * 10.0, BaseWeapon.new()), _bus(attacker))
	_log.clear()
	_record(_bus(attacker), ["after_deal_damage", "on_hit", "on_kill"], "")

	assert_bool(Damage.deal(_hit(target, 5.0, BaseWeapon.new()), _bus(attacker))).is_false()
	assert_array(_log).is_empty()


## The weapon is credited with the amount the hit actually did (after armor), so
## the stage total matches what the target lost.
func test_direct_hit_adds_its_damage_to_the_weapon() -> void:
	var attacker := _entity("Attacker")
	var target := _entity("Target")
	var weapon := BaseWeapon.new()

	var ctx := _hit(target, 10.0, weapon)
	assert_bool(Damage.deal(ctx, _bus(attacker))).is_true()

	assert_float(weapon.damage_this_stage).is_equal_approx(ctx.final_amount, 0.001)


# ---------------- crit ----------------

## The weapon owns its crit chance and the holder's `critical_chance_increase`
## scales it: a 15% weapon with +50% crit chance crits 22.5% of the time. The test
## sets both inputs, so the expectation is the rule, not a balance value.
func test_crit_chance_is_the_weapon_chance_raised_by_the_holder_increase() -> void:
	var attacker := _entity("Attacker")
	_stats(attacker).add_modifier({"critical_chance_increase": {"flat": 0.5}})
	var weapon := BaseWeapon.new()
	weapon.crit_chance = 0.15

	assert_float(weapon.crit_chance_with(_stats(attacker))).is_equal_approx(0.225, 0.001)
	assert_float(weapon.crit_chance_with(null)).is_equal_approx(0.15, 0.001)


## The increase multiplies the weapon's own chance, so a weapon with no base chance
## has nothing for a stat to raise: a stat alone never makes a weapon crit.
func test_weapon_without_a_base_crit_chance_never_crits_however_large_the_increase() -> void:
	var attacker := _entity("Attacker")
	var target := _entity("Target")
	_stats(attacker).add_modifier({"critical_chance_increase": {"flat": 100.0}})
	for i in 50:
		var ctx := _hit(target, 1.0, BaseWeapon.new())
		Damage.deal(ctx, _bus(attacker))
		assert_bool(ctx.is_crit).is_false()


func test_a_certain_crit_multiplies_by_the_weapon_crit_multiplier() -> void:
	var attacker := _entity("Attacker")
	var target := _entity("Target")
	var weapon := _certain_crit_weapon(2.0)

	var ctx := _hit(target, 10.0, weapon)
	Damage.deal(ctx, _bus(attacker))

	assert_bool(ctx.is_crit).is_true()
	assert_float(ctx.final_amount).is_equal_approx(10.0 * weapon.crit_multiplier, 0.001)


## The holder's `critical_multiplier_increase` scales the weapon's multiplier the
## same way the chance increase scales the chance.
func test_crit_multiplier_is_the_weapon_multiplier_raised_by_the_holder_increase() -> void:
	var attacker := _entity("Attacker")
	var target := _entity("Target")
	_stats(attacker).add_modifier({"critical_multiplier_increase": {"flat": 0.5}})
	var weapon := _certain_crit_weapon(2.0)

	var ctx := _hit(target, 10.0, weapon)
	Damage.deal(ctx, _bus(attacker))

	assert_float(weapon.crit_multiplier_with(_stats(attacker))).is_equal_approx(3.0, 0.001)
	assert_float(ctx.final_amount).is_equal_approx(30.0, 0.001)


## Above 100% chance the whole part is a guaranteed crit and the remainder is the
## chance of one more, so a 150% weapon crits once always and twice half the time.
## The second stack is another whole multiplier (6x for a 3x weapon), not the
## multiplier squared (9x), so a rebalance of `crit_multiplier` stays linear.
func test_crit_above_100_percent_stacks_the_multiplier_linearly() -> void:
	var attacker := _entity("Attacker")
	var target := _entity("Target")
	_stats(attacker).add_modifier({"critical_chance_increase": {"flat": 0.5}})
	var weapon := _certain_crit_weapon(3.0)   # 1.0 * 1.5 = 1.5 final chance
	var seen := {}
	for i in 50:
		var ctx := _hit(target, 1.0, weapon)
		Damage.deal(ctx, _bus(attacker))
		assert_bool(ctx.is_crit).is_true()
		seen[ctx.crit_stacks] = true
		assert_float(ctx.final_amount).is_equal_approx(weapon.crit_multiplier * ctx.crit_stacks, 0.001)
	assert_array(seen.keys()).contains_exactly_in_any_order([1, 2])


## 250% is two guaranteed stacks plus a 50% chance of a third, so no hit ever lands
## as a single crit.
func test_crit_at_250_percent_stacks_at_least_twice() -> void:
	var attacker := _entity("Attacker")
	var target := _entity("Target")
	_stats(attacker).add_modifier({"critical_chance_increase": {"flat": 1.5}})
	var weapon := _certain_crit_weapon(3.0)   # 1.0 * 2.5 = 2.5 final chance
	var seen := {}
	for i in 50:
		var ctx := _hit(target, 1.0, weapon)
		Damage.deal(ctx, _bus(attacker))
		seen[ctx.crit_stacks] = true
		assert_float(ctx.final_amount).is_equal_approx(weapon.crit_multiplier * ctx.crit_stacks, 0.001)
	assert_array(seen.keys()).contains_exactly_in_any_order([2, 3])


func test_damage_that_cannot_crit_never_crits() -> void:
	var attacker := _entity("Attacker")
	var target := _entity("Target")
	var ctx := _hit(target, 10.0, _certain_crit_weapon())
	ctx.can_crit = false
	Damage.deal(ctx, _bus(attacker))
	assert_bool(ctx.is_crit).is_false()
	assert_float(ctx.final_amount).is_equal(10.0)


## Crit belongs to the source of a hit. Damage with neither a weapon nor an item
## effect behind it (explosions, poison, modifier-spawned damage) cannot crit,
## however the holder's stats are set.
func test_damage_with_no_weapon_or_item_effect_never_crits() -> void:
	var attacker := _entity("Attacker")
	var target := _entity("Target")
	_stats(attacker).add_modifier({"critical_chance_increase": {"flat": 100.0}})
	var crits: Array = []
	_bus(attacker).subscribe("on_crit", func(e): crits.append(e))

	for i in 50:
		Damage.deal(_hit(target, 1.0), _bus(attacker))

	assert_array(crits).is_empty()


# ---------------- item crit ----------------

const SHURIKEN_MODIFIER := "res://src/Systems/Items/modifiers/SpinningShurikensModifier.tscn"
const REFLECT_MODIFIER := "res://src/Systems/Items/modifiers/ReflectProjectilesModifier.tscn"


## An item effect's own damage, as the shuriken and reflect modifiers build it.
func _item_effect(scene: String) -> BaseModifier:
	return auto_free(load(scene).instantiate())


## Raises the holder's `critical_chance_increase` so the effect's chance is exactly
## 1.0, one guaranteed crit stack and no roll to miss. Derived from the effect's own
## base chance, so the test does not pin a balance value. Rounding the increase up
## instead would leave a remainder chance of a second stack, which the callers below
## do not expect.
func _make_item_crit_certain(entity: Node, effect: BaseModifier) -> void:
	var base := effect.item_crit_chance_with(null)
	assert_float(base).is_greater(0.0)
	_stats(entity).add_modifier({"critical_chance_increase": {"flat": 1.0 / base - 1.0}})


## The item effect's chance is its own number raised by the holder's increase, the
## same rule a weapon's chance follows.
func test_item_effect_crit_chance_is_its_own_chance_raised_by_the_holder_increase() -> void:
	var attacker := _entity("Attacker")
	var effect := _item_effect(SHURIKEN_MODIFIER)
	var base := effect.item_crit_chance_with(null)
	_stats(attacker).add_modifier({"critical_chance_increase": {"flat": 0.5}})

	assert_float(effect.item_crit_chance_with(_stats(attacker))).is_equal_approx(base * 1.5, 0.001)


func test_item_effect_damage_crits_and_multiplies_by_its_own_multiplier() -> void:
	var attacker := _entity("Attacker")
	var target := _entity("Target")
	var effect := _item_effect(SHURIKEN_MODIFIER)
	_make_item_crit_certain(attacker, effect)
	var crits: Array = []
	_bus(attacker).subscribe("on_crit", func(e): crits.append(e))

	var ctx := _hit(target, 10.0)
	ctx.item_effect = effect
	Damage.deal(ctx, _bus(attacker))

	assert_bool(ctx.is_crit).is_true()
	assert_array(crits).has_size(1)
	assert_float(ctx.final_amount).is_equal_approx(10.0 * effect.item_crit_multiplier_with(_stats(attacker)), 0.001)


## A reflected shot is an item effect too: the projectile carries the modifier that
## fired it, so its hit rolls that modifier's crit.
func test_reflected_projectile_hit_crits_from_the_modifier_that_fired_it() -> void:
	var attacker := _entity("Attacker")
	var target := _entity("Target")
	var effect := _item_effect(REFLECT_MODIFIER)
	_make_item_crit_certain(attacker, effect)
	var crits: Array = []
	_bus(attacker).subscribe("on_crit", func(e): crits.append(e))

	var projectile := Projectile.new()
	auto_free(projectile)
	projectile.damage = 10.0
	projectile.attachEventManager(_bus(attacker))
	projectile.item_effect = effect
	var health_before := _health(target).current_health
	projectile.do_damage(target)

	assert_array(crits).has_size(1)
	var dealt := health_before - _health(target).current_health
	assert_float(dealt).is_equal_approx(10.0 * effect.item_crit_multiplier_with(_stats(attacker)), 0.001)


# ---------------- armor ----------------

func test_target_armor_stat_reduces_damage_without_any_item() -> void:
	var attacker := _entity("Attacker")
	var target := _entity("Target")
	_stats(target).set_base_stat("armor", 10.0)

	var ctx := _hit(target, 20.0)
	Damage.deal(ctx, _bus(attacker))

	assert_float(ctx.final_amount).is_equal_approx(20.0 * Damage.armor_multiplier(10.0), 0.001)
	assert_float(ctx.final_amount).is_less(20.0)


func test_armor_multiplier_shape() -> void:
	assert_float(Damage.armor_multiplier(0.0)).is_equal(1.0)
	assert_float(Damage.armor_multiplier(10.0)).is_less(1.0)
	assert_float(Damage.armor_multiplier(20.0)).is_less(Damage.armor_multiplier(10.0))
	assert_float(Damage.armor_multiplier(-5.0)).is_greater(1.0)


## Several armor sources live in the one stat, so a hit is reduced once.
func test_two_armor_items_reduce_once_by_the_summed_stat() -> void:
	var attacker := _entity("Attacker")
	var target := _entity("Target")
	_stats(target).add_modifier({"armor": {"flat": 4.0}})
	_stats(target).add_modifier({"armor": {"flat": 6.0}})

	var ctx := _hit(target, 20.0)
	Damage.deal(ctx, _bus(attacker))

	assert_float(ctx.final_amount).is_equal_approx(20.0 * Damage.armor_multiplier(10.0), 0.001)


# ---------------- listener phases ----------------

func test_listeners_run_by_phase_not_by_subscription_order() -> void:
	var bus := EventManager.new()
	auto_free(bus)
	bus.subscribe("on_hit", func(_e): _log.append("observe"), Damage.PHASE_OBSERVE)
	bus.subscribe("on_hit", func(_e): _log.append("absorb"), Damage.PHASE_ABSORB)
	bus.subscribe("on_hit", func(_e): _log.append("modify"))
	bus.subscribe("on_hit", func(_e): _log.append("mitigate"), Damage.PHASE_MITIGATE)
	bus.subscribe("on_hit", func(_e): _log.append("modify2"))

	bus.emit_event("on_hit", {"damage_context": DamageContext.new()})

	assert_array(_log).is_equal(["modify", "modify2", "mitigate", "absorb", "observe"])


func test_unsubscribe_keeps_phases_aligned() -> void:
	var bus := EventManager.new()
	auto_free(bus)
	var first := func(_e): _log.append("first")
	bus.subscribe("on_hit", first, Damage.PHASE_MITIGATE)
	bus.subscribe("on_hit", func(_e): _log.append("late"), Damage.PHASE_OBSERVE)
	bus.unsubscribe("on_hit", first)
	bus.subscribe("on_hit", func(_e): _log.append("early"))

	bus.emit_event("on_hit", {"damage_context": DamageContext.new()})

	assert_array(_log).is_equal(["early", "late"])


# ---------------- end to end ----------------

## The real player and a real weapon. The test raises that weapon's own crit chance
## to certain, so the assertion does not depend on the roll.
func test_player_weapon_crits_from_its_own_chance() -> void:
	var runner := scene_runner(WeaponTestSupport.TEST_SCENE)
	var test_scene := runner.scene()
	runner.set_time_factor(5)
	get_tree().current_scene = test_scene

	var enemy: Enemy = test_scene.get_node("Enemy")
	var e_health := WeaponTestSupport.give_enemy_health(enemy)
	var character: Character = test_scene.get_node("Character")
	var weapon := WeaponTestSupport.equip_only_weapon(character, PISTOL)
	weapon.crit_chance = 1.0
	var crits: Array = []
	character.event_manager.subscribe("on_crit", func(e): crits.append(e))

	@warning_ignore("redundant_await")
	await runner.simulate_frames(WeaponTestSupport.FRAMES)

	assert_float(WeaponTestSupport.health_left(e_health)).is_less(WeaponTestSupport.ENEMY_HEALTH)
	assert_bool(crits.is_empty()).override_failure_message(
		"a hit landed with a weapon crit_chance of 1.0 but did not crit").is_false()
	test_scene.free()


# ---------------- life leach ----------------

## Life leach is a chance to heal a flat amount, not a share of the damage: at a
## certain chance two very different hits heal the same configured amount.
func test_life_leach_heals_a_flat_amount_whatever_the_damage() -> void:
	var heal := float(GameConfig.section("life_leach").get("heal", 1.0))
	for damage in [5.0, 200.0]:
		var attacker := _entity("Attacker")
		var target := _entity("Target")
		_stats(attacker).add_modifier({"life_leach": {"flat": 1.0}})
		_health(attacker).current_health = BIG_HEALTH / 2.0

		Damage.deal(_hit(target, damage, BaseWeapon.new()), _bus(attacker))

		assert_float(_health(attacker).current_health).is_equal_approx(BIG_HEALTH / 2.0 + heal, 0.001)


## 250% is two guaranteed procs plus a 50% chance of a third.
func test_life_leach_above_100_percent_guarantees_whole_procs_and_rolls_the_rest() -> void:
	var heal := float(GameConfig.section("life_leach").get("heal", 1.0))
	var attacker := _entity("Attacker")
	var target := _entity("Target")
	_stats(attacker).add_modifier({"life_leach": {"flat": 2.5}})
	var seen := {}
	for i in 200:
		_health(attacker).current_health = BIG_HEALTH / 2.0
		Damage.deal(_hit(target, 1.0, BaseWeapon.new()), _bus(attacker))
		seen[roundi((_health(attacker).current_health - BIG_HEALTH / 2.0) / heal)] = true
	assert_array(seen.keys()).contains_exactly_in_any_order([2, 3])


func test_life_leach_chance_decides_how_often_a_hit_heals() -> void:
	var attacker := _entity("Attacker")
	var target := _entity("Target")
	_stats(attacker).add_modifier({"life_leach": {"flat": 0.5}})
	var heals := 0
	for i in 400:
		_health(attacker).current_health = BIG_HEALTH / 2.0
		Damage.deal(_hit(target, 1.0, BaseWeapon.new()), _bus(attacker))
		if _health(attacker).current_health > BIG_HEALTH / 2.0:
			heals += 1
	assert_int(heals).is_between(120, 280)


func test_no_life_leach_without_a_stat_or_a_weapon_or_item() -> void:
	var attacker := _entity("Attacker")
	var target := _entity("Target")
	_health(attacker).current_health = BIG_HEALTH / 2.0

	Damage.deal(_hit(target, 20.0, BaseWeapon.new()), _bus(attacker))
	assert_float(_health(attacker).current_health).is_equal(BIG_HEALTH / 2.0)

	_stats(attacker).add_modifier({"life_leach": {"flat": 0.5}})
	Damage.deal(_hit(target, 20.0), _bus(attacker))
	assert_float(_health(attacker).current_health).is_equal(BIG_HEALTH / 2.0)


## Life leach works on an item's own hit too, so Spinning Shurikens and Needle Explosion
## heal the holder the way a weapon does.
func test_item_effect_hit_leaches_like_a_weapon_hit() -> void:
	var heal := float(GameConfig.section("life_leach").get("heal", 1.0))
	var attacker := _entity("Attacker")
	var target := _entity("Target")
	_stats(attacker).add_modifier({"life_leach": {"flat": 1.0}})
	_health(attacker).current_health = BIG_HEALTH / 2.0

	var ctx := _hit(target, 20.0)
	ctx.item_effect = _item_effect(SHURIKEN_MODIFIER)
	Damage.deal(ctx, _bus(attacker))

	assert_float(_health(attacker).current_health).is_equal_approx(BIG_HEALTH / 2.0 + heal, 0.001)


func test_negative_life_leach_never_heals_or_hurts() -> void:
	var attacker := _entity("Attacker")
	var target := _entity("Target")
	_stats(attacker).add_modifier({"life_leach": {"flat": -0.5}})
	_health(attacker).current_health = BIG_HEALTH / 2.0

	for i in 20:
		Damage.deal(_hit(target, 20.0, BaseWeapon.new()), _bus(attacker))

	assert_float(_health(attacker).current_health).is_equal(BIG_HEALTH / 2.0)
