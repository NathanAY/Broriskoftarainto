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
