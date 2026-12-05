## Weapon classes and set bonuses: weapons carry class tags, the holder counts
## them, and a class only helps weapons that carry its tag.
class_name WeaponClassesTest
extends GdUnitTestSuite

const PISTOL := "res://src/Resources/weapons/Pistol.tres"
const FIST := "res://src/Resources/weapons/Fist.tres"
const SHOP_SCENE := "res://src/Scenes/menu/ShopMenu.tscn"


func _build_character(max_weapons: int, set_bonus_enabled: bool) -> Character:
    var character: Character = auto_free(Character.new())
    character.name = "Character"
    var event_manager := EventManager.new()
    event_manager.name = "EventManager"
    character.add_child(event_manager)
    var stats := Stats.new()
    stats.name = "Stats"
    stats.event_manager = event_manager
    character.add_child(stats)
    var weapon_holder := WeaponHolder.new()
    weapon_holder.name = "WeaponHolder"
    weapon_holder.max_weapons = max_weapons
    weapon_holder.set_bonus_enabled = set_bonus_enabled
    character.add_child(weapon_holder)
    return character


## The configured entry for one tier of one class.
func _tier(tag: String, index: int) -> Dictionary:
    var tiers: Array = WeaponClasses.class_configs().get(tag, {}).get("tiers", [])
    return tiers[index] if index < tiers.size() else {}


func test_two_weapons_grant_the_first_tier_and_removing_one_takes_it_away() -> void:
    var character := _build_character(6, true)
    var holder: WeaponHolder = character.weapon_holder
    var threshold := int(WeaponClasses.thresholds()[0])
    var expected := float(_tier("Firearm", 0).get("pierce", 0))
    var stat := WeaponClasses.stat_key("Firearm", "pierce")

    holder.add_weapon(load(PISTOL))
    assert_float(character.stats.get_stat(stat)).is_equal_approx(0.0, 0.0001)
    for i in threshold - 1:
        holder.add_weapon(load(PISTOL))

    assert_int(holder.class_counts().get("Firearm", 0)).is_equal(threshold)
    assert_float(character.stats.get_stat(stat)).is_equal_approx(expected, 0.0001)

    holder.remove_weapon(holder.weapons[0])
    assert_float(character.stats.get_stat(stat)).is_equal_approx(0.0, 0.0001)


func test_a_class_bonus_reaches_a_weapon_of_that_class_and_not_another() -> void:
    var character := _build_character(6, true)
    var holder: WeaponHolder = character.weapon_holder
    var threshold := int(WeaponClasses.thresholds()[0])
    for i in threshold:
        holder.add_weapon(load(PISTOL))
    holder.add_weapon(load(FIST))
    var pistol: BaseWeapon = holder.weapons[0]
    var fist: BaseWeapon = holder.weapons[holder.weapons.size() - 1]

    assert_bool(pistol.has_class("Firearm")).is_true()
    assert_bool(fist.has_class("Firearm")).is_false()
    assert_float(pistol.class_stat_with(character.stats, "pierce")).is_greater(0.0)
    assert_float(fist.class_stat_with(character.stats, "pierce")).is_equal_approx(0.0, 0.0001)


func test_a_two_tag_weapon_counts_toward_both_classes() -> void:
    var character := _build_character(6, true)
    var holder: WeaponHolder = character.weapon_holder
    var threshold := int(WeaponClasses.thresholds()[0])
    for i in threshold:
        holder.add_weapon(load(PISTOL))
    var counts := holder.class_counts()
    var pistol: BaseWeapon = holder.weapons[0]

    assert_int(counts.get("Firearm", 0)).is_equal(threshold)
    assert_int(counts.get("Precision", 0)).is_equal(threshold)
    var expected := pistol.crit_chance * (1.0 + float(_tier("Precision", 0).get("critical_chance_increase", 0.0)))
    assert_float(pistol.crit_chance_with(character.stats)).is_equal_approx(expected, 0.0001)


func test_an_enemy_holder_with_the_same_weapons_gets_no_set_bonuses() -> void:
    # `set_bonus_enabled` is the player-only gate; an enemy holder keeps the
    # default false, even while its count would qualify.
    var character := _build_character(0, false)
    var holder: WeaponHolder = character.weapon_holder
    var threshold := int(WeaponClasses.thresholds()[0])
    for i in threshold:
        holder.add_weapon(load(PISTOL))
    var pistol: BaseWeapon = holder.weapons[0]
    var piercing := WeaponClasses.stat_key("Firearm", "pierce")

    assert_int(holder.class_counts().get("Firearm", 0)).is_equal(threshold)
    assert_float(character.stats.get_stat(piercing)).is_equal_approx(0.0, 0.0001)
    assert_float(pistol.crit_chance_with(character.stats)).is_equal_approx(pistol.crit_chance, 0.0001)


