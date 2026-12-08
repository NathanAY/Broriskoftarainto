## Enemy-fired shots must read as hostile: the shared `Projectile.tscn` gets the
## red-rim shader when the shooter is an enemy, while the player's own shots keep
## the plain sprite. The final boss's coins are built in `BossBullets.fire`
## instead of the weapon spawn path, so they are pinned separately in
## `test/Systems/boss/test_final_boss.gd`.
class_name EnemyProjectileOutlineTest
extends GdUnitTestSuite

const PISTOL := "res://src/Resources/weapons/Pistol.tres"
const GUNNER_PISTOL := "res://src/Resources/weapons/boss/GunnerPistol.tres"


func test_only_enemy_projectiles_carry_the_red_outline() -> void:
	var runner := scene_runner("res://test/TestScene.tscn")
	var test_scene := runner.scene()
	get_tree().current_scene = test_scene
	var character: Character = test_scene.get_node("Character")
	var enemy: Enemy = test_scene.get_node("Enemy")

	var player_weapon := WeaponTestSupport.equip_only_weapon(character, PISTOL) as ProjectileWeapon
	enemy.weapon_holder.add_weapon(load(GUNNER_PISTOL).duplicate(true))
	var enemy_weapon := _projectile_weapon(enemy)
	assert_object(player_weapon).is_not_null()
	assert_object(enemy_weapon).is_not_null()

	var player_shot := player_weapon.spawn_projectile(character.global_position, Vector2.RIGHT)
	var enemy_shot := enemy_weapon.spawn_projectile(enemy.global_position, Vector2.RIGHT)

	assert_object(_sprite_material(player_shot)).override_failure_message(
		"the player's own shot must keep the plain sprite").is_null()
	assert_bool(_sprite_material(enemy_shot) is ShaderMaterial).override_failure_message(
		"an enemy shot must carry the red outline shader").is_true()
	test_scene.free()


## The first `ProjectileWeapon` the enemy holds; its default contact weapon is melee.
func _projectile_weapon(enemy: Enemy) -> ProjectileWeapon:
	for weapon in enemy.weapon_holder.weapons:
		if weapon is ProjectileWeapon:
			return weapon
	return null


func _sprite_material(projectile: Projectile) -> Material:
	return (projectile.get_node("Sprite2D") as Sprite2D).material
