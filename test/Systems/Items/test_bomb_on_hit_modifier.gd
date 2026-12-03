# BombOnHitModifier: a bomb is armed on a target and detonates after a delay. The target
# can die during that delay, so the fuse must still clean up its own timer and bomb visual
# when it fires against a freed target.
class_name BombOnHitModifierTest
extends GdUnitTestSuite

const SCENE := "res://src/Systems/Items/modifiers/bombOnHitModifier.tscn"


## The holder layout a modifier attaches to: an EventManager and Stats as siblings.
func _build_holder() -> Node2D:
	var holder := Node2D.new()
	holder.name = "Holder"
	var em := EventManager.new()
	em.name = "EventManager"
	holder.add_child(em)
	var stats := Stats.new()
	stats.name = "Stats"
	stats.event_manager = em
	holder.add_child(stats)
	auto_free(holder)
	add_child(holder)
	return holder


func _fuses(modifier: BaseModifier) -> Array:
	return modifier.get_children().filter(func(node): return node is Timer)


## The target dies before its bomb's fuse runs. The fuse must still free its timer; if the
## detonation rejects the freed target before its body runs, the timer is left behind.
func test_fuse_cleans_up_its_timer_when_its_target_died_first() -> void:
	var holder := _build_holder()
	var modifier := BaseModifier.attach(load(SCENE), holder, holder.get_node("EventManager"))
	var target := Node2D.new()
	holder.add_child(target)
	modifier._attach_bomb(target, 10.0)
	assert_array(_fuses(modifier)).has_size(1)

	target.free()
	var fuse: Timer = _fuses(modifier)[0]
	fuse.timeout.emit()
	await await_idle_frame()

	assert_array(_fuses(modifier)).is_empty()
