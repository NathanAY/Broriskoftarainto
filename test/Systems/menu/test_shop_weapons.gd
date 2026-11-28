# shop selling weapons (10% chance per offer).
class_name ShopWeaponsTest
extends GdUnitTestSuite

const SHOP_SCENE := "res://src/Scenes/menu/ShopMenu.tscn"
const CARD_SCENE := "res://src/Scenes/menu/ShopItemCard.tscn"
const PISTOL_WEAPON := "res://src/Resources/weapons/Pistol.tres"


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
    var weapon_holder := WeaponHolder.new()
    weapon_holder.name = "WeaponHolder"
    character.add_child(weapon_holder)
    return character


func test_card_displays_weapon() -> void:
    var card: ShopItemCard = load(CARD_SCENE).instantiate()
    add_child(card)
    var weapon: BaseWeapon = load(PISTOL_WEAPON)
    card.set_item_display(weapon)

    assert_int(card.icon_holder.get_child_count()).is_equal(1)
    assert_str(card.name_label.text).contains(weapon.name)

    card.free()


func test_buy_weapon_equips_in_weapon_holder() -> void:
    var shop = load(SHOP_SCENE).instantiate()
    add_child(shop)
    var character := _build_character()
    shop.character = character
    # Enough money for any shop price; the price itself comes from the config floor and type prices.
    character.stats.set_base_stat("money", 100)
    # The character stays off-tree, and needs no wiring: `weapon_holder` and the
    # holder's own `hold_owner` resolve on access.
    var weapon_holder: WeaponHolder = character.weapon_holder

    var weapon: BaseWeapon = load(PISTOL_WEAPON)
    shop._add_shop_item_entry(weapon)
    var card: ShopItemCard = shop.items_container.get_child(0)
    assert_str(card.primary_button.text).is_equal("Buy (%d)" % card.price)
    card.primary_button.pressed.emit()

    assert_int(weapon_holder.weapons.size()).is_equal(1)
    assert_float(character.get_node("Stats").stats.get("money", 0.0)).is_equal(100.0 - card.price)

    weapon_holder.weapons = []
    character.free()
    shop.free()


func test_gaining_shop_discount_reprices_offers_already_in_the_row() -> void:
    var shop = load(SHOP_SCENE).instantiate()
    add_child(shop)
    var character := _build_character()
    shop.character = character
    character.stats.set_base_stat("money", 1000)
    shop._add_shop_item_entry(load(PISTOL_WEAPON))
    var card: ShopItemCard = shop.items_container.get_child(0)
    var full_price: int = card.price

    # What buying a discount item does to the stat; the refresh is what every purchase runs.
    character.stats.set_base_stat("shop_discount", 1.0)
    shop._refresh_affordability()

    assert_int(card.price).is_equal(shop.price_analyzer.get_price(card.get_meta("item"), 0, 1.0))
    assert_int(card.price).is_less(full_price)
    assert_str(card.primary_button.text).is_equal("Buy (%d)" % card.price)

    # The click must charge the new price, not the one the card was built with.
    card.primary_button.pressed.emit()
    assert_float(character.stats.get_stat("money")).is_equal(1000.0 - card.price)

    character.weapon_holder.weapons = []
    character.free()
    shop.free()


func test_sell_equipped_weapon_refunds_half_price() -> void:
    var shop = load(SHOP_SCENE).instantiate()
    add_child(shop)
    var character := _build_character()
    shop.character = character
    var weapon_holder: WeaponHolder = character.weapon_holder
    var weapon: BaseWeapon = load(PISTOL_WEAPON)
    weapon_holder.add_weapon(weapon)
    shop._update_character_info()

    var button: Button = shop.weapons_container.get_child(0).get_node_or_null("SellButton")
    assert_object(button).is_not_null()
    var price: int = shop.price_analyzer.get_price(weapon)
    var refund: int = shop.price_analyzer.get_sell_price(weapon)
    assert_int(refund).is_less(price)
    button.pressed.emit()

    assert_int(weapon_holder.weapons.size()).is_equal(0)
    assert_float(character.get_node("Stats").stats.get("money", 0.0)).is_equal(float(refund))

    character.free()
    shop.free()


func test_factory_returns_random_weapon() -> void:
    var factory: ItemFactory = load("res://src/Systems/Items/ItemFactory.tscn").instantiate()
    add_child(factory)
    var weapon: BaseWeapon = factory.get_random_weapon()
    assert_that(weapon).is_not_null()
    assert_that(weapon is BaseWeapon).is_true()
    assert_str(weapon.name).is_not_empty()
    collect_orphan_node_details()


func test_shop_offer_generation_mixes_weapons_and_items() -> void:
    var shop = load(SHOP_SCENE).instantiate()
    add_child(shop)
    var factory: ItemFactory = load("res://src/Systems/Items/ItemFactory.tscn").instantiate()
    add_child(factory)
    factory.rng.seed = 12345
    shop.item_factory = factory

    var saw_weapon := false
    var saw_item := false
    for i in range(60):
        var offer: Resource = shop._generate_shop_offer()
        assert_that(offer).is_not_null()
        if offer is BaseWeapon:
            saw_weapon = true
        else:
            saw_item = true

    assert_bool(saw_weapon).is_true()
    assert_bool(saw_item).is_true()

    collect_orphan_node_details()