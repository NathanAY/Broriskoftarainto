class_name DamageNumberSpawnerTest
extends GdUnitTestSuite

# A hit that deals nothing floats no number, so the player never reads a "0".
# Shield-absorbed damage still floats, because the number is what the hit took
# off the player (health plus shield), not only the health part.

const FLOATING_NUMBER_SCENE := preload("res://src/ui/numberspawn/FloatingNumber.tscn")


func test_a_zero_damage_hit_spawns_no_floating_number() -> void:
	var numbers_before := _floating_numbers(get_tree().root)

	_emit_hit(0.0, 0.0)

	var spawned := _new_since(numbers_before)
	var count := spawned.size()
	_free_all(spawned)
	assert_int(count).is_equal(0)


func test_a_hit_that_deals_damage_spawns_one_floating_number() -> void:
	var numbers_before := _floating_numbers(get_tree().root)

	_emit_hit(5.0, 0.0)

	var spawned := _new_since(numbers_before)
	var count := spawned.size()
	_free_all(spawned)
	assert_int(count).is_equal(1)


func test_a_hit_fully_absorbed_by_shield_still_floats_the_absorbed_amount() -> void:
	var numbers_before := _floating_numbers(get_tree().root)

	_emit_hit(0.0, 3.0)

	var spawned := _new_since(numbers_before)
	var count := spawned.size()
	_free_all(spawned)
	assert_int(count).is_equal(1)


func _emit_hit(final_amount: float, shield_absorbed: float) -> void:
	var event_manager: EventManager = auto_free(EventManager.new())
	var spawner: DamageNumberSpawner = auto_free(DamageNumberSpawner.new())
	spawner.event_manager = event_manager
	spawner.damage_number_scene = FLOATING_NUMBER_SCENE
	add_child(event_manager)
	add_child(spawner)

	var body: Node2D = auto_free(Node2D.new())
	add_child(body)
	var ctx := DamageContext.new()
	ctx.target = body
	ctx.final_amount = final_amount
	ctx.energy_shield_absorbed = shield_absorbed

	event_manager.emit_event("after_deal_damage", {"damage_context": ctx})


func _floating_numbers(node: Node) -> Array[FloatingNumber]:
	var found: Array[FloatingNumber] = []
	if node is FloatingNumber:
		found.append(node)
	for child in node.get_children():
		found.append_array(_floating_numbers(child))
	return found


func _new_since(numbers_before: Array[FloatingNumber]) -> Array[FloatingNumber]:
	var now := _floating_numbers(get_tree().root)
	var fresh: Array[FloatingNumber] = []
	for number in now:
		if not numbers_before.has(number):
			fresh.append(number)
	return fresh


func _free_all(numbers: Array[FloatingNumber]) -> void:
	for number in numbers:
		number.free()
