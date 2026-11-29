# GdUnit tests for weapon built-in modifiers (BaseWeapon.modifiers).
# Covers: scoping (the Death Aura's poison never fires on a fist's hits and vice
# versa), fist knockback, Death Aura poison, pistol built-in pierce, and detach
# cleanup.
class_name WeaponBuiltinModifiersTest
extends GdUnitTestSuite

const FIST := "res://src/Resources/weapons/Fist.tres"
const DEATH_AURA := "res://src/Resources/weapons/DeathAura.tres"
const PISTOL := "res://src/Resources/weapons/Pistol.tres"
const SHOTGUN := "res://src/Resources/weapons/Shotgun.tres"

const KNOCKBACK_SCRIPT := "res://src/Systems/Items/modifiers/knockback_modifier.gd"
const POISON_SCRIPT := "res://src/Systems/Items/modifiers/poison_modifier.gd"
const EXPLOSIVE_SCRIPT := "res://src/Systems/Items/modifiers/projectile_explosion_modifier.gd"


func test_bound_poison_only_fires_on_its_weapon() -> void:
    var runner := scene_runner("res://test/TestScene.tscn")
    var test_scene := runner.scene()
    get_tree().current_scene = test_scene

    var character: Character = test_scene.get_node("Character")
    var enemy: Enemy = test_scene.get_node("Enemy")
    var health_node: Health = enemy.get_node("Health")

    for weapon in character.weapon_holder.weapons.duplicate():
        character.weapon_holder.remove_weapon(weapon)

    var em: EventManager = character.get_node("EventManager")
    var poison: BaseModifier = preload(POISON_SCRIPT).new()
    poison.bound_weapon = load(DEATH_AURA)
    poison.poison_chance = 1.0
    character.add_child(poison)
    poison.attachEventManager(em)

    var other_weapon: BaseWeapon = load(FIST).duplicate(true)

    var ctx := DamageContext.new()
    ctx.source = character
    ctx.target = enemy
    ctx.base_amount = 10.0

    # a hit from another weapon must NOT poison
    ctx.weapon = other_weapon
    em.emit_event("on_hit", {"damage_context": ctx})
    assert_that(health_node.get_node_or_null("PoisonEffect")).is_null()

    # a hit from the bound weapon applies poison
    ctx.weapon = poison.bound_weapon
    em.emit_event("on_hit", {"damage_context": ctx})
    assert_that(health_node.get_node_or_null("PoisonEffect")).is_not_null()

    test_scene.free()


func test_bound_knockback_only_fires_on_its_weapon() -> void:
    var runner := scene_runner("res://test/TestScene.tscn")
    var test_scene := runner.scene()
    get_tree().current_scene = test_scene

    var character: Character = test_scene.get_node("Character")
    var enemy: Enemy = test_scene.get_node("Enemy")

    for weapon in character.weapon_holder.weapons.duplicate():
        character.weapon_holder.remove_weapon(weapon)

    var em: EventManager = character.get_node("EventManager")
    var knockback: BaseModifier = preload(KNOCKBACK_SCRIPT).new()
    knockback.bound_weapon = load(FIST)
    character.add_child(knockback)
    knockback.attachEventManager(em)

    var other_weapon: BaseWeapon = load(DEATH_AURA).duplicate(true)

    var ctx := DamageContext.new()
    ctx.source = character
    ctx.target = enemy
    ctx.base_amount = 10.0

    # a hit from another weapon must NOT knock back
    ctx.weapon = other_weapon
    em.emit_event("on_hit", {"damage_context": ctx})
    assert_that(enemy.get_node_or_null("KnockbackController")).is_null()

    # a hit from the bound weapon knocks back
    ctx.weapon = knockback.bound_weapon
    em.emit_event("on_hit", {"damage_context": ctx})
    assert_that(enemy.get_node_or_null("KnockbackController")).is_not_null()

    test_scene.free()


