# A weapon re-picks its target when it fires, so an enemy that arrives closer
# after the weapon last aimed is the one it shoots.
class_name WeaponRetargetsAtFireTest
extends GdUnitTestSuite

const PISTOL := "res://src/Resources/weapons/Pistol.tres"
const SHOTGUN := "res://src/Resources/weapons/Shotgun.tres"


func _arena_character() -> Dictionary:
	var runner := scene_runner("res://test/TestScene.tscn")
	var test_scene := runner.scene()
	get_tree().current_scene = test_scene
	# the fixture carries an enemy; remove it so only the enemies below are in range
	var enemy := test_scene.get_node("Enemy")
	test_scene.remove_child(enemy)
	enemy.free()
	var character: Character = test_scene.get_node("Character")
	for weapon in character.weapon_holder.weapons.duplicate():
		character.weapon_holder.remove_weapon(weapon)
	character.weapon_holder.add_weapon(load(PISTOL))
	return {"test_scene": test_scene, "character": character}


func _enemy_at(test_scene: Node, at: Vector2) -> Node2D:
	var body := CharacterBody2D.new()
	body.add_to_group("damageable")
	test_scene.add_child(body)
	body.global_position = at
	return body


func _projectiles(test_scene: Node) -> Array:
	return test_scene.get_children().filter(func(c): return c is Projectile)


## Gives an enemy a Health node holding `hp`, the one field the health selectors read.
func _with_health(body: Node2D, hp: float) -> void:
	var stub := GDScript.new()
	stub.source_code = "extends Node\nvar current_health := 5.0\n"
	stub.reload()
	var health := Node.new()
	health.name = "Health"
	health.set_script(stub)
	health.current_health = hp
	body.add_child(health)


## The shotgun shoots the enemy nearest its position, even when a farther one has
## more health (the highest-health selector would pick the farther one).
func test_shotgun_shoots_the_closest_enemy_not_the_healthiest() -> void:
	var ctx := _arena_character()
	var test_scene: Node = ctx["test_scene"]
	var character: Character = ctx["character"]
	for weapon in character.weapon_holder.weapons.duplicate():
		character.weapon_holder.remove_weapon(weapon)
	character.weapon_holder.add_weapon(load(SHOTGUN))
	var weapon: BaseWeapon = character.weapon_holder.weapons[0]
	var origin := weapon.sprite_node.global_position
	var range_px := weapon.get_range_px()

	var near := _enemy_at(test_scene, origin + Vector2.RIGHT * range_px * 0.2)
	_with_health(near, 1.0)
	var far := _enemy_at(test_scene, origin + Vector2.LEFT * range_px * 0.8)
	_with_health(far, 100.0)
	weapon.aim()
	weapon._on_timeout()

	var shots := _projectiles(test_scene)
	assert_array(shots).is_not_empty()
	assert_object((shots[0] as Projectile).target).is_same(near)

	test_scene.free()


func test_shot_goes_to_the_enemy_closest_when_it_fires() -> void:
	var ctx := _arena_character()
	var test_scene: Node = ctx["test_scene"]
	var weapon: BaseWeapon = (ctx["character"] as Character).weapon_holder.weapons[0]
	var origin := weapon.sprite_node.global_position
	var range_px := weapon.get_range_px()

	_enemy_at(test_scene, origin + Vector2.RIGHT * range_px * 0.8)
	weapon.aim()  # the weapon points at the only enemy in range

	# A closer enemy arrives after the aim and before the shot.
	var near := _enemy_at(test_scene, origin + Vector2.LEFT * range_px * 0.2)
	weapon._on_timeout()

	var shots := _projectiles(test_scene)
	assert_array(shots).has_size(1)
	assert_object((shots[0] as Projectile).target).is_same(near)

	test_scene.free()
