## The damage pipeline and the rules every hit obeys. See docs/systems/damage.md.
##
## `deal()` is the attacker half and the only way to hurt something;
## `Health.apply_damage()` is the defender half it calls. Crit and armor are
## core steps here: crit reads the weapon behind the hit, armor reads `Stats`.
## No item effect switches either on.
class_name Damage
extends RefCounted

## Listener phases for `EventManager.subscribe(event, listener, phase)`. Lower
## runs first, equal phases run in subscription order. A listener that changes
## `final_amount` picks the phase that says *how*, so the result never depends
## on which item was bought first.
const PHASE_MODIFY := 0        # grow or shrink the hit (bonus damage); the default
const PHASE_MITIGATE := 100    # block or reduce it (front shield)
const PHASE_ABSORB := 200      # soak what is left (energy shield)
const PHASE_OBSERVE := 1000    # read the settled number (visuals, triggered effects)


## Run one hit through the whole pipeline. `bus` is the attacker's EventManager
## (null for damage with no attacker). Returns true when the hit landed.
##
## Order: `before_deal_damage` -> crit roll -> `Health.apply_damage()` (armor ->
## `before_take_damage` -> subtract -> `on_death` -> `after_take_damage`) ->
## `after_deal_damage` -> `on_hit` (direct hits only) -> `on_kill`.
static func deal(ctx: DamageContext, bus: EventManager) -> bool:
	var health := _health_of(ctx.target)
	if health == null:
		return false
	if bus != null:
		if ctx.attacker == null:
			ctx.attacker = bus.get_parent()
		bus.emit_event("before_deal_damage", {"damage_context": ctx})
		_roll_crit(ctx, bus)
	_scale_enemy_damage(ctx)
	if not health.apply_damage(ctx):
		return false
	# Only a weapon's direct hit is credited to it; secondary damage has no weapon.
	if ctx.weapon != null:
		ctx.weapon.record_damage(ctx.final_amount)
	elif ctx.item_effect != null:
		ctx.item_effect.record_item_damage(ctx.final_amount)
	if bus != null:
		bus.emit_event("after_deal_damage", {"damage_context": ctx})
		# A direct hit is one a weapon or an item modifier landed. Plain secondary
		# damage (explosions, poison ticks, chain shots) carries neither, so it never
		# procs on-hit effects. An item's own hit does; the modifier itself is kept
		# from reacting to it by its subscriptions (see BaseModifier._guard_event).
		if ctx.weapon != null or ctx.item_effect != null:
			bus.emit_event("on_hit", {"damage_context": ctx})
			_apply_life_leach(ctx)
		if health.is_dead:
			bus.emit_event("on_kill", {"damage_context": ctx})
	return true


## Damage left after `armor`: 10 armor halves a hit, negative armor amplifies it.
static func armor_multiplier(armor: float) -> float:
	if armor >= 0.0:
		return 10.0 / (10.0 + armor)
	return 1.0 - armor / 10.0

## How much of its own number an enemy's hit actually lands, as a fraction.
## Every attack an enemy makes - contact, a gun, a boss coin or attack, a death
## blast - is multiplied by this, so the roster can be softened in one place
## instead of in each weapon `.tres`. `game_config.json` `enemies.scaling`
## (`0.5` = enemies deal half). A weapon shared with the player (Thorns, Pistol)
## is left alone for the player because the scaling keys off the *attacker*, not
## the weapon.
static func enemy_damage_multiplier() -> float:
	return float(GameConfig.section("enemies.scaling").get("damage_dealt_multiplier", 1.0))

## Applies [method enemy_damage_multiplier] to a hit an `Enemy` is dealing.
## Scaled after the crit roll and before armor, so it reduces the attacker's own
## output rather than the target's defence. A hit whose attacker is gone (a death
## burst that detonates after its corpse was freed) has no attacker to key off,
## so its source is responsible for scaling it - see `area_burst_on_enter.gd`.
static func _scale_enemy_damage(ctx: DamageContext) -> void:
	if is_instance_valid(ctx.attacker) and ctx.attacker is Enemy:
		ctx.final_amount *= enemy_damage_multiplier()


## The defender's armor step, run by `Health.apply_damage()` before any
## `before_take_damage` listener. Every armor source sums into the one stat, so
## a hit is reduced exactly once.
static func apply_armor(ctx: DamageContext, stats: Stats) -> void:
	if stats == null:
		return
	ctx.final_amount *= armor_multiplier(stats.get_stat("armor"))


## The modifiers behind a hit a modifier is about to deal: the hit's own causes plus the
## item that dealt it. A projectile or shuriken spawned from the hit carries this list.
static func causes_of(ctx: DamageContext) -> Array[BaseModifier]:
	var causes: Array[BaseModifier] = ctx.causes.duplicate()
	if ctx.item_effect != null:
		causes.append(ctx.item_effect)
	return causes


## Life leach: every direct hit has a `life_leach` chance (a fraction, 0.05 = 5%)
## to heal the attacker a flat `life_leach.heal` HP, whatever the hit's damage.
## Above 100% the whole part is guaranteed procs and the remainder is the chance
## of one more: 1.2 always heals once, and 20% of the time twice.
static func _apply_life_leach(ctx: DamageContext) -> void:
	if not is_instance_valid(ctx.attacker):
		return
	var stats := ctx.attacker.get_node_or_null("Stats") as Stats
	var health := _health_of(ctx.attacker)
	if stats == null or health == null:
		return
	var chance := maxf(stats.get_stat("life_leach"), 0.0)
	var procs := int(chance)
	if randf() < chance - floorf(chance):
		procs += 1
	if procs > 0:
		health.heal(procs * 1.0)


## Crit belongs to the source of a hit: the weapon behind it, or the item effect
## whose own damage it is. Each has its own chance and multiplier, both raised by the
## attacker's crit increase stats. Damage with neither never crits.
static func _roll_crit(ctx: DamageContext, bus: EventManager) -> void:
	if not ctx.can_crit or not is_instance_valid(ctx.attacker):
		return
	var stats := ctx.attacker.get_node_or_null("Stats") as Stats
	if stats == null:
		return
	var chance: float
	var multiplier: float
	if ctx.weapon != null:
		chance = ctx.weapon.crit_chance_with(stats)
		multiplier = ctx.weapon.crit_multiplier_with(stats)
	elif ctx.item_effect != null:
		chance = ctx.item_effect.item_crit_chance_with(stats)
		multiplier = ctx.item_effect.item_crit_multiplier_with(stats)
	else:
		return
	if randf() >= chance:
		return
	ctx.final_amount *= multiplier
	ctx.is_crit = true
	bus.emit_event("on_crit", {"damage_context": ctx})


static func _health_of(target: Node) -> Health:
	if not is_instance_valid(target):
		return null
	return target.get_node_or_null("Health") as Health
