class_name ItemFactoryTest
extends GdUnitTestSuite

# Test suite for ItemFactory
func test_stat_creation_stat() -> void:
    var factory : ItemFactory = load("res://src/Systems/Items/ItemFactory.tscn").instantiate()
    add_child(factory)
    var item = factory.get_item_by_type("stat")
    assert_object(item).is_not_null()
    collect_orphan_node_details()

func test_stat_creation_effect() -> void:
    var factory : ItemFactory = load("res://src/Systems/Items/ItemFactory.tscn").instantiate()
    add_child(factory)
    var item = factory.get_item_by_type("effect")
    assert_object(item).is_not_null()
    collect_orphan_node_details()

func test_stat_creation_buff() -> void:
    var factory : ItemFactory = load("res://src/Systems/Items/ItemFactory.tscn").instantiate()
    add_child(factory)
    var item = factory.get_item_by_type("buff")
    assert_object(item).is_not_null()
    collect_orphan_node_details()

func test_stat_creation_debuff() -> void:
    var factory : ItemFactory = load("res://src/Systems/Items/ItemFactory.tscn").instantiate()
    add_child(factory)
    var item = factory.get_item_by_type("debuff")
    assert_object(item).is_not_null()
    collect_orphan_node_details()

## Enemies barely use most stats, so a debuff only ever touches these three. The
## check covers the payload, the curse, and the extra rarity lines: a debuff that
## rolled any other stat anywhere on the item would fail it.
func test_debuff_only_ever_touches_damage_attack_speed_or_movement_speed() -> void:
    var factory : ItemFactory = load("res://src/Systems/Items/ItemFactory.tscn").instantiate()
    add_child(factory)
    factory.rng.seed = 7
    var allowed: Array = ["damage", "attack_speed", "movement_speed"]
    for i in range(300):
        var item: Item = factory.get_item_by_type("debuff")
        factory.apply_rarity(item, BaseWeapon.Rarity.LEGENDARY)
        var stats_touched: Array = item.modifiers.keys()
        stats_touched.append_array(ItemTooltip.peek_packed_modifiers(item.effect_scene[0]).keys())
        for stat_name in stats_touched:
            assert_bool(stat_name in allowed).override_failure_message(
                "debuff '%s' touches %s" % [item.name, stat_name]).is_true()
    collect_orphan_node_details()

func test_buff_description_names_actual_trigger() -> void:
    var factory : ItemFactory = load("res://src/Systems/Items/ItemFactory.tscn").instantiate()
    add_child(factory)
    var item: Item = factory.get_item_by_type("buff")
    assert_object(item).is_not_null()
    assert_bool("when triggered" in item.description).is_false()
    assert_bool("Triggers on" in item.description).is_true()
    var trigger := ItemTooltip.peek_packed_trigger(item.effect_scene[0])
    assert_bool(trigger.is_empty()).is_false()
    assert_bool(ItemTooltip.humanize_trigger(trigger) in item.description).is_true()
    var lines: PackedStringArray = ItemTooltip.tooltip_lines(item)
    for line in lines:
        assert_bool("when triggered" in line).is_false()
    collect_orphan_node_details()

func test_debuff_description_names_actual_trigger() -> void:
    var factory : ItemFactory = load("res://src/Systems/Items/ItemFactory.tscn").instantiate()
    add_child(factory)
    var item: Item = factory.get_item_by_type("debuff")
    assert_object(item).is_not_null()
    assert_bool("when triggered" in item.description).is_false()
    assert_bool("Triggers on" in item.description).is_true()
    var trigger := ItemTooltip.peek_packed_trigger(item.effect_scene[0])
    assert_bool(trigger.is_empty()).is_false()
    assert_bool(ItemTooltip.humanize_trigger(trigger) in item.description).is_true()
    var lines: PackedStringArray = ItemTooltip.tooltip_lines(item)
    for line in lines:
        assert_bool("when triggered" in line).is_false()
    collect_orphan_node_details()