func test_death_aura_builtin_poison_applied() -> void:
    var runner := scene_runner("res://test/TestScene.tscn")
    var test_scene := runner.scene()
    runner.set_time_factor(5)
    get_tree().current_scene = test_scene

    var enemy: Enemy = test_scene.get_node("Enemy")
    var e_health: Health = enemy.get_node("Health")
    var character: Character = test_scene.get_node("Character")

    for weapon in character.weapon_holder.weapons.duplicate():
        character.weapon_holder.remove_weapon(weapon)

    var aura: BaseWeapon = load(DEATH_AURA).duplicate(true)
    var poison_cfg: Dictionary = (aura.modifiers as Dictionary)["poison"]
    poison_cfg["chance"] = 1.0
    poison_cfg["tick_interval"] = 0.25
    character.weapon_holder.add_weapon(aura)
    # `add_weapon` duplicates what it is given, so `aura` is the template and
    # the live weapon - the one holding the timer and the bound effect nodes -
    # is the holder's last entry.
    var equipped: BaseWeapon = character.weapon_holder.weapons[0]

    # Well inside the aura's radius. `TestScene.tscn` leaves the enemy 200 px
    # from the character, which is almost exactly half of `weapon_range`
    # (1.33 m halved is ~199.5 px), so the sprite orbiting at
    # `weapon_orbit_radius` would carry the measured distance past the edge on
    # part of its orbit and the poison would only land some ticks.
    enemy.global_position = character.global_position + Vector2(80.0, 0.0)

    # plenty of headroom so fast poison ticks cannot kill the enemy mid-test
    e_health.max_health = 200.0
    e_health.current_health = 200.0

    # The window has to clear the aura's *first* tick. Its firing `Timer` counts
    # unscaled time - `set_time_factor` above does not stretch it - so 120 frames
    # is ~2s, which is exactly the aura's `wait_time` at half rate, and closing
    # the window on the boundary means no tick at all and no poison. Derived from
    # the weapon so it cannot drift when the rate changes again.
    @warning_ignore("redundant_await")
    await runner.simulate_frames(int(equipped.timer.wait_time * 60.0 * 3.0))

    # the built-in poison modifier node is bound to the Death Aura
    assert_that(equipped.bound_effect_nodes.size()).is_equal(1)
    # enemy got poisoned (PoisonEffect lives on its Health node)
    assert_that(e_health.get_node_or_null("PoisonEffect")).is_not_null()

    # Poison is damage *over time*, so the mechanic is that damage keeps landing
    # after the applying hit - not that some total is reached. Asserting a total
    # would pin `base_damage` and the poison multiplier into this suite, and both
    # are `.tres` balance data that gets retuned without warning. So: health is
    # down, and it keeps going down, which a hit-only effect cannot do.
    var after_first_window := e_health.current_health
    assert_float(after_first_window).override_failure_message(
        "the aura's hits and poison dealt no damage at all").is_less(e_health.max_health)

    @warning_ignore("redundant_await")
    await runner.simulate_frames(int(equipped.timer.wait_time * 60.0 * 3.0))

    assert_float(e_health.current_health).override_failure_message(
        "the target took no further damage, so the poison is not ticking"
    ).is_less(after_first_window)

    test_scene.free()


func test_fist_builtin_knockback_bound() -> void:
    var runner := scene_runner(WeaponTestSupport.TEST_SCENE)
    var test_scene := runner.scene()
    runner.set_time_factor(5)
    get_tree().current_scene = test_scene

    var enemy: Enemy = test_scene.get_node("Enemy")
    var e_health := WeaponTestSupport.give_enemy_health(enemy)
    var character: Character = test_scene.get_node("Character")

    var fist := WeaponTestSupport.equip_only_weapon(character, FIST)

    @warning_ignore("redundant_await")
    await runner.simulate_frames(WeaponTestSupport.FRAMES)

    # the built-in knockback modifier node is bound to the fist
    assert_that(fist.bound_effect_nodes.size()).is_equal(1)
    # fist damage still worked, and the target is still standing: binding the
    # knockback must not have swallowed the weapon's own hits
    var left := WeaponTestSupport.health_left(e_health)
    assert_float(left).override_failure_message(
        "the enemy died and freed its Health node").is_greater(0.0)
    assert_float(left).override_failure_message(
        "the fist dealt no damage").is_less(WeaponTestSupport.ENEMY_HEALTH)

    test_scene.free()


