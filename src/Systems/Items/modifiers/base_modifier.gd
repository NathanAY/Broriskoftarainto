# base_modifier.gd
## Base class for every effect modifier in Systems/Items/modifiers/.
##
## Owns the single source of truth for the stack bookkeeping contract and the
## common attachment plumbing so subclasses only carry their own trigger logic.
##
## Subclasses:
## - declare their own @export tuning values, display contract and per-stack math
## - implement `attachEventManager(em)` which caches the holder via
##   `_cache_holder(em)` and subscribes to the events they need
extends Node
class_name BaseModifier

## Whether a modifier is a net gain or a net cost for whoever holds it.
##
## This is purely a display concern, read by the UI through the same reflective
## contract as `display_name` / `tooltip_text`: `ItemTooltip` and
## `ItemFactory` pick it off an exported property, so a harmful modifier's
## effect line renders red on an item card instead of the default gold.
##
## It lives on the base rather than in a separate modifiers/negative/ directory
## precisely because that contract only sees exported properties - a folder
## would be invisible to the tooltip.
enum EffectKind {
	BENEFIT,  ## net gain; renders as the default heading gold
	COST,     ## net loss; renders red
}

var event_manager: EventManager = null
var holder: Node = null
var stats: Stats = null
var stacks: Array[bool] = []  # each entry = active/inactive

## When non-null, handler events must carry this exact weapon to fire.
## Weapon built-in modifiers bind to their owning weapon instance; item-pickup
## modifiers leave it null (holder-wide, unchanged behavior).
var bound_weapon: Object = null

## When non-empty, handler events must carry a weapon that has this class tag.
## Weapon-class set bonuses bind this way because the bonus is not attached to
## one weapon instance: it has to reach every weapon of the class held, now and
## after the next purchase.
var bound_class: String = ""

## Declares this modifier as a BENEFIT or a COST for UI colouring. Defaults to
## BENEFIT so every existing modifier keeps rendering exactly as before.
@export var effect_kind: EffectKind = EffectKind.BENEFIT

## Optional stat this modifier owns on the holder's Stats.
##
## The stat is dynamic: it exists while at least one modifier instance of this
## type (`provided_stat_owned = true`) is attached and is erased (reference-
## counted) when the last one detaches. The modifier only ever READS the stat
## through `get_provided_stat()`; it never writes it. That way stat items / buffs /
## debuffs compose with whatever the modifier installs, and can drive the value
## negative. Empty string = this modifier provides nothing.
@export var provided_stat: String = ""

## Base value installed on first claim of the owned stat. Ignored for non-owned stats.
@export var provided_stat_default: float = 0.0

## True = dynamic presence: claim on attach, release (erase) on last detach.
## False = the stat already exists on the holder; the modifier is a
## pure consumer and never claims/releases it.
@export var provided_stat_owned: bool = true

# Tracked subscriptions so detach can unregister before freeing (the bus crashes
# on freed listeners). Each entry: [event_name, callable].
var _subscriptions: Array = []

## What this modifier has published into the holder's SHARED stats of its own,
## keyed by stat name -> the modifier dict it added to `Stats.modifiers`.
##
## `provided_stat_owned = false` means the modifier does not claim the stat, but
## it may still have to WRITE it: the regen modifiers grant a per-stack rate
## that no character declares. Publishing it is what
## makes the amount visible - the stat panels list the stat, so an amount kept
## inside the modifier is an amount the player cannot see. [method detach] takes
## every entry back off again.
var _published_values: Dictionary = {}


## Publish `value` as `stat_name` on the holder's Stats, for whatever the caller
## already scaled by the active stacks.
##
## A published value is an ordinary modifier, so a stat item / buff / debuff on
## the same stat composes with it and can drive it negative - which is how a life
## drain ends up in the same row as the regen it cancels. Publishing zero is a
## removal rather than a no-op entry, so the stat stops being listed while the
## character has none of this.
func _publish_stat_value(stat_name: String, value: float) -> void:
	if not stats or stat_name.is_empty():
		return
	if is_equal_approx(value, _published_value(stat_name)):
		return
	_unpublish_stat_value(stat_name)
	if value != 0.0:
		var entry := {stat_name: {"flat": value}}
		_published_values[stat_name] = entry
		stats.add_modifier(entry)


## Take one published value back off the Stats. Safe to call for a stat that was
## never published, and on a holder whose Stats node has already gone.
func _unpublish_stat_value(stat_name: String) -> void:
	if not _published_values.has(stat_name):
		return
	var entry: Dictionary = _published_values[stat_name]
	_published_values.erase(stat_name)
	if is_instance_valid(stats):
		stats.remove_modifier(entry)


func _unpublish_all_stat_values() -> void:
	for stat_name in _published_values.keys():
		_unpublish_stat_value(stat_name)