func test_an_effect_tier_attaches_only_to_its_class_and_leaves_with_the_tier() -> void:
    var character := _build_character(6, true)
    var holder: WeaponHolder = character.weapon_holder
    var threshold := int(WeaponClasses.thresholds()[1])
    for i in threshold:
        holder.add_weapon(load(PISTOL))

    var bound := _class_bound_effects(holder)
    assert_int(bound).is_equal(1)

    holder.remove_weapon(holder.weapons[0])
    assert_int(_class_bound_effects(holder)).is_equal(0)


## How many live effect nodes are scoped to a class rather than one weapon.
func _class_bound_effects(holder: WeaponHolder) -> int:
    var count := 0
    for child in holder.get_children():
        if child is BaseModifier and not (child as BaseModifier).bound_class.is_empty() \
                and not child.is_queued_for_deletion():
            count += 1
    return count


func test_the_header_shows_the_count_toward_the_next_threshold() -> void:
    var character := _build_character(6, true)
    var holder: WeaponHolder = character.weapon_holder
    holder.add_weapon(load(PISTOL))
    var text := WeaponClasses.header_text(holder.weapons[0], holder.class_counts(), true)

    assert_str(text).contains("Firearm 1/%d" % WeaponClasses.next_threshold(1))


func test_the_card_body_no_longer_repeats_the_classes() -> void:
    var character := _build_character(6, true)
    var holder: WeaponHolder = character.weapon_holder
    for i in int(WeaponClasses.thresholds()[1]):
        holder.add_weapon(load(PISTOL))
    var rows := ItemTooltip.card_rows(holder.weapons[0], character.stats)
    var labels: Array = rows.map(func(row: ItemCardRow) -> String: return row.label)

    assert_bool(labels.has("Classes")).is_false()
    assert_bool(labels.any(func(label: String) -> bool: return label.begins_with("Firearm ("))).is_false()


func test_the_bonus_card_lists_every_tier_from_the_first_weapon() -> void:
    # One Pistol reaches no tier, but the whole path must still be readable.
    var character := _build_character(6, true)
    var holder: WeaponHolder = character.weapon_holder
    holder.add_weapon(load(PISTOL))
    var card: WeaponSetBonuses = auto_free(load("res://src/ui/WeaponSetBonuses.tscn").instantiate())
    add_child(card)

    assert_bool(card.show_for(holder.weapons[0], holder.class_counts())).is_true()
    for threshold in WeaponClasses.thresholds():
        assert_str(card.body_text()).contains("Firearm (%d)" % int(threshold))
        assert_str(card.body_text()).contains("Precision (%d)" % int(threshold))
    var rows := WeaponClasses.bonus_rows(holder.weapons[0], holder.class_counts())
    assert_bool(rows.all(func(row: ItemCardRow) -> bool: return row.tone == ItemCardRow.Tone.MUTED)).is_true()
    # The two tags are separate groups, so there is one separator between them.
    var separators := card.groups.get_children().filter(func(child: Node) -> bool: return child is HSeparator)
    assert_int(separators.size()).is_equal(holder.weapons[0].classes.size() - 1)


func test_reached_tiers_are_active_and_the_rest_stay_muted() -> void:
    var character := _build_character(6, true)
    var holder: WeaponHolder = character.weapon_holder
    for i in int(WeaponClasses.thresholds()[0]):
        holder.add_weapon(load(PISTOL))
    var rows := WeaponClasses.bonus_rows(holder.weapons[0], holder.class_counts())
    var active := rows.filter(func(row: ItemCardRow) -> bool: return row.tone == ItemCardRow.Tone.POSITIVE)

    # Both tags reach tier 0; the higher tiers are still listed, muted.
    assert_int(active.size()).is_equal(holder.weapons[0].classes.size())
    assert_bool(rows.any(func(row: ItemCardRow) -> bool: return row.tone == ItemCardRow.Tone.MUTED)).is_true()


func test_a_shop_weapon_offer_shows_the_bonus_card() -> void:
    var character := _build_character(6, true)
    var shop: ShopMenu = auto_free(load(SHOP_SCENE).instantiate())
    add_child(shop)
    shop.character = character
    shop._add_shop_item_entry(load(PISTOL).duplicate(true))
    var card: ShopItemCard = shop.items_container.get_child(0)

    card._show_set_bonuses()
    var panel := shop.get_node_or_null("WeaponSetBonuses") as WeaponSetBonuses
    assert_object(panel).is_not_null()
    assert_bool(panel.visible).is_true()
    assert_str(panel.body_text()).contains("Firearm (%d)" % int(WeaponClasses.thresholds()[0]))
