## Rarity traits: a weapon's `rarity_modifiers` entries unlock as it climbs,
## merge on top of the base effects and the traits below, and are attached to /
## detached from that weapon as its rarity changes.
class_name WeaponRarityTraitsTest
extends GdUnitTestSuite

const PISTOL := "res://src/Resources/weapons/Pistol.tres"
const FIST := "res://src/Resources/weapons/Fist.tres"
const SHOTGUN := "res://src/Resources/weapons/Shotgun.tres"
const SHOP_SCENE := "res://src/Scenes/menu/ShopMenu.tscn"
const POISON_SPREAD := "res://src/Systems/Items/modifiers/poison_spread_on_death_modifier.gd"


func _build_character(max_weapons: int) -> Character:
    var character: Character = auto_free(Character.new())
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
    var weapon_holder := WeaponHolder.new()
    weapon_holder.name = "WeaponHolder"
    weapon_holder.max_weapons = max_weapons
    character.add_child(weapon_holder)
    return character


## A Pistol carrying only the traits this test authors, so no balance number from
## the shipped `.tres` decides what the assertions expect.
func _weapon_with_traits(traits: Array) -> BaseWeapon:
    var weapon: BaseWeapon = load(PISTOL).duplicate(true)
    weapon.modifiers = {}
    weapon.rarity_modifiers.assign(traits)
    return weapon


func _poison_trait() -> Dictionary:
    return {"poison": {
        "chance": 1.0,
        "duration": 3.0,
        "tick_interval": 1.0,
        "max_stacks": 1,
        "damage_multiplier": 0.1,
    }}


func test_traits_add_to_the_base_and_to_every_tier_below_the_rarity() -> void:
    var weapon := _weapon_with_traits([
        {}, {}, {"pierce": {"amount": 1}}, {"knockback": {"strength": 0.6}}, {},
    ])
    weapon.modifiers = {
        "pierce": {"amount": 2},
        "knockback": {"strength": 0.4, "duration": 0.2},
    }

    weapon.rarity = BaseWeapon.Rarity.COMMON
    var common := weapon.effective_modifiers()
    assert_int(int(common["pierce"]["amount"])).is_equal(2)
    assert_float(float(common["knockback"]["strength"])).is_equal_approx(0.4, 0.0001)

    weapon.rarity = BaseWeapon.Rarity.RARE
    var rare := weapon.effective_modifiers()
    assert_int(int(rare["pierce"]["amount"])).is_equal(3)
    assert_float(float(rare["knockback"]["strength"])).is_equal_approx(0.4, 0.0001)

    weapon.rarity = BaseWeapon.Rarity.EPIC
    var epic := weapon.effective_modifiers()
    # The epic trait keeps the rare one and adds to the base field by field.
    assert_int(int(epic["pierce"]["amount"])).is_equal(3)
    assert_float(float(epic["knockback"]["strength"])).is_equal_approx(1.0, 0.0001)
    assert_float(float(epic["knockback"]["duration"])).is_equal_approx(0.2, 0.0001)


func test_the_next_trait_skips_rarities_with_nothing_to_unlock() -> void:
    var weapon := _weapon_with_traits([{}, {}, {"pierce": {"amount": 1}}, {}, {}])
    weapon.modifiers = {"pierce": {"amount": 2}}
    weapon.rarity = BaseWeapon.Rarity.COMMON

    var next := weapon.next_trait()
    assert_int(int(next.get("rarity", -1))).is_equal(BaseWeapon.Rarity.RARE)

    # The preview reads like the rarity panel: what the tier adds, not a total.
    var line := WeaponBuiltinEffects.next_trait_line(weapon)
    assert_str(line).starts_with("Rare:")
    assert_str(line).contains("+1 pierce")


