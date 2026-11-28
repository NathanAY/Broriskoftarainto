## What killed the player: who, with what, for how much. Built from the killing
## blow's `DamageContext` at the moment of death, while the attacker still
## exists - a projectile or a corpse is freed long before the run-end screen is
## read. Shown by `RunEndScreen.show_death_report()`.
class_name DeathReport
extends RefCounted

var enemy_texture: Texture2D = null
var enemy_name: String = ""
var weapon_name: String = ""
var damage: float = 0.0


static func from_context(ctx: DamageContext) -> DeathReport:
	var report := DeathReport.new()
	if ctx == null:
		return report
	report.damage = ctx.final_amount
	if ctx.weapon != null:
		report.weapon_name = ctx.weapon.name
	elif not ctx.tags.is_empty():
		# Explosions, boss bullets and the like carry no weapon; their tag
		# ("projectile", "explosion") is the best name there is.
		report.weapon_name = ctx.tags[0].capitalize()
	else:
		report.weapon_name = ctx.damage_type.capitalize()
	# `attacker` is the bus owner; a death burst or boss bullet may only have a source.
	var killer: Node = ctx.attacker if is_instance_valid(ctx.attacker) else ctx.source
	if is_instance_valid(killer):
		var sprite := killer.get("sprite") as Sprite2D
		if sprite != null:
			report.enemy_texture = sprite.texture
		# Same naming the Gamepedia uses; a node's own `name` is an engine-generated
		# "@CharacterBody2D@4710" for anything added from code.
		if killer.scene_file_path.is_empty():
			report.enemy_name = killer.name
		else:
			report.enemy_name = GamepediaData.enemy_name(killer.scene_file_path)
	return report
