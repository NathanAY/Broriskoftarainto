class_name DamageNumberColourTest
extends GdUnitTestSuite

# A crit with no element tag is orange. A poison or explosion hit keeps its tag
# colour whether or not it crits, so a crit never hides the element.

const BASE := Color(1, 0, 0)


func test_a_crit_without_a_tag_is_orange() -> void:
	var colour := DamageNumberSpawner.colour_for([], true, BASE)

	assert_bool(colour.is_equal_approx(DamageNumberSpawner.CRIT_COLOR)).is_true()
	# Orange sits between red and yellow: red-dominant, then green, then little blue.
	assert_bool(colour.r > colour.g and colour.g > colour.b).is_true()


func test_a_plain_untagged_hit_keeps_the_base_colour() -> void:
	var colour := DamageNumberSpawner.colour_for([], false, BASE)

	assert_bool(colour.is_equal_approx(BASE)).is_true()


func test_a_crit_does_not_change_a_poison_or_explosion_colour() -> void:
	for tag in ["poison", "explosion"]:
		var tags: Array[String] = [tag]
		var plain := DamageNumberSpawner.colour_for(tags, false, BASE)
		var crit := DamageNumberSpawner.colour_for(tags, true, BASE)

		assert_bool(crit.is_equal_approx(plain)).is_true()
		assert_bool(plain.is_equal_approx(BASE)).is_false()
