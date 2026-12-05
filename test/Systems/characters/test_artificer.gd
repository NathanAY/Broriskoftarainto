# The Artificer and his ArtificerModifier: his weapons deal no damage of their own,
# so item effects are the only damage he does. Weapons still fire and still land,
# so on_hit listeners (shurikens, life leech) keep working. Every expectation is derived
# from the weapon, the character resource or the config, never from a literal.
class_name ArtificerTest
extends GdUnitTestSuite

const ARTIFICER := "res://src/Assets/character/artificer/Artificer.tres"
const ARTIFICER_MODIFIER := "res://src/Assets/character/artificer/ArtificerModifier.tscn"
const ARTIFICER_MODIFIER_SCRIPT := "res://src/Systems/Items/modifiers/artificer_modifier.gd"
const SMG := "res://src/Resources/weapons/Smg.tres"
const SHURIKEN_SCRIPT := "res://src/Systems/Items/modifiers/spinning_shurikens_modifier.gd"
const SHURIKENS := "res://src/Resources/items/SpinningShuriken.tres"
const REGEN := "res://src/Resources/items/RegenPassive.tres"
const NEEDLES := "res://src/Resources/items/NeedleExplosion.tres"


func _scene() -> Node:
	var runner := scene_runner(WeaponTestSupport.TEST_SCENE)
	var test_scene := runner.scene()
	get_tree().current_scene = test_scene
	return test_scene


func _make_artificer(test_scene: Node) -> Character:
	var character: Character = test_scene.get_node("Character")
	for weapon in character.weapon_holder.weapons.duplicate():
		character.weapon_holder.remove_weapon(weapon)
	BaseModifier.attach(load(ARTIFICER_MODIFIER), character.item_holder, character.event_manager)
	return character


## The shuriken effect, found by its script: the Needle Explosion modifier has an ignore_groups too.
func _shuriken_effect(character: Character) -> Node:
	for child in character.item_holder.get_children():
		if child.get_script() != null and child.get_script().resource_path == SHURIKEN_SCRIPT:
			return child
	return null


func _modifier(character: Character) -> Node:
	return character.item_holder.get_node("ArtificerModifier")


# --- The kit -------------------------------------------------------------------


func test_artificer_kit_is_a_smg_with_shurikens_and_the_disarm_modifier() -> void:
	var data: CharacterData = load(ARTIFICER)
	assert_str(data.starting_weapons[0].resource_path).is_equal(SMG)
	var item_paths := data.starting_items.map(func(item): return item.resource_path)
	assert_array(item_paths).is_equal([SHURIKENS, SHURIKENS, REGEN, NEEDLES])
	assert_bool(data.modifiers.has(load(ARTIFICER_MODIFIER))).is_true()


## Two copies of Spinning Shurikens are two stacks of one effect, not two effect nodes.
func test_two_starting_shuriken_copies_stack_on_one_shuriken_effect() -> void:
	var prev_character: Variant = GlobalGameState.starting_character
	GlobalGameState.starting_character = ARTIFICER

	var character = load("res://src/Systems/Character.tscn").instantiate()
	add_child(character)
	await get_tree().process_frame

	var shurikens := _shuriken_effect(character)
	assert_object(shurikens).is_not_null()
	assert_int(shurikens.stacks.size()).is_equal(2)

	character.free()
	GlobalGameState.starting_character = prev_character


# --- Weapons deal nothing --------------------------------------------------------


func test_artificer_weapons_deal_no_damage() -> void:
	var test_scene := _scene()
	var character := _make_artificer(test_scene)
	var weapon := WeaponTestSupport.equip_only_weapon(character, SMG)
	# A flat damage-type bonus must not sneak damage back in through scaling.
	for stat_name in weapon.scaling:
		(character.get_node("Stats") as Stats).set_base_stat(stat_name, 5.0)
	assert_float(weapon.current_damage).is_equal(0.0)
	test_scene.free()


func test_the_same_weapon_deals_damage_without_the_modifier() -> void:
	# Control: the zero above must come from the modifier, not from the weapon.
	var test_scene := _scene()
	var character: Character = test_scene.get_node("Character")
	var weapon := WeaponTestSupport.equip_only_weapon(character, SMG)
	assert_float(weapon.current_damage).is_greater(0.0)
	test_scene.free()