func test_a_spawn_time_trait_reaches_the_projectile_properties() -> void:
    var weapon := _weapon_with_traits([{}, {}, {"pierce": {"amount": 1}}, {}, {}])
    weapon.modifiers = {"pierce": {"amount": 2}}
    weapon.rarity = BaseWeapon.Rarity.RARE

    var spawn := WeaponBuiltinEffects.get_spawn_time_modifiers(weapon)
    assert_int(int(spawn.get("pierce", 0))).is_equal(3)


func test_combining_attaches_the_trait_and_selling_detaches_it() -> void:
    var character := _build_character(6)
    var holder: WeaponHolder = character.weapon_holder
    var template := _weapon_with_traits([{}, _poison_trait(), {}, {}, {}])

    holder.add_weapon(template)
    holder.add_weapon(template)
    var kept: BaseWeapon = holder.weapons[0]
    assert_int(kept.bound_effect_nodes.size()).is_equal(0)

    assert_bool(holder.combine(kept)).is_true()

    assert_int(kept.rarity).is_equal(BaseWeapon.Rarity.UNCOMMON)
    assert_int(kept.bound_effect_nodes.size()).is_equal(1)

    holder.remove_weapon(kept)
    assert_int(kept.bound_effect_nodes.size()).is_equal(0)


func test_a_rarity_trait_only_reacts_to_its_own_weapon() -> void:
    var runner := scene_runner(WeaponTestSupport.TEST_SCENE)
    var test_scene := runner.scene()
    get_tree().current_scene = test_scene

    var character: Character = test_scene.get_node("Character")
    var enemy: Enemy = test_scene.get_node("Enemy")
    var health: Health = enemy.get_node("Health")

    for weapon in character.weapon_holder.weapons.duplicate():
        character.weapon_holder.remove_weapon(weapon)

    var template := _weapon_with_traits([{}, _poison_trait(), {}, {}, {}])
    template.rarity = BaseWeapon.Rarity.UNCOMMON
    character.weapon_holder.add_weapon(template)
    var equipped: BaseWeapon = character.weapon_holder.weapons[0]
    assert_int(equipped.bound_effect_nodes.size()).is_equal(1)

    var em: EventManager = character.get_node("EventManager")
    var other: BaseWeapon = load(FIST).duplicate(true)
    var ctx := DamageContext.new()
    ctx.source = character
    ctx.target = enemy
    ctx.base_amount = 10.0

    ctx.weapon = other
    em.emit_event("on_hit", {"damage_context": ctx})
    assert_that(health.get_node_or_null("PoisonEffect")).is_null()

    ctx.weapon = equipped
    em.emit_event("on_hit", {"damage_context": ctx})
    assert_that(health.get_node_or_null("PoisonEffect")).is_not_null()

    test_scene.free()


func test_the_rarity_panel_lists_every_trait_with_unlocked_ones_active() -> void:
    var weapon := _weapon_with_traits([
        {}, {}, {"pierce": {"amount": 1}}, {"explosive_shot": {"fraction": 0.2}}, {},
    ])
    weapon.modifiers = {"pierce": {"amount": 2}}
    weapon.rarity = BaseWeapon.Rarity.RARE

    var rows := WeaponBuiltinEffects.trait_rows(weapon)
    assert_int(rows.size()).is_equal(2)
    var rare: ItemCardRow = rows[0]
    var epic: ItemCardRow = rows[1]
    assert_str(rare.label).is_equal("Rare")
    # A trait on a key the base already has reads as what the tier adds.
    assert_str(rare.value).contains("+1 pierce")
    assert_int(int(rare.tone)).is_equal(int(ItemCardRow.Tone.POSITIVE))
    assert_str(epic.label).is_equal("Epic")
    assert_int(int(epic.tone)).is_equal(int(ItemCardRow.Tone.MUTED))

    var panel: WeaponRarityBonuses = auto_free(
            load("res://src/ui/WeaponRarityBonuses.tscn").instantiate())
    add_child(panel)
    assert_bool(panel.show_for(weapon)).is_true()
    var text := panel.body_text()
    assert_str(text).contains("Rare")
    assert_str(text).contains("+1 pierce")
    assert_str(text).contains("Epic")