func test_pistol_builtin_pierce_hits_enemy_behind() -> void:
    var runner := scene_runner(WeaponTestSupport.TEST_SCENE)
    var test_scene := runner.scene()
    runner.set_time_factor(5)
    get_tree().current_scene = test_scene

    var enemy: Enemy = test_scene.get_node("Enemy")
    var character: Character = test_scene.get_node("Character")

    # built-in pierce (spawn-time) + knockback (hit-event), left fully intact
    var pistol := WeaponTestSupport.equip_only_weapon(character, PISTOL)

    # second enemy sits on the projectile path (weapon -> first enemy), beyond
    # any melee/targeting range. The weapon orbits the character, so the path
    # starts at the weapon sprite, not the character's origin.
    var shot_dir := (enemy.global_position - pistol.sprite_node.global_position).normalized()
    var enemy2 := WeaponTestSupport.spawn_enemy_behind(test_scene, enemy, shot_dir * 350.0)
    var e2_health := WeaponTestSupport.give_enemy_health(enemy2)

    @warning_ignore("redundant_await")
    await runner.simulate_frames(WeaponTestSupport.FRAMES)

    # only the bound knockback node exists for the pistol (pierce is spawn-time)
    assert_that(pistol.bound_effect_nodes.size()).is_equal(1)
    # a piercing pistol projectile reached the enemy behind the first one, which
    # starts at full health and so must have dropped below it
    var far_left := WeaponTestSupport.health_left(e2_health)
    assert_float(far_left).override_failure_message(
        "the far enemy died and freed its Health node").is_greater(0.0)
    assert_float(far_left).override_failure_message(
        "no projectile pierced through to the enemy behind").is_less(
            WeaponTestSupport.ENEMY_HEALTH)

    test_scene.free()


func test_bound_explosive_shot_only_fires_on_its_weapon() -> void:
    var runner := scene_runner(WeaponTestSupport.TEST_SCENE)
    var test_scene := runner.scene()
    get_tree().current_scene = test_scene

    var character: Character = test_scene.get_node("Character")
    var enemy: Enemy = test_scene.get_node("Enemy")

    for weapon in character.weapon_holder.weapons.duplicate():
        character.weapon_holder.remove_weapon(weapon)

    var em: EventManager = character.get_node("EventManager")
    var explosive: BaseModifier = preload(EXPLOSIVE_SCRIPT).new()
    explosive.bound_weapon = load(SHOTGUN)
    character.add_child(explosive)
    explosive.attachEventManager(em)

    # A projectile far from every enemy, so the blast spawned at its position
    # lands on nothing. The node only has to exist for `_on_hit` to read its
    # position.
    var projectile: Projectile = load("res://src/Systems/weapon/Projectile.tscn").instantiate()
    projectile.global_position = Vector2(5000.0, 5000.0)
    test_scene.add_child(projectile)

    var other_weapon: BaseWeapon = load(PISTOL).duplicate(true)

    var ctx := DamageContext.new()
    ctx.source = projectile  # the shot that hit; the blast spawns where it is
    ctx.target = enemy
    ctx.base_amount = 10.0
    ctx.final_amount = 10.0

    # a hit from another weapon must NOT explode
    ctx.weapon = other_weapon
    em.emit_event("on_hit", {"damage_context": ctx})
    @warning_ignore("redundant_await")
    await runner.simulate_frames(2)
    assert_that(_first_explosion(test_scene)).is_null()

    # a hit from the bound weapon explodes. `_spawn_explosion` is deferred, so a
    # frame must pass before the node is in the tree.
    ctx.weapon = explosive.bound_weapon
    em.emit_event("on_hit", {"damage_context": ctx})
    @warning_ignore("redundant_await")
    await runner.simulate_frames(2)
    assert_that(_first_explosion(test_scene)).is_not_null()

    test_scene.free()