func test_detaching_the_modifier_gives_the_weapon_its_damage_back() -> void:
	var test_scene := _scene()
	var character := _make_artificer(test_scene)
	var weapon := WeaponTestSupport.equip_only_weapon(character, SMG)
	_modifier(character).detach()
	assert_float(weapon.current_damage).is_greater(0.0)
	test_scene.free()


## A zero-damage hit still lands: on_hit must fire so shurikens spawn and leech procs.
func test_a_disarmed_weapon_hit_still_lands_and_fires_on_hit() -> void:
	var test_scene := _scene()
	var character := _make_artificer(test_scene)
	var weapon := WeaponTestSupport.equip_only_weapon(character, SMG)
	var enemy: Enemy = load(WeaponTestSupport.ENEMY_SCENE).instantiate()
	test_scene.add_child(enemy)
	var health := WeaponTestSupport.give_enemy_health(enemy)
	var hits := []
	character.event_manager.subscribe("on_hit", func(_data): hits.append(1))

	var ctx := DamageContext.new()
	ctx.target = enemy
	ctx.attacker = character
	ctx.weapon = weapon
	ctx.base_amount = weapon.current_damage
	ctx.final_amount = weapon.current_damage
	ctx.can_crit = false

	assert_bool(Damage.deal(ctx, character.event_manager)).is_true()
	assert_int(hits.size()).is_equal(1)
	assert_float(WeaponTestSupport.health_left(health)).is_equal(WeaponTestSupport.ENEMY_HEALTH)
	test_scene.free()


# --- Item damage is his stat ------------------------------------------------------


func test_artificer_spawns_with_its_item_damage_base() -> void:
	var prev_character: Variant = GlobalGameState.starting_character
	GlobalGameState.starting_character = ARTIFICER

	var character = load("res://src/Systems/Character.tscn").instantiate()
	add_child(character)
	await get_tree().process_frame

	var data: CharacterData = load(ARTIFICER)
	assert_float(character.stats.get_stat("item_damage")).is_equal(float(data.base_stats["item_damage"]))
	assert_float(character.stats.get_stat("item_damage")).is_greater(Stats.default_stat("item_damage"))

	character.free()
	GlobalGameState.starting_character = prev_character


## The shurikens are a starting item, attached while the character's own _ready is still
## pending. Groups are added in that _ready, so a shuriken that reads its holder's groups at
## attach time would miss them and hit the Artificer it orbits.
func test_starting_shurikens_ignore_their_own_character() -> void:
	var prev_character: Variant = GlobalGameState.starting_character
	GlobalGameState.starting_character = ARTIFICER

	var character = load("res://src/Systems/Character.tscn").instantiate()
	add_child(character)
	await get_tree().process_frame

	var shurikens := _shuriken_effect(character)
	assert_object(shurikens).is_not_null()
	for group in character.get_groups():
		if group == "damageable":
			continue
		assert_bool(shurikens.ignore_groups.has(group)).override_failure_message(
			"shurikens would hit their own character: group '%s' is not ignored" % group).is_true()

	character.free()
	GlobalGameState.starting_character = prev_character


## The ArtificerModifier is the Artificer's own behaviour, not a shop item. ItemFactory
## builds its effect pool by scanning the modifiers folder, so the scene must not sit there
## or item generation rolls it onto ordinary items (a card that deals no damage to its wielder's
## weapons, with a stat penalty and nothing to offset it). Checked by script, not by path, so
## moving the scene cannot make this pass for the wrong reason.
func test_item_generation_never_offers_the_artificer_modifier() -> void:
	var factory: ItemFactory = auto_free(load("res://src/Systems/Items/ItemFactory.tscn").instantiate())
	add_child(factory)

	var offered_scripts: Array[String] = []
	for scene in factory.effect_scenes:
		var instance: Node = scene.instantiate()
		var script: Script = instance.get_script()
		if script != null:
			offered_scripts.append(script.resource_path)
		instance.free()
	assert_bool(offered_scripts.has(ARTIFICER_MODIFIER_SCRIPT)).override_failure_message(
		"ArtificerModifier is in ItemFactory's effect pool, so item generation can roll it"
	).is_false()
