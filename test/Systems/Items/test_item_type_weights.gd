# How often generate_random_item() picks a buff or debuff.
# The expected share is read from items.generation.type_weights, so rebalancing the
# config does not break this suite; only the mechanic (buff+debuff share == their weight share) is checked.
class_name ItemTypeWeightsTest
extends GdUnitTestSuite

const SAMPLES := 2000
const TOLERANCE := 0.03

func test_buff_and_debuff_share_matches_their_configured_weight() -> void:
    var factory : ItemFactory = auto_free(load("res://src/Systems/Items/ItemFactory.tscn").instantiate())
    add_child(factory)
    # A fixed seed makes the sample repeatable instead of failing on a rare
    # unlucky draw; the tolerance still has to hold for this sample.
    factory.rng.seed = 7
    var weights: Dictionary = GameConfig.section("items.generation").get("type_weights", {})
    var total := 0.0
    for type_name in ["stat", "effect", "buff", "debuff"]:
        total += float(weights.get(type_name, 0.0))
    var expected := (float(weights.get("buff", 0.0)) + float(weights.get("debuff", 0.0))) / total

    var hits := 0
    for i in range(SAMPLES):
        var item: Item = factory.generate_random_item()
        if ItemTooltip.is_buff_item(item) or ItemTooltip.is_debuff_item(item):
            hits += 1
    var observed := float(hits) / SAMPLES
    assert_float(observed).override_failure_message(
        "buff+debuff share %.3f, expected %.3f" % [observed, expected]).is_between(expected - TOLERANCE, expected + TOLERANCE)
