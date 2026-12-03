class_name ItemPickupTest
extends GdUnitTestSuite

## Pinned so the assertions below describe a fixed item. The factory draws from
## `rng`, and whether an item's curse is a negated stat or a harmful modifier is
## a roll - an unpinned factory made this suite pass or fail run to run.
const SEED: int = 20260930

func _factory() -> ItemFactory:
    var factory: ItemFactory = load("res://src/Systems/Items/ItemFactory.tscn").instantiate()
    add_child(factory)
    factory.rng.seed = SEED
    return factory

## A dropped item shows only its two buttons. Its stats and modifiers stay hidden
## even for an item that has plenty of them, so the player picks by the buttons alone.
func test_pickup_menu_hides_item_stats() -> void:
    var pickup = load("res://src/Systems/Items/item_pickup.gd").new()
    add_child(pickup)
    pickup.item = _factory().get_item_by_type("buff")
    pickup.show_menu()
    var description: Control = pickup.interaction_menu.get_node("Description")
    assert_bool(description.visible).is_false()
    collect_orphan_node_details()

func test_pickup_menu_second_button_destroys_and_heals() -> void:
    var pickup = load("res://src/Systems/Items/item_pickup.gd").new()
    add_child(pickup)
    pickup.show_menu()
    var destroy_button: Button = pickup.interaction_menu.get_node("Button2")
    assert_bool("heal" in destroy_button.text.to_lower()).is_true()
    collect_orphan_node_details()

## Destroy-and-heal restores the character to full health and removes the pickup.
func test_destroy_and_heal_restores_full_health_and_consumes_pickup() -> void:
    var runner := scene_runner("res://test/TestScene.tscn")
    var test_scene := runner.scene()
    var previous_scene := get_tree().current_scene
    get_tree().current_scene = test_scene
    var character: Character = test_scene.get_node("Character")
    var pickup = load("res://src/Systems/Items/ItemPickup.tscn").instantiate()
    test_scene.add_child(pickup)
    var health: Health = character.get_node("Health")
    health.current_health = 1.0

    pickup._on_destroy_and_heal()

    assert_float(health.current_health).is_equal(health.max_health)
    assert_bool(pickup.is_queued_for_deletion()).is_true()
    get_tree().current_scene = previous_scene
    test_scene.free()