func test_the_rarity_panel_stays_hidden_without_traits() -> void:
    var weapon: BaseWeapon = load(PISTOL).duplicate(true)
    weapon.rarity_modifiers = []
    var panel: WeaponRarityBonuses = auto_free(
            load("res://src/ui/WeaponRarityBonuses.tscn").instantiate())
    add_child(panel)

    assert_bool(panel.show_for(weapon)).is_false()
    assert_bool(panel.visible).is_false()


func test_a_shop_weapon_offer_shows_the_rarity_panel() -> void:
    var character := _build_character(6)
    var shop: ShopMenu = auto_free(load(SHOP_SCENE).instantiate())
    add_child(shop)
    shop.character = character
    shop._add_shop_item_entry(_weapon_with_traits([{}, {}, {"pierce": {"amount": 1}}, {}, {}]))
    var card: ShopItemCard = shop.items_container.get_child(0)

    card._show_rarity_bonuses()

    var panel := shop.get_node_or_null("WeaponRarityBonuses") as WeaponRarityBonuses
    assert_object(panel).is_not_null()
    assert_bool(panel.visible).is_true()
    assert_str(panel.body_text()).contains("Rare")


func test_a_pellet_trait_raises_the_shotgun_pellet_count() -> void:
    var shotgun: ShotgunWeapon = load(SHOTGUN).duplicate(true)
    shotgun.rarity_modifiers.assign([{}, {}, {"pellets": {"amount": 1}}, {}, {}])
    var base := shotgun.pellet_count

    shotgun.rarity = BaseWeapon.Rarity.COMMON
    assert_int(shotgun.pellet_count_with()).is_equal(base)

    shotgun.rarity = BaseWeapon.Rarity.RARE
    assert_int(shotgun.pellet_count_with()).is_equal(base + 1)
    assert_int(shotgun.projectiles_per_attack()).is_equal(base + 1)


func test_a_poisoned_enemy_spreads_its_stacks_to_nearby_enemies_on_death() -> void:
    var runner := scene_runner(WeaponTestSupport.TEST_SCENE)
    var test_scene := runner.scene()
    get_tree().current_scene = test_scene

    var character: Character = test_scene.get_node("Character")
    var enemy: Enemy = test_scene.get_node("Enemy")
    var near_enemy := WeaponTestSupport.spawn_enemy_behind(test_scene, enemy, Vector2(40.0, 0.0))
    var far_enemy := WeaponTestSupport.spawn_enemy_behind(test_scene, enemy, Vector2(3000.0, 0.0))
    var near_health: Health = near_enemy.get_node("Health")
    var far_health: Health = far_enemy.get_node("Health")

    # A poison of known size on the dying enemy. The trait reads these fields and
    # hands them to the neighbours, so the test owns every number it asserts.
    var dead_poison := PoisonEffect.new()
    dead_poison.name = "PoisonEffect"
    dead_poison.damage_per_tick = 1.0
    dead_poison.duration = 3.0
    dead_poison.tick_interval = 1.0
    dead_poison.max_stacks = 10
    dead_poison.stacks = 4
    enemy.get_node("Health").add_child(dead_poison)

    # The script has no `class_name`, so its config is set dynamically.
    var spread = load(POISON_SPREAD).new()
    spread.stack_fraction = 0.5
    spread.radius = 5.0
    character.add_child(spread)
    spread.attachEventManager(character.get_node("EventManager"))

    var ctx := DamageContext.new()
    ctx.source = character
    ctx.target = enemy
    character.get_node("EventManager").emit_event("on_kill", {"damage_context": ctx})

    var near_poison: PoisonEffect = near_health.get_node_or_null("PoisonEffect")
    assert_object(near_poison).is_not_null()
    assert_int(near_poison.stacks).is_equal(2)
    assert_that(far_health.get_node_or_null("PoisonEffect")).is_null()

    test_scene.free()