func test_explosion_never_damages_its_own_holder() -> void:
    var runner := scene_runner(WeaponTestSupport.TEST_SCENE)
    var test_scene := runner.scene()
    get_tree().current_scene = test_scene

    var character: Character = test_scene.get_node("Character")
    var enemy: Enemy = test_scene.get_node("Enemy")
    var player_health: Health = character.get_node("Health")
    var enemy_health: Health = enemy.get_node("Health")
    var player_before := player_health.current_health
    var enemy_before := enemy_health.current_health

    var explosion: Explosion = load("res://src/Scenes/Explosion.tscn").instantiate()
    explosion.attachEventManager(character.get_node("EventManager"))
    explosion.damage = 1.0
    test_scene.add_child(explosion)

    explosion._on_body_entered(character)
    explosion._on_body_entered(enemy)

    assert_float(player_health.current_health).is_equal(player_before)
    assert_float(enemy_health.current_health).is_less(enemy_before)

    test_scene.free()


func _first_explosion(scene: Node) -> Explosion:
    for child in scene.get_children():
        if child is Explosion:
            return child
    return null


func test_shotgun_builtin_explosive_shot_bound() -> void:
    var runner := scene_runner(WeaponTestSupport.TEST_SCENE)
    var test_scene := runner.scene()
    runner.set_time_factor(5)
    get_tree().current_scene = test_scene

    var enemy: Enemy = test_scene.get_node("Enemy")
    var e_health := WeaponTestSupport.give_enemy_health(enemy)
    var character: Character = test_scene.get_node("Character")

    var shotgun := WeaponTestSupport.equip_only_weapon(character, SHOTGUN)

    @warning_ignore("redundant_await")
    await runner.simulate_frames(WeaponTestSupport.FRAMES)

    # the built-in explosive shot modifier node is bound to the shotgun
    assert_that(shotgun.bound_effect_nodes.size()).is_equal(1)
    # the shotgun still deals its own damage, and the target outlives the window
    var left := WeaponTestSupport.health_left(e_health)
    assert_float(left).override_failure_message(
        "the enemy died and freed its Health node").is_greater(0.0)
    assert_float(left).override_failure_message(
        "the shotgun dealt no damage").is_less(WeaponTestSupport.ENEMY_HEALTH)

    test_scene.free()


func test_remove_weapon_detaches_builtins() -> void:
    var runner := scene_runner("res://test/TestScene.tscn")
    var test_scene := runner.scene()
    get_tree().current_scene = test_scene

    var enemy: Enemy = test_scene.get_node("Enemy")
    var character: Character = test_scene.get_node("Character")

    for weapon in character.weapon_holder.weapons.duplicate():
        character.weapon_holder.remove_weapon(weapon)

    character.weapon_holder.add_weapon(load(FIST))
    var fist_inst: BaseWeapon = character.weapon_holder.weapons[0]
    assert_that(fist_inst.bound_effect_nodes.size()).is_equal(1)

    character.weapon_holder.remove_weapon(fist_inst)
    @warning_ignore("redundant_await")
    await runner.simulate_frames(2)

    # after removal, the weapon's hits must no longer trigger anything
    var em: EventManager = character.get_node("EventManager")
    var ctx := DamageContext.new()
    ctx.source = character
    ctx.target = enemy
    ctx.base_amount = 10.0
    ctx.weapon = fist_inst
    em.emit_event("on_hit", {"damage_context": ctx})
    assert_that(enemy.get_node_or_null("KnockbackController")).is_null()

    test_scene.free()
