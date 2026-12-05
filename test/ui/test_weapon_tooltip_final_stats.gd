extends GdUnitTestSuite
## An equipped weapon's tooltip shows the holder-scaled value after the base one:
## "Damage: 10 (16)". Expectations are derived from the weapon and the stats
## under test, never from `.tres` balance numbers.

const PISTOL_WEAPON := "res://src/Resources/weapons/Pistol.tres"


## The Pistol without its scaling: these tests pin the base and final numbers,
## and the scaling suffix on the Damage row is pinned in
## `test/Systems/weapon/test_weapon_damage_scaling.gd`.
func _pistol() -> BaseWeapon:
    var weapon: BaseWeapon = load(PISTOL_WEAPON).duplicate()
    weapon.scaling = {}
    return weapon


func _make_stats() -> Stats:
    var event_manager := EventManager.new()
    var stats := Stats.new()
    stats.event_manager = event_manager
    stats.add_child(event_manager)
    return auto_free(stats)


func _row(weapon: BaseWeapon, label: String) -> String:
    for row in ItemTooltip.weapon_card_rows(weapon):
        var typed: ItemCardRow = row
        if typed.kind == ItemCardRow.Kind.WEAPON and typed.label == label:
            return typed.value
    return ""


func test_unbound_weapon_shows_base_only() -> void:
    var weapon: BaseWeapon = _pistol()
    assert_str(_row(weapon, "Damage")).is_equal(ItemTooltip.format_value(weapon.rarity_damage()))
    assert_str(_row(weapon, "Attack Speed")).not_contains("(")


func test_bound_weapon_shows_final_values_in_parentheses() -> void:
    var weapon: BaseWeapon = _pistol()
    var stats := _make_stats()
    stats.set_base_stat("damage", 1.6)
    stats.set_base_stat("attack_speed", 1.5)
    weapon.stats = stats

    var base_damage := ItemTooltip.format_value(snappedf(weapon.rarity_damage(), 0.01))
    var final_damage := ItemTooltip.format_value(snappedf(weapon.current_damage, 0.01))
    assert_str(_row(weapon, "Damage")).is_equal("%s (%s)" % [base_damage, final_damage])

    var base_speed := ItemTooltip.format_value(snappedf(weapon.base_attack_speed, 0.01))
    var final_speed := ItemTooltip.format_value(snappedf(weapon.base_attack_speed * 1.5, 0.01))
    assert_str(_row(weapon, "Attack Speed")).is_equal("%s (%s) attack/sec" % [base_speed, final_speed])


func test_unequipped_weapon_uses_passed_holder_stats() -> void:
    # A shop offer is not equipped, so the shop hands it the player's stats.
    var weapon: BaseWeapon = _pistol()
    var stats := _make_stats()
    stats.set_base_stat("damage", 2.0)
    var expected := ItemTooltip.format_value(snappedf(weapon.damage_with(stats), 0.01))
    var value := ""
    for row in ItemTooltip.weapon_card_rows(weapon, stats):
        if (row as ItemCardRow).label == "Damage":
            value = (row as ItemCardRow).value
    assert_str(value).ends_with("(%s)" % expected)
    # ...and the offer resource itself is not bound by it.
    assert_object(weapon.stats).is_null()


func test_shop_weapon_offer_follows_player_stats() -> void:
    var character := Character.new()
    var event_manager := EventManager.new()
    event_manager.name = "EventManager"
    character.add_child(event_manager)
    var stats := Stats.new()
    stats.name = "Stats"
    stats.event_manager = event_manager
    character.add_child(stats)
    auto_free(character)

    var shop = auto_free(load("res://src/Scenes/menu/ShopMenu.tscn").instantiate())
    add_child(shop)
    shop.character = character
    var weapon: BaseWeapon = _pistol()
    shop._add_shop_item_entry(weapon)
    var card: ShopItemCard = shop.items_container.get_child(shop.items_container.get_child_count() - 1)
    # Neutral stats: base number only.
    assert_str(card.info_label.text).not_contains("(")

    stats.set_base_stat("damage", 2.0)
    shop._update_stats()
    var expected := ItemTooltip.format_value(snappedf(weapon.damage_with(stats), 0.01))
    assert_str(card.info_label.text).contains("(%s)" % expected)


## Mid-stage the card must show what the weapon has dealt so far, not only the
## finished stage's figure.
func test_tooltip_shows_damage_dealt_so_far_this_stage() -> void:
    var weapon: BaseWeapon = _pistol()
    weapon.stats = _make_stats()
    weapon.record_damage(3.5)
    assert_str(_row(weapon, "Stage Damage")).is_equal(ItemTooltip.format_value(snappedf(3.5, 0.01)))


## A shop offer has not been used yet, so its card has no stage damage to report.
func test_shop_offer_has_no_stage_damage_row() -> void:
    var weapon: BaseWeapon = _pistol()
    assert_str(_row(weapon, "Stage Damage")).is_empty()


func test_stage_damage_is_the_last_row_of_the_card() -> void:
    # A description adds a flavor row after the stat rows, so this would fail
    # while the stage row sat before it.
    var weapon: BaseWeapon = _pistol()
    weapon.stats = _make_stats()
    weapon.description = "A test description."
    var rows: Array = ItemTooltip.weapon_card_rows(weapon)
    var last: ItemCardRow = rows.back()
    assert_int(last.kind).is_equal(ItemCardRow.Kind.WEAPON)
    assert_str(last.label).is_equal("Stage Damage")


## An item whose own effect deals damage gets the same Stage Damage line as a weapon,
## last on its card.
func test_damage_dealing_item_shows_stage_damage_last() -> void:
    var item := Item.new()
    item.name = "Spinning Shurikens"
    item.effect_scene = [load("res://src/Systems/Items/modifiers/SpinningShurikensModifier.tscn")]
    item.record_damage(3.5)
    var rows: Array = ItemTooltip.card_rows(item)
    var last: ItemCardRow = rows.back()
    assert_int(last.kind).is_equal(ItemCardRow.Kind.WEAPON)
    assert_str(last.label).is_equal("Stage Damage")
    assert_str(last.value).is_equal(ItemTooltip.format_value(snappedf(3.5, 0.01)))


## An item that deals no damage of its own has nothing to report in a stage.
func test_item_without_item_damage_has_no_stage_damage_row() -> void:
    var item := Item.new()
    item.name = "Damage Plus"
    item.modifiers = {"damage": {"flat": 0.5}}
    for row in ItemTooltip.card_rows(item):
        assert_str((row as ItemCardRow).label).is_not_equal("Stage Damage")


func test_neutral_stats_add_no_parentheses() -> void:
    # Default stats (damage 1, no flat, attack_speed 1) do not change anything,
    # so the card stays as short as an unequipped weapon's.
    var weapon: BaseWeapon = _pistol()
    weapon.stats = _make_stats()
    assert_str(_row(weapon, "Damage")).not_contains("(")
    assert_str(_row(weapon, "Attack Speed")).not_contains("(")