## The value currently published under `stat_name`, or 0.0 when nothing is.
func _published_value(stat_name: String) -> float:
	if not _published_values.has(stat_name):
		return 0.0
	return float(_published_values[stat_name].get(stat_name, {}).get("flat", 0.0))

## Subscribe and record the pair. When this modifier is bound to a weapon
## (`bound_weapon != null`), the listener is auto-wrapped so it only reacts to
## events from that weapon. That way per-handler `_is_bound_event` guards are
## unnecessary: any modifier that subscribes via `_subscribe` is correctly scoped
## the moment a weapon binds it. Unbound modifiers (item-pickup path) get the raw
## listener with zero behavior change.
func _subscribe(event_name: String, listener: Callable, phase: int = 0) -> void:
	var effective := Callable(self, "_guard_event").bind(listener)
	_subscriptions.append([event_name, effective])
	if event_manager:
		event_manager.subscribe(event_name, effective, phase)


## This modifier's block in the `modifiers.economy` config, keyed by its scene's
## file name (`GildedEdgeModifier`). Empty when there is none.
func _economy_config() -> Dictionary:
	var key := scene_file_path.get_file().get_basename()
	return GameConfig.section("modifiers.economy").get(key, {})

## Wrapper every subscription goes through: forwards `data` to the wrapped listener
## only when the event belongs to the bound weapon (or the modifier is unbound) and is
## not a hit this modifier dealt or caused. That is how an item can trigger other
## items' on-hit effects but never itself.
func _guard_event(data: Dictionary, listener: Callable) -> void:
	if _is_bound_event(data) and not _is_own_hit(data):
		listener.call(data)

## True when the damage in `data` was dealt by this modifier, or by a chain it started.
func _is_own_hit(data: Dictionary) -> bool:
	var ctx := data.get("damage_context") as DamageContext
	if ctx == null:
		return false
	return ctx.item_effect == self or ctx.causes.has(self)

func _unsubscribe_all() -> void:
	for sub in _subscriptions:
		if is_instance_valid(event_manager):
			event_manager.unsubscribe(sub[0], sub[1])
	_subscriptions.clear()

## True when this modifier may react to an event payload. Unbound modifiers
## react to everything; bound ones only to events from their weapon or from a
## weapon carrying their class.
func _is_bound_event(data: Dictionary) -> bool:
	if not bound_class.is_empty():
		var weapon := event_weapon(data)
		return weapon != null and weapon.has_method("has_class") and weapon.has_class(bound_class)
	if bound_weapon == null:
		return true
	return event_weapon(data) == bound_weapon

## The weapon behind an event: `on_attack` names it in the payload, damage
## events carry it on their `DamageContext`.
static func event_weapon(data: Dictionary) -> Object:
	if data.has("weapon"):
		return data["weapon"]
	var ctx := data.get("damage_context") as DamageContext
	return ctx.weapon if ctx else null

func _active_stacks() -> int:
	return max(1, stacks.count(true))

func add_stack(active: bool):
	stacks.append(active)
	_on_stacks_changed()

func remove_stack(index: int):
	if index >= 0 and index < stacks.size():
		stacks.remove_at(index)
	_on_stacks_changed()
	if stacks.is_empty():
		detach()

func set_stack_active(index: int, active: bool):
	if index >= 0 and index < stacks.size():
		stacks[index] = active
	_on_stacks_changed()

## Remove the most recently added stack. Used by `ItemHolder.remove_item`, which
## does not track which item instance maps to which stack index.
func remove_latest_stack():
	remove_stack(stacks.size() - 1)

## Override to react to stack bookkeeping (e.g. EnergyShield recomputes its cap).
func _on_stacks_changed() -> void:
	pass

## Cache `event_manager`, `holder` and `stats` for the entity this modifier is
## attached to. Called from each subclass's `attachEventManager`.
func _cache_holder(em: Node) -> void:
	event_manager = em
	holder = em.get_parent() if em else null
	stats = holder.get_node_or_null("Stats") if holder else null
	if not stats:
		var holder_name := str(holder.name) if holder else "<none>"
		push_warning("%s: Stats node not found under holder %s" % [name, holder_name])
	_claim_provided_stat()

## Live value of `provided_stat` to read in behavior handlers. Falls back to
## `provided_stat_default` when there is no Stats node yet.
func get_provided_stat() -> float:
	if provided_stat.is_empty() or not stats:
		return provided_stat_default
	return stats.get_stat(provided_stat)

## Claim the owned stat on the holder's Stats (first claim installs the base).
## Non-owning modifiers skip this — their stat already exists.
func _claim_provided_stat() -> void:
	if provided_stat.is_empty() or not stats or not provided_stat_owned:
		return
	stats.claim_provided_stat(provided_stat, provided_stat_default)

