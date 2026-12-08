# weapon_builtin_effects.gd
## Static helper that binds built-in weapon modifiers to their owning weapon.
##
## Weapons declare built-in effects via `BaseWeapon.modifiers`, a Dictionary keyed
## by effect name. Effects split into two kinds:
## - hit-event effects (e.g. "knockback", "poison", "explosive_shot"): reuse the existing item
##   modifier scripts as nodes bound to the weapon, so they only fire on hits
##   caused by that weapon (never on another weapon's hits).
## - spawn-time effects (e.g. "pierce"): merged into projectile properties when
##   the weapon fires (there is no per-hit event involved).
extends RefCounted
class_name WeaponBuiltinEffects

# key (used in BaseWeapon.modifiers or a weapon-class tier) -> modifier script
const MODIFIER_KEY_TO_SCRIPT := {
	"knockback": preload("res://src/Systems/Items/modifiers/knockback_modifier.gd"),
	"poison": preload("res://src/Systems/Items/modifiers/poison_modifier.gd"),
	"explosive_shot": preload("res://src/Systems/Items/modifiers/projectile_explosion_modifier.gd"),
	"bounce": preload("res://src/Systems/Items/modifiers/projectile_bounce_modifier.gd"),
	"crit_explosion": preload("res://src/Systems/Items/modifiers/crit_explosion_modifier.gd"),
	"armor_shred": preload("res://src/Systems/Items/modifiers/armor_shred_modifier.gd"),
	"stun": preload("res://src/Systems/Items/modifiers/stun_modifier.gd"),
	"poison_spread": preload("res://src/Systems/Items/modifiers/poison_spread_on_death_modifier.gd"),
}

# alias config keys from the .tres dict onto the modifier script's variable names
const CONFIG_ALIASES := {
	"knockback": {
		"strength": "knockback_strength",
		"duration": "knockback_duration",
	},
	"poison": {
		"chance": "poison_chance",
		"duration": "duration",
		"tick_interval": "tick_interval",
		"max_stacks": "max_stacks",
		"damage_multiplier": "damage_multiplier",
	},
	"explosive_shot": {
		"fraction": "damage_fraction_of_hit",
		"radius": "explosion_radius",
		"damage": "explosion_damage",
	},
	"crit_explosion": {
		"fraction": "damage_fraction_of_hit",
		"radius": "explosion_radius",
	},
	"armor_shred": {
		"amount": "shred_amount",
		"duration": "shred_duration",
	},
	"stun": {
		"duration": "stun_duration",
	},
}

# keys not instantiated as modifier nodes; applied at spawn time instead
const SPAWN_TIME_KEYS := ["pierce"]


## Instantiate and bind one modifier node per hit-event effect declared in
## `weapon.modifiers`. Nodes live under the holder's WeaponHolder (or the holder
## itself) and are tracked on the weapon for later detach.
static func attach_for_weapon(weapon: BaseWeapon, holder: Node, em: EventManager) -> void:
	if weapon == null or holder == null or em == null:
		return
	if not is_instance_valid(holder):
		return

	var parent: Node = holder.get_node_or_null("WeaponHolder")
	if parent == null:
		parent = holder

	# The effective set adds every rarity trait the weapon has unlocked, so a
	# combine attaches the new behaviour without the weapon owning any of that
	# bookkeeping itself.
	var effects := weapon.effective_modifiers()
	for key in effects:
		if not MODIFIER_KEY_TO_SCRIPT.has(key):
			continue
		var config: Dictionary = effects[key]
		var node := attach_effect(key, config, parent, em, weapon)
		if node != null and not weapon.bound_effect_nodes.has(node):
			weapon.bound_effect_nodes.append(node)


## Instantiate one effect key under `parent` and wire it to `em`. `bound_weapon`
## scopes it to one equipped weapon; `bound_class` scopes it to every weapon
## carrying a class tag. A weapon-class set bonus passes the class and no weapon.
static func attach_effect(key: String, config: Dictionary, parent: Node, em: EventManager,
		bound_weapon: Object = null, bound_class: String = "") -> BaseModifier:
	if parent == null or em == null or not MODIFIER_KEY_TO_SCRIPT.has(key):
		return null
	var node: BaseModifier = MODIFIER_KEY_TO_SCRIPT[key].new()
	_apply_config(node, CONFIG_ALIASES.get(key, {}), config)
	node.bound_weapon = bound_weapon
	node.bound_class = bound_class
	parent.add_child(node)
	node.attachEventManager(em)
	return node


