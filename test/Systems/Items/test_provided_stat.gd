# GdUnit TestSuite for modifiers owning a stat via `provided_stat`
# (claim/release presence; see docs/plans/dynamic-provided-stats.md).
class_name ProvidedStatTest
extends GdUnitTestSuite

const OWNER_SCENE := "res://src/Systems/Items/modifiers/CreditLineModifier.tscn"
const OWNED_STAT := "credit_limit"


func _build_holder() -> Node:
    var holder := Node.new()
    holder.name = "Holder"
    var event_manager := EventManager.new()
    event_manager.name = "EventManager"
    holder.add_child(event_manager)
    var stats := Stats.new()
    stats.name = "Stats"
    stats.event_manager = event_manager
    holder.add_child(stats)
    var health := Health.new()
    health.name = "Health"
    health.event_manager = event_manager
    holder.add_child(health)
    add_child(holder)
    return holder


func _attach_modifier(holder: Node, scene_path: String, stacks: int = 1) -> Node:
    var scene: PackedScene = load(scene_path)
    var modifier: Node = scene.instantiate()
    holder.add_child(modifier)
    modifier.attachEventManager(holder.get_node("EventManager"))
    for i in stacks:
        modifier.add_stack(true)
    return modifier


func test_provided_stat_installed_on_attach() -> void:
    var holder := _build_holder()
    var stats: Stats = holder.get_node("Stats")
    _attach_modifier(holder, OWNER_SCENE)
    assert_bool(stats.stats.has(OWNED_STAT)).is_true()
    holder.free()


func test_provided_stat_released_on_detach() -> void:
    var holder := _build_holder()
    var stats: Stats = holder.get_node("Stats")
    var modifier := _attach_modifier(holder, OWNER_SCENE)
    assert_bool(stats.stats.has(OWNED_STAT)).is_true()
    modifier.remove_latest_stack()
    assert_bool(stats.stats.has(OWNED_STAT)).is_false()
    holder.free()


func test_provided_stat_refcounted_across_installations() -> void:
    var holder := _build_holder()
    var stats: Stats = holder.get_node("Stats")
    stats.claim_provided_stat(OWNED_STAT, 1.0)
    stats.claim_provided_stat(OWNED_STAT, 1.0)
    assert_bool(stats.stats.has(OWNED_STAT)).is_true()
    stats.release_provided_stat(OWNED_STAT)
    assert_bool(stats.stats.has(OWNED_STAT)).is_true()
    stats.release_provided_stat(OWNED_STAT)
    assert_bool(stats.stats.has(OWNED_STAT)).is_false()
    holder.free()


func test_remove_item_detaches_stat() -> void:
    var holder := _build_holder()
    var item_holder := ItemHolder.new()
    item_holder.name = "ItemHolder"
    holder.add_child(item_holder)
    var stats: Stats = holder.get_node("Stats")
    var scene: PackedScene = load(OWNER_SCENE)
    var item := ItemBuilder.make_effect_item("Owner", "", scene)
    item_holder.add_item(item)
    assert_bool(stats.stats.has(OWNED_STAT)).is_true()
    item_holder.remove_item(item)
    assert_bool(stats.stats.has(OWNED_STAT)).is_false()
    holder.free()


func test_modifier_without_provided_stat_adds_nothing() -> void:
    var holder := _build_holder()
    var stats: Stats = holder.get_node("Stats")
    var before_keys: Array = stats.stats.keys()
    var modifier := BaseModifier.new()
    modifier.provided_stat = ""
    holder.add_child(modifier)
    modifier._cache_holder(holder.get_node("EventManager"))
    modifier.add_stack(true)
    assert_int(stats.stats.keys().size()).is_equal(before_keys.size())
    holder.free()
