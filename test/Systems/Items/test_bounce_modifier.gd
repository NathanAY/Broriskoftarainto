class_name BounceModifierTest
extends GdUnitTestSuite

const BOUNCE_SCENE := "res://src/Systems/Items/modifiers/ProjectileBounceModifier.tscn"

func test_bouncing_modifier() -> void:
    var runner := scene_runner("res://test/TestScene.tscn")
    var test_scene := runner.scene()
    runner.set_time_factor(5)
    get_tree().current_scene = test_scene

    var enemy: Enemy = test_scene.get_node("Enemy")
    var enemy2 = preload("res://src/Systems/enemies/Enemy.tscn").instantiate()
    # Off the +X firing line (Character at 100,100 shoots east toward Enemy at
    # 300,100): a straight projectile can never reach enemy2, only a bounced one.
    enemy2.global_position = enemy.global_position + Vector2(100, 300)
    test_scene.add_child(enemy2)
    
    var e1_health: Health = enemy.get_node("Health")
    var e2_health: Health = enemy2.get_node("Health")

    var character: Character = test_scene.get_node("Character")
    
    var item: Item = _create_item("ProjectileBounceModifier.tscn", 1)
    for weapon in character.weapon_holder.weapons.duplicate():
        character.weapon_holder.remove_weapon(weapon)
    character.item_holder.add_item(item)
    # Stock Pistol.tres ships a built-in pierce; a piercing projectile passes
    # through the first enemy and never triggers its bounce behavior (projectile.gd
    # only runs behaviors once pierce is exhausted), so use a plain pierce-free
    # copy for a pure bounce test.
    character.weapon_holder.add_weapon(_plain_pistol())
	
    @warning_ignore("redundant_await")
    await runner.simulate_frames(150)  # 2.5s at 60fps

    # enemy1 must be hit by the single pistol projectile (Fist was removed, so the
    # exact HP is one 35 damage hit; assert the hit landed at all instead of the
    # timing-fragile exact value).
    # Both enemies run on the default 10 health, so a hit can kill one and its
    # death animation then frees the node. health_left() reads a freed target as
    # -1, which still passes: it only died because it was hit.
    assert_float(WeaponTestSupport.health_left(e1_health)).is_less(40.0)
    # enemy2 is off the straight firing line, so damage there can only come from
    # the bounced projectile. Any amount below 40 proves the bounce reached it.
    assert_float(WeaponTestSupport.health_left(e2_health)).is_less(40.0)
    test_scene.free()


## The card states the bounce count the way the stat panels state a rate: a STAT
## row with the bounce icon and the count, not the effect prose that would repeat
## the same number.
func test_card_shows_bounce_as_a_stat_row() -> void:
    var scene: PackedScene = load(BOUNCE_SCENE)
    var modifier: Node = scene.instantiate()
    var item := ItemBuilder.make_effect_item("Projectile Bounce", "flavor", scene)

    for row in ItemTooltip.card_rows(item):
        var typed: ItemCardRow = row
        assert_int(typed.kind).override_failure_message(
            "a bounce card still carries an effect prose row: %s" % typed.to_display()).is_not_equal(ItemCardRow.Kind.EFFECT)

    var stat_row := _bounce_stat_row(item)
    assert_that(stat_row).override_failure_message("a bounce card has no stat row").is_not_null()
    if stat_row != null:
        assert_str(stat_row.label).is_equal("Projectile Bounce")
        assert_str(stat_row.value).is_equal("+%d" % modifier.max_bounces)
        assert_that(stat_row.icon).override_failure_message("the bounce stat has no icon").is_not_null()
    modifier.free()


## Generated items read their display from the build-time cache, not the scene,
## so the stat row has to survive that path too.
func test_generated_bounce_item_keeps_the_stat_row() -> void:
    var scene: PackedScene = load(BOUNCE_SCENE)
    var item := Item.new()
    item.name = "Generated Bounce"
    item.effect_scene = [scene]
    var factory := ItemFactory.new()
    factory._store_effect_display(item, [scene])
    factory.free()

    assert_that(_bounce_stat_row(item)).override_failure_message(
        "a generated bounce card has no stat row").is_not_null()