## Unsubscribe and free every node bound to `weapon`.
static func detach(weapon: BaseWeapon) -> void:
	if weapon == null:
		return
	for node in weapon.bound_effect_nodes:
		if not is_instance_valid(node):
			continue
		# Full detach, not just `_unsubscribe_all`: a built-in may also have
		# published a stat value (bounce), which has to leave the Stats with it.
		if node.has_method("detach"):
			node.detach()
		elif node.has_method("_unsubscribe_all"):
			node._unsubscribe_all()
		node.queue_free()
	weapon.bound_effect_nodes.clear()


## Player-facing tooltip lines for the weapon's built-in effects (e.g.
## "pierce: 1", "knockback: 0.4 m/s", "poison: 50% chance, 3.0s"). Reads the
## effective `.tres` config, traits included, so displayed numbers always match
## the live effect.
static func builtin_tooltip_lines(weapon: BaseWeapon) -> PackedStringArray:
	var lines := PackedStringArray()
	if weapon == null:
		return lines
	var effects := weapon.effective_modifiers()
	for key in effects:
		var config = effects[key]
		if typeof(config) != TYPE_DICTIONARY:
			continue
		var line := _describe_effect(str(key), config, weapon.stats)
		if not line.is_empty():
			lines.append(line)
	return lines


## The trait the next combine unlocks, as a card line ("Legendary: explosive
## shot, 20% of hit damage"), or "" when nothing is left. It reads the same
## tier deltas the rarity panel shows, so both name a tier the same way.
static func next_trait_line(weapon: BaseWeapon) -> String:
	if weapon == null:
		return ""
	var next := weapon.next_trait()
	if next.is_empty():
		return ""
	var rarity_step := int(next["rarity"])
	var text := describe_trait(weapon, rarity_step, next["entry"])
	if text.is_empty():
		return ""
	return "%s: %s" % [rarity_name(rarity_step), text]


## "Common" ... "Legendary", for a trait line's heading.
static func rarity_name(rarity_step: int) -> String:
	var names := BaseWeapon.Rarity.keys()
	if rarity_step < 0 or rarity_step >= names.size():
		return ""
	return str(names[rarity_step]).capitalize()


## Every rarity trait `weapon` declares, as card rows: reached rarities positive,
## locked ones muted. Empty when the weapon has no `rarity_modifiers`, so the
## companion card stays hidden for it.
static func trait_rows(weapon: BaseWeapon) -> Array:
	var rows: Array = []
	if weapon == null:
		return rows
	for step in weapon.rarity_modifiers.size():
		var entry = weapon.rarity_modifiers[step]
		if not entry is Dictionary or entry.is_empty():
			continue
		var row := ItemCardRow.new()
		row.kind = ItemCardRow.Kind.WEAPON
		row.label = rarity_name(step)
		row.value = describe_trait(weapon, step, entry)
		row.tone = ItemCardRow.Tone.POSITIVE if step <= weapon.rarity else ItemCardRow.Tone.MUTED
		rows.append(row)
	return rows


## One rarity entry as a sentence ("+1 pierce", "explosive shot: 20% of hit
## damage"). A key that already exists at the previous rarity is described as a
## delta, so each row reads as what that tier adds rather than as a total that
## would repeat the tier below it.
static func describe_trait(weapon: BaseWeapon, step: int, entry: Dictionary) -> String:
	var before := weapon.effective_modifiers_at(step - 1)
	var parts := PackedStringArray()
	for key in entry:
		var config = entry[key]
		if typeof(config) != TYPE_DICTIONARY:
			continue
		var text := ""
		match str(key):
			"pierce":
				text = "+%d pierce" % int(config.get("amount", 0))
			"pellets":
				var amount := int(config.get("amount", 0))
				text = "+%d pellet%s" % [amount, "" if amount == 1 else "s"]
			"knockback":
				text = "+%s m/s knockback" % ItemTooltip.format_value(config.get("strength", 0.0))
			"poison":
				text = _describe_poison_delta(config) if before.has("poison") \
						else _describe_effect(str(key), config, weapon.stats)
			"explosive_shot":
				text = _describe_explosive_delta(config) if before.has("explosive_shot") \
						else _describe_effect(str(key), config, weapon.stats)
			_:
				text = _describe_effect(str(key), config, weapon.stats)
		if not text.is_empty():
			parts.append(text)
	return ", ".join(parts)