## Release the owned stat. Erases the key when the last claiming modifier detaches.
func _release_provided_stat() -> void:
	if provided_stat.is_empty() or not stats or not provided_stat_owned:
		return
	stats.release_provided_stat(provided_stat)

## Full detach: release the owned stat, take every published value back off the
## Stats, and unsubscribe all recorded subscriptions. Called by `remove_stack`
## when the last stack is removed; lifecycle owners (ItemHolder) may also call it
## directly before freeing the node.
func detach() -> void:
	_release_provided_stat()
	_unpublish_all_stat_values()
	_unsubscribe_all()

## The game_config section holding this modifier's own crit numbers (`crit_chance`,
## `crit_multiplier`) for the damage it deals itself. Empty = it never crits.
func crit_section() -> String:
	return ""

## Crit chance of the damage this modifier deals itself, as `holder_stats` sees it:
## its own chance times (1 + the holder's `critical_chance_increase`), the rule a
## weapon's chance follows. `Damage._roll_crit` reads it for an item-effect hit.
func item_crit_chance_with(holder_stats: Stats) -> float:
	return raised_by(_crit_setting("crit_chance", 0.0), holder_stats, "critical_chance_increase")

## Crit multiplier of the damage this modifier deals itself, raised by the holder's
## `critical_multiplier_increase` the way a weapon's multiplier is.
func item_crit_multiplier_with(holder_stats: Stats) -> float:
	return raised_by(_crit_setting("crit_multiplier", 1.0), holder_stats, "critical_multiplier_increase")

## The base crit numbers, read by the item card, which raises them with the holder's
## stats itself (see `ItemTooltip`). A chance of 0 means the card shows no crit.
func tooltip_item_crit_chance() -> float:
	return _crit_setting("crit_chance", 0.0)

func tooltip_item_crit_multiplier() -> float:
	return _crit_setting("crit_multiplier", 1.0)

## A crit number raised by one of the holder's crit increases: `base × (1 + increase)`,
## the rule a weapon's crit follows. With no holder the base comes back unchanged.
static func raised_by(base: float, holder_stats: Stats, increase_stat: String) -> float:
	if holder_stats == null:
		return base
	return base * (1.0 + holder_stats.get_stat(increase_stat))

func _crit_setting(key: String, fallback: float) -> float:
	if crit_section().is_empty():
		return fallback
	return float(GameConfig.section(crit_section()).get(key, fallback))

## Credits the item damage of one hit this modifier dealt to the items that hold it.
## Only a modifier attached under an ItemHolder has items to credit.
func record_item_damage(amount: float) -> void:
	var item_holder := get_parent() as ItemHolder
	if item_holder:
		item_holder.credit_item_damage(self, amount)

## The holder's Health node, or null when it is missing.
func get_health() -> Health:
	if not holder or not is_instance_valid(holder):
		return null
	return holder.get_node_or_null("Health") as Health


# -------------------
# Scene -> live effect
# -------------------
## The single place an effect scene becomes a live node under a host. Hosts
## (character spawn, item pickup, ...) forward the scene they were handed
## instead of re-implementing instantiate/add_child.
##
## Wiring is left to the caller on purpose: the effect kinds wire differently
## (a BaseModifier through `attachEventManager`, a Buff/poison effect in its own
## `_ready` from its ItemHolder parent), so this helper only creates.
static func instantiate_attached(scene: PackedScene, parent: Node) -> Node:
	if scene == null or parent == null:
		return null
	var instance: Node = scene.instantiate()
	if instance == null:
		return null
	parent.add_child(instance)
	return instance


## The complete contract for a BaseModifier scene: instantiate under `parent`,
## `attachEventManager(em)`, one active stack. This is what a host that declares
## modifier scenes uses (a character listing them in `CharacterData.modifiers`),
## so a declaration that is not a modifier scene fails loudly with a warning
## instead of silently doing nothing.
##
## A modifier without an event manager can never react to anything, so a null
## `em` also warns and returns null rather than handing back a dead node.
static func attach(scene: PackedScene, parent: Node, em: EventManager) -> BaseModifier:
	var path := str(scene.resource_path) if scene != null else "<null>"
	if em == null:
		push_warning("BaseModifier.attach: no EventManager to wire %s to" % [path])
		return null
	var node := instantiate_attached(scene, parent)
	if not (node is BaseModifier):
		push_warning("BaseModifier.attach: %s is not a BaseModifier scene" % [path])
		if is_instance_valid(node):
			node.free()
		return null
	var instance := node as BaseModifier
	instance.attachEventManager(em)
	# The stack is what marks the behavior as live.
	instance.add_stack(true)
	return instance