## Holding a bounce item has to list the bounce count in the stat panel, the same
## way the regen modifiers publish their rate. Each copy adds `max_bounces` to the
## same number, so the panel reads the total the behaviors actually attach.
func test_bounce_count_is_published_in_the_stat_panel() -> void:
    var character := _build_character()
    var stats: Stats = character.get_node("Stats")
    var holder: ItemHolder = character.get_node("ItemHolder")
    var scene: PackedScene = load(BOUNCE_SCENE)
    var live: Node = scene.instantiate()

    var first := ItemBuilder.make_effect_item("Projectile Bounce", "flavor", scene)
    holder.add_item(first)
    assert_that(stats.display_stat_names()).contains("projectile_bounce")
    assert_float(stats.get_stat("projectile_bounce")).is_equal(float(live.max_bounces))

    # The card states the same number the panel now shows for that one copy.
    var card_row := _bounce_stat_row(first)
    assert_that(card_row).is_not_null()
    if card_row != null:
        assert_float(card_row.value.to_float()).is_equal(stats.get_stat("projectile_bounce"))

    var second := ItemBuilder.make_effect_item("Projectile Bounce", "flavor", scene)
    holder.add_item(second)
    assert_float(stats.get_stat("projectile_bounce")).is_equal(float(live.max_bounces * 2))

    holder.remove_item(first)
    assert_float(stats.get_stat("projectile_bounce")).is_equal(float(live.max_bounces))
    holder.remove_item(second)
    assert_float(stats.get_stat("projectile_bounce")).is_zero()
    assert_that(stats.display_stat_names()).not_contains("projectile_bounce")

    live.free()
    character.free()


## Bounce is also a weapon built-in (a `.tres` effect or a class set bonus). Its
## detach path has to take the published stat back off, or selling or re-rolling
## the weapon leaves the row behind.
func test_weapon_builtin_detach_removes_the_published_stat() -> void:
    var character := _build_character()
    var stats: Stats = character.get_node("Stats")
    var em: EventManager = character.get_node("EventManager")
    var weapon := BaseWeapon.new()
    var node := WeaponBuiltinEffects.attach_effect("bounce", {}, character, em, weapon)
    assert_that(node).is_not_null()
    if node != null:
        weapon.bound_effect_nodes.append(node)
        assert_float(stats.get_stat("projectile_bounce")).is_greater(0.0)

    WeaponBuiltinEffects.detach(weapon)
    assert_float(stats.get_stat("projectile_bounce")).is_zero()
    assert_that(stats.display_stat_names()).not_contains("projectile_bounce")

    character.free()


## The bounce count is a tuned number in game_config.json, so a balance pass edits
## the file instead of the script. A weapon `.tres` or a class tier can still
## override it per instance (Smg.tres sets 1).
func test_bounce_count_comes_from_game_config() -> void:
    var section := GameConfig.section("modifiers.projectile_bounce")
    var original = section.get("max_bounces")
    section["max_bounces"] = 7
    var modifier: Node = load(BOUNCE_SCENE).instantiate()

    # A weapon's own `bounce` config still wins over the global default.
    var character := _build_character()
    var em: EventManager = character.get_node("EventManager")
    var bound := WeaponBuiltinEffects.attach_effect(
            "bounce", {"max_bounces": 1}, character, em, BaseWeapon.new())

    if original == null:
        section.erase("max_bounces")
    else:
        section["max_bounces"] = original

    assert_int(modifier.max_bounces).is_equal(7)
    assert_that(bound).is_not_null()
    if bound != null:
        assert_int(int(bound.get("max_bounces"))).is_equal(1)

    modifier.free()
    character.free()


func _build_character() -> Character:
    var character := Character.new()
    character.name = "Character"
    var event_manager := EventManager.new()
    event_manager.name = "EventManager"
    character.add_child(event_manager)
    var stats := Stats.new()
    stats.name = "Stats"
    stats.event_manager = event_manager
    character.add_child(stats)
    var item_holder := ItemHolder.new()
    item_holder.name = "ItemHolder"
    character.add_child(item_holder)
    return character


func _bounce_stat_row(item: Item) -> ItemCardRow:
    for row in ItemTooltip.card_rows(item):
        var typed: ItemCardRow = row
        if typed.kind == ItemCardRow.Kind.STAT and typed.stat_name == "projectile_bounce":
            return typed
    return null


func _create_item(modifier_name: String, amount: float) -> Item:
    var modifier_scene: PackedScene = load("res://src/Systems/Items/modifiers/" + modifier_name)
    return ItemBuilder.make_effect_item(
        "Buff_%s_%s" % [modifier_name, str(amount)],
        "Buff: +%s %s" % [amount, modifier_name],
        modifier_scene
    )


# A copy of the Pistol without its built-in pierce/knockback, so the test focuses
# on the bounce item only (see test_pierce_stat.gd for the same strip pattern).
func _plain_pistol() -> BaseWeapon:
    var pistol: BaseWeapon = load("res://src/Resources/weapons/Pistol.tres").duplicate(true)
    (pistol.modifiers as Dictionary).erase("pierce")
    (pistol.modifiers as Dictionary).erase("knockback")
    return pistol
