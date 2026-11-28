class_name DeathReportTest
extends GdUnitTestSuite

## The death report names the enemy, its weapon and the killing damage, and the
## run-end screen shows it. Expectations are derived from the hit under test.

const ENEMY_SCENE := "res://src/Systems/enemies/Enemy.tscn"
const CHARACTER_SCENE := "res://src/Systems/Character.tscn"
const RUN_END_SCREEN := "res://src/Scenes/menu/RunEndScreen.tscn"
const THORNS := "res://src/Resources/weapons/Thorns.tres"


func _hit(attacker: Node, weapon: BaseWeapon, amount: float) -> DamageContext:
    var ctx := DamageContext.new()
    ctx.attacker = attacker
    ctx.weapon = weapon
    ctx.final_amount = amount
    return ctx


func test_report_names_enemy_weapon_and_damage() -> void:
    var enemy: Enemy = auto_free(load(ENEMY_SCENE).instantiate())
    add_child(enemy)
    var weapon: BaseWeapon = load(THORNS)
    var report := DeathReport.from_context(_hit(enemy, weapon, 12.0))
    assert_object(report.enemy_texture).is_same(enemy.sprite.texture)
    assert_str(report.enemy_name).is_equal(GamepediaData.enemy_name(ENEMY_SCENE))
    assert_bool(report.enemy_name.contains("@")).is_false()
    assert_str(report.weapon_name).is_equal(weapon.name)
    assert_float(report.damage).is_equal(12.0)


func test_weaponless_hit_falls_back_to_its_tag() -> void:
    var ctx := _hit(null, null, 3.0)
    ctx.tags.append("explosion")
    var report := DeathReport.from_context(ctx)
    assert_str(report.weapon_name).is_equal("Explosion")
    assert_object(report.enemy_texture).is_null()


func test_a_freed_attacker_does_not_crash() -> void:
    var enemy := Node2D.new()
    var ctx := _hit(enemy, null, 1.0)
    enemy.free()
    var report := DeathReport.from_context(ctx)
    assert_object(report.enemy_texture).is_null()


func test_character_death_emits_the_killing_blow() -> void:
    var enemy: Enemy = auto_free(load(ENEMY_SCENE).instantiate())
    add_child(enemy)
    var character: Character = auto_free(load(CHARACTER_SCENE).instantiate())
    add_child(character)
    var received: Array = []
    character.character_died.connect(func(report): received.append(report))
    var health := character.get_node("Health") as Health
    var ctx := _hit(enemy, load(THORNS), health.max_health * 2.0)
    ctx.target = character
    Damage.deal(ctx, enemy.get_node("EventManager"))
    assert_int(received.size()).is_equal(1)
    assert_object(received[0].enemy_texture).is_same(enemy.sprite.texture)
    assert_float(received[0].damage).is_greater(0.0)


func test_run_end_screen_shows_the_report_only_when_given_one() -> void:
    var screen: RunEndScreen = auto_free(load(RUN_END_SCREEN).instantiate())
    add_child(screen)
    screen.show_death_report(null)
    assert_bool(screen.report_row.visible).is_false()
    var report := DeathReport.new()
    report.weapon_name = "Thorns"
    report.damage = 7.0
    screen.show_death_report(report)
    assert_bool(screen.report_row.visible).is_true()
    assert_str(screen.report_label.text).contains("Thorns")
    assert_str(screen.report_label.text).contains("7")
    get_tree().paused = false