## The fields a poison trait adds to an existing poison effect.
static func _describe_poison_delta(config: Dictionary) -> String:
	var parts := PackedStringArray()
	if config.has("chance"):
		parts.append("+%d%% poison chance" % int(round(float(config["chance"]) * 100.0)))
	if config.has("duration"):
		parts.append("+%ss poison duration" % str(config["duration"]))
	if config.has("max_stacks"):
		parts.append("+%d max poison stacks" % int(config["max_stacks"]))
	if config.has("damage_multiplier"):
		parts.append("+%d%% poison damage" % int(round(float(config["damage_multiplier"]) * 100.0)))
	if config.has("tick_interval"):
		parts.append("+%ss poison tick interval" % str(config["tick_interval"]))
	return ", ".join(parts)


## Explosive shot added to a weapon that already has it.
static func _describe_explosive_delta(config: Dictionary) -> String:
	var fraction := float(config.get("fraction", config.get("damage_fraction_of_hit", 0.0)))
	if fraction > 0.0:
		return "+%d%% explosive shot damage" % int(round(fraction * 100.0))
	return ""


## Re-attaches a weapon's bound effects after its rarity changed, so a trait the
## new rarity unlocked goes live and one it lost is removed.
static func refresh_for_rarity(weapon: BaseWeapon) -> void:
	if weapon == null:
		return
	detach(weapon)
	var holder := weapon.get_holder()
	if holder != null:
		attach_for_weapon(weapon, holder, weapon.event_manager)


## The card line for one effect key and config. Shared by the unlocked list and
## the next-trait preview, so both print a number the same way.
static func _describe_effect(key: String, config: Dictionary, holder_stats: Stats) -> String:
	match key:
		"pierce":
			return "pierce: %d" % int(config.get("amount", 0))
		"knockback":
			return "knockback: %s m/s" % str(config.get("strength", 0.0))
		"poison":
			var parts := PackedStringArray()
			if config.has("chance"):
				parts.append("%d%% chance" % int(round(float(config["chance"]) * 100.0)))
			if config.has("duration"):
				parts.append("%ss" % str(config["duration"]))
			# The cap is a power number on a stacking poison, so the card states it.
			if config.has("max_stacks"):
				parts.append("max %d stacks" % int(config["max_stacks"]))
			return "poison: " + ", ".join(parts)
		"explosive_shot":
			var fraction := float(config.get("fraction", config.get("damage_fraction_of_hit", 0.0)))
			var line := "explosive shot: %s damage" % str(config.get("damage", config.get("explosion_damage", 0.0)))
			if fraction > 0.0:
				line = "explosive shot: %d%% of hit damage" % int(round(fraction * 100.0))
			# Only a declared radius is shown: the default lives on the modifier script.
			var radius = config.get("radius", config.get("explosion_radius"))
			if radius != null:
				line += ", " + ItemTooltip.radius_text(float(radius), holder_stats)
			return line
		"crit_explosion":
			var fraction := float(config.get("fraction", config.get("damage_fraction_of_hit", 0.2)))
			var line := "crits explode for %d%% of the hit" % int(round(fraction * 100.0))
			var radius = config.get("radius", config.get("explosion_radius"))
			if radius != null:
				line += ", " + ItemTooltip.radius_text(float(radius), holder_stats)
			return line
		"bounce":
			var targets := int(config.get("max_bounces", 1))
			return "bounces to %d more target%s" % [targets, "" if targets == 1 else "s"]
		"armor_shred":
			return "hits shred %s armor for %ss" % [
				ItemTooltip.format_value(config.get("amount", config.get("shred_amount", 0.0))),
				ItemTooltip.format_value(config.get("duration", config.get("shred_duration", 0.0)))]
		"stun":
			return "hits stun for %ss" % ItemTooltip.format_value(
				config.get("duration", config.get("stun_duration", 0.0)))
		"poison_spread":
			return "poisoned enemies spread %d%% of their stacks on death (%s m)" % [
				int(round(float(config.get("stack_fraction", 0.5)) * 100.0)),
				ItemTooltip.format_value(config.get("radius", 1.5))]
	return ""


## Spawn-time effects for `weapon`, e.g. `{"pierce": 1}`. Merged into projectile
## properties by ProjectileWeapon before firing.
static func get_spawn_time_modifiers(weapon: BaseWeapon) -> Dictionary:
	var result := {}
	if weapon == null:
		return result
	var effects := weapon.effective_modifiers()
	for key in effects:
		if not SPAWN_TIME_KEYS.has(key):
			continue
		var config: Dictionary = effects[key]
		result[key] = config.get("amount", 0)
	return result


static func _apply_config(node: BaseModifier, aliases: Dictionary, config: Dictionary) -> void:
	for key in config:
		var target: String = aliases.get(key, key)
		if target != "" and node.has_method("set") and node.get(target) != null:
			node.set(target, config[key])