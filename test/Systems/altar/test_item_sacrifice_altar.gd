class_name ItemSacrificeAltarTest
extends GdUnitTestSuite

## The altar trades `sacrifice_cost` random items for its reward item, then
## raises the cost of the next trade.


func _setup() -> Dictionary:
	var runner := scene_runner("res://test/TestScene.tscn")
	var test_scene := runner.scene()
	get_tree().current_scene = test_scene
	var holder: ItemHolder = test_scene.get_node("Character").item_holder
	for item in holder.items.duplicate():
		holder.remove_item(item)
	var altar := ItemSacrificeAltar.new()
	test_scene.add_child(altar)
	altar.add_item(ItemBuilder.make_stat_item("Reward", "the altar's item", {}))
	return {"scene": test_scene, "holder": holder, "altar": altar}


func test_sacrifice_trades_items_for_the_reward_and_raises_the_cost() -> void:
	var ctx := _setup()
	var holder: ItemHolder = ctx["holder"]
	var altar: ItemSacrificeAltar = ctx["altar"]
	for i in altar.sacrifice_cost + 1:
		holder.add_item(ItemBuilder.make_stat_item("Offering %d" % i, "", {}))
	var count_before := holder.items.size()
	var cost := altar.sacrifice_cost

	altar.default_action()

	assert_bool(holder.items.has(altar.altar_item)).is_true()
	assert_int(holder.items.size()).is_equal(count_before - cost + 1)
	assert_int(altar.sacrifice_cost).is_greater(cost)
	ctx["scene"].free()


func test_sacrifice_without_enough_items_changes_nothing() -> void:
	var ctx := _setup()
	var holder: ItemHolder = ctx["holder"]
	var altar: ItemSacrificeAltar = ctx["altar"]
	var cost := altar.sacrifice_cost

	altar.default_action()

	assert_bool(holder.items.has(altar.altar_item)).is_false()
	assert_int(altar.sacrifice_cost).is_equal(cost)
	ctx["scene"].free()


## The altar offers only its two buttons: the offering, reward and cost text stay hidden.
func test_altar_menu_hides_description() -> void:
	var ctx := _setup()
	var altar: ItemSacrificeAltar = ctx["altar"]

	altar.show_menu()

	var description: Control = altar.interaction_menu.get_node("Description")
	assert_bool(description.visible).is_false()
	ctx["scene"].free()


func test_altar_second_button_destroys_and_heals() -> void:
	var ctx := _setup()
	var altar: ItemSacrificeAltar = ctx["altar"]

	altar.show_menu()

	var destroy_button: Button = altar.interaction_menu.get_node("Button2")
	assert_bool("heal" in destroy_button.text.to_lower()).is_true()
	ctx["scene"].free()


## Destroy-and-heal restores the character to full health and removes the altar.
func test_altar_destroy_and_heal_restores_full_health_and_removes_altar() -> void:
	var ctx := _setup()
	var altar: ItemSacrificeAltar = ctx["altar"]
	var character: Character = ctx["scene"].get_node("Character")
	var health: Health = character.get_node("Health")
	health.current_health = 1.0

	altar._on_destroy_and_heal()

	assert_float(health.current_health).is_equal(health.max_health)
	assert_bool(altar.is_queued_for_deletion()).is_true()
	ctx["scene"].free()
