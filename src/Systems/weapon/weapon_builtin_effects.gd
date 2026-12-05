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

	for key in weapon.modifiers:
		if not MODIFIER_KEY_TO_SCRIPT.has(key):
			continue
		var config: Dictionary = weapon.modifiers[key]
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
		if node.has_method("_unsubscribe_all"):
			node._unsubscribe_all()
		node.queue_free()
	weapon.bound_effect_nodes.clear()


## Player-facing tooltip lines for the weapon's built-in effects (e.g.
## "pierce: 1", "knockback: 0.4 m/s", "poison: 50% chance, 3.0s"). Reads the
## declared `.tres` config so displayed numbers always match the live effect.
static func builtin_tooltip_lines(weapon: BaseWeapon) -> PackedStringArray:
	var lines := PackedStringArray()
	if weapon == null:
		return lines
	for key in weapon.modifiers:
		var config: Dictionary = weapon.modifiers[key]
		if typeof(config) != TYPE_DICTIONARY:
			continue
		match key:
			"pierce":
				lines.append("pierce: %d" % int(config.get("amount", 0)))
			"knockback":
				lines.append("knockback: %s m/s" % str(config.get("strength", 0.0)))
			"poison":
				var parts := PackedStringArray()
				if config.has("chance"):
					parts.append("%d%% chance" % int(round(float(config["chance"]) * 100.0)))
				if config.has("duration"):
					parts.append("%ss" % str(config["duration"]))
				lines.append("poison: " + ", ".join(parts))
			"explosive_shot":
				var fraction := float(config.get("fraction", config.get("damage_fraction_of_hit", 0.0)))
				var line := "explosive shot: %s damage" % str(config.get("damage", config.get("explosion_damage", 0.0)))
				if fraction > 0.0:
					line = "explosive shot: %d%% of hit damage" % int(round(fraction * 100.0))
				# Only a declared radius is shown: the default lives on the modifier script.
				var radius = config.get("radius", config.get("explosion_radius"))
				if radius != null:
					line += ", " + ItemTooltip.radius_text(float(radius), weapon.stats)
				lines.append(line)
	return lines


## Spawn-time effects for `weapon`, e.g. `{"pierce": 1}`. Merged into projectile
## properties by ProjectileWeapon before firing.
static func get_spawn_time_modifiers(weapon: BaseWeapon) -> Dictionary:
	var result := {}
	if weapon == null:
		return result
	for key in weapon.modifiers:
		if not SPAWN_TIME_KEYS.has(key):
			continue
		var config: Dictionary = weapon.modifiers[key]
		result[key] = config.get("amount", 0)
	return result


static func _apply_config(node: BaseModifier, aliases: Dictionary, config: Dictionary) -> void:
	for key in config:
		var target: String = aliases.get(key, key)
		if target != "" and node.has_method("set") and node.get(target) != null:
			node.set(target, config[key])