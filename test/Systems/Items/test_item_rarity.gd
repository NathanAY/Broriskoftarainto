# generated item rarity (`ItemFactory.roll_rarity` /
# `apply_rarity`). Every expectation is derived from `Item.rarity_value`, so the
# suite pins the mechanic and not the numbers in `game_config.json`.
class_name ItemRarityTest
extends GdUnitTestSuite

const FACTORY_SCENE := "res://src/Systems/Items/ItemFactory.tscn"
const BUFF_SCENE := "res://src/Systems/Items/Buffs/buff.tscn"
const KNOCKBACK_SCENE := "res://src/Systems/Items/modifiers/KnockbackModifier.tscn"
const SEED: int = 20261122
const BATCH: int = 2000
const LEGENDARY := BaseWeapon.Rarity.LEGENDARY


func _factory() -> ItemFactory:
	var factory: ItemFactory = load(FACTORY_SCENE).instantiate()
	add_child(factory)
	factory.rng.seed = SEED
	return factory


func _counts(factory: ItemFactory, stage: int) -> Array[int]:
	var counts: Array[int] = [0, 0, 0, 0, 0]
	for i in range(BATCH):
		counts[factory.roll_rarity(stage)] += 1
	return counts


## Counts over `BATCH` draws at a fixed luck, with the seed reset first so two
## calls with equal `boost` are set-equal rather than merely similar.
func _counts_with_luck(factory: ItemFactory, stage: int, luck: float) -> Array[int]:
	factory.rng.seed = SEED
	var counts: Array[int] = [0, 0, 0, 0, 0]
	for i in range(BATCH):
		counts[factory.roll_rarity_with_luck(stage, luck)] += 1
	return counts


func _counts_of_at_least_rare(counts: Array[int]) -> int:
	return counts[BaseWeapon.Rarity.RARE] + counts[BaseWeapon.Rarity.EPIC] + counts[LEGENDARY]


## A hand-made item with one gain and one loss, so extra lines are the only new keys.
func _base_item() -> Item:
	return ItemBuilder.make_stat_item("Test", "", {
		"damage": {"flat": 1.0},
		"armor": {"flat": -1.0},
	})


func _count_lines(item: Item, gains: bool) -> int:
	var count := 0
	for stat_name in item.modifiers:
		var flat := float(item.modifiers[stat_name]["flat"])
		# A neutral stat is always a gain line, whichever sign it rolled.
		var is_gain: bool = flat > 0.0 or stat_name in Stats.NEUTRAL_STATS
		if is_gain == gains:
			count += 1
	return count


func test_config_block_has_one_value_per_rarity() -> void:
	var block := GameConfig.section("items.rarity")
	assert_bool(block.is_empty()).override_failure_message(
		"game_config.json has no items.rarity block").is_false()
	for key in Item.RARITY_DEFAULTS:
		assert_int((block[key] as Array).size()).override_failure_message(
			"items.rarity.%s needs one value per rarity" % key).is_equal(LEGENDARY + 1)


func test_every_tier_can_roll_and_common_leads() -> void:
	var counts := _counts(_factory(), 1)
	for tier in range(LEGENDARY + 1):
		assert_int(counts[tier]).override_failure_message("tier %d never rolled" % tier).is_greater(0)
	assert_int(counts.max()).is_equal(counts[BaseWeapon.Rarity.COMMON])


func test_later_stages_roll_higher_rarity_more_often() -> void:
	var first := _counts(_factory(), 1)
	var later := _counts(_factory(), 4)
	assert_int(later[LEGENDARY]).is_greater(first[LEGENDARY])
	assert_int(later[BaseWeapon.Rarity.COMMON]).is_less(first[BaseWeapon.Rarity.COMMON])


## Luck raises the odds of a rare or better and lowers common, without touching
## the weight formula's shape: common's own weight is the one weight it cannot
## move, so its share can only fall.
func test_luck_raises_the_odds_of_a_rare_or_better() -> void:
	var factory := _factory()
	var none := _counts_with_luck(factory, 1, 0.0)
	var lucky := _counts_with_luck(factory, 1, 1.0)
	assert_int(_counts_of_at_least_rare(lucky)).is_greater(_counts_of_at_least_rare(none))
	assert_int(lucky[BaseWeapon.Rarity.COMMON]).is_less(none[BaseWeapon.Rarity.COMMON])


## Luck and stage growth are the same dial, so `luck = stage_weight_growth` on
## stage 1 must roll exactly the odds stage 2 rolls at luck 0. This is what makes
## "+50% luck = one stage deeper" true rather than a description.
func test_luck_equals_one_stage_of_growth() -> void:
	var factory := _factory()
	var one_stage_deeper := _counts_with_luck(factory, 2, 0.0)
	var luck_as_growth := _counts_with_luck(factory, 1, factory.rarity_stage_growth)
	assert_array(luck_as_growth).is_equal(one_stage_deeper)


## The rule itself, independent of the RNG: tier `i`'s weight is multiplied by
## `1 + boost * i` and common is unchanged. Asserted on the weight helper so a
## rebalance of `weights` cannot make this stale.
func test_weight_rule_scales_each_tier_by_its_index() -> void:
	var boost := 0.5
	for tier in range(LEGENDARY + 1):
		var base := Item.rarity_value("weights", tier)
		assert_float(Item.rarity_weight(tier, boost)).is_equal_approx(base * (1.0 + boost * tier), 0.0001)
	assert_float(Item.rarity_weight(BaseWeapon.Rarity.COMMON, boost)).is_equal_approx(
		Item.rarity_value("weights", BaseWeapon.Rarity.COMMON), 0.0001)


## A negative luck push must still leave every tier able to roll, because a
## weight is clamped at 0 and never removed from the pool.
func test_negative_luck_still_allows_every_tier() -> void:
	var factory := _factory()
	var counts := _counts_with_luck(factory, 1, -5.0)
	for tier in range(LEGENDARY + 1):
		assert_int(counts[tier]).override_failure_message("tier %d never rolled at negative luck" % tier).is_greater(0)


## The tooltip prints the odds a luck item buys. It reads the same weight rule,
## so the printed number is the share the roll produces.
func test_tooltip_odds_match_the_roll_distribution() -> void:
	var factory := _factory()
	var luck := 1.0
	var counts := _counts_with_luck(factory, 1, luck)
	var observed := _counts_of_at_least_rare(counts) / float(BATCH)
	var predicted := Item.rarity_odds_at_least(BaseWeapon.Rarity.RARE, factory.rarity_boost(1, luck))
	# Sampled, so allow a few points of noise either side.
	assert_float(observed).is_between(predicted - 0.05, predicted + 0.05)


## The hint names the odds for the holder's live luck, not the stat-item payload:
## a player at +100% luck reads a bigger number than one at +10%.
func test_luck_hint_states_the_holders_live_odds() -> void:
	var stats := Stats.new()
	# `set_base_stat` emits through the event manager, so a bare Stats needs one.
	var bus := EventManager.new()
	stats.event_manager = bus
	stats.set_base_stat("luck", 1.0)
	var high := ItemTooltip.stat_hint("luck", stats)
	stats.set_base_stat("luck", 0.1)
	var low := ItemTooltip.stat_hint("luck", stats)
	assert_str(high).override_failure_message("the {luck_rare_odds} placeholder was not filled").not_contains("{luck_rare_odds}")
	assert_str(low).not_contains("{luck_rare_odds}")
	assert_str(high).is_not_equal(low)
	# No placeholder of any name may survive into the shown text.
	for placeholder in ["{luck_stage}", "{luck_one_stage}", "{luck_two_stages}", "{luck_rare_odds_deeper}"]:
		assert_str(high).override_failure_message("placeholder %s was not filled" % placeholder).not_contains(placeholder)
	# Built with the same formatter the hint uses, so a formatting change (one
	# decimal, snapping) does not fail a test that is about the odds.
	var odds := Item.rarity_odds_at_least(BaseWeapon.Rarity.RARE, Item.rarity_boost(1, 1.0))
	assert_str(high).contains(ItemTooltip.format_stat_value("luck", odds))
	# The stage equivalence is read from the config, not typed into the string.
	var growth := float(GameConfig.section("items.rarity").get("stage_weight_growth", 0.5))
	assert_str(high).contains(ItemTooltip.format_stat_value("luck", growth))
	# "One stage deeper" is the stage-2 odds, not a second description of stage 1.
	var deeper := Item.rarity_odds_at_least(BaseWeapon.Rarity.RARE, Item.rarity_boost(2, 1.0))
	assert_str(high).contains(ItemTooltip.format_stat_value("luck", deeper))
	stats.free()
	bus.free()


## The stage shown and its "one deeper" figure follow the stage the holder is on:
## the same luck on stage 4 reads like the stage-5 odds without it. Pinned through
## stage 1 vs stage 2 here, which is enough to prove the number tracks `stage`.
func test_luck_hint_odds_follow_the_holders_stage() -> void:
	var stats := Stats.new()
	var bus := EventManager.new()
	stats.event_manager = bus
	stats.set_base_stat("luck", 0.0)
	# No StageManager in a test tree, so both read stage 1 and the deeper figure
	# is stage 2. The assertion is that the two differ, i.e. the hint is not
	# printing one number twice.
	var hint := ItemTooltip.stat_hint("luck", stats)
	var stage_one := ItemTooltip.format_stat_value("luck", Item.rarity_odds_at_least(BaseWeapon.Rarity.RARE, Item.rarity_boost(1, 0.0)))
	var stage_two := ItemTooltip.format_stat_value("luck", Item.rarity_odds_at_least(BaseWeapon.Rarity.RARE, Item.rarity_boost(2, 0.0)))
	assert_str(hint).contains(stage_one)
	assert_str(hint).contains(stage_two)
	assert_str(stage_one).is_not_equal(stage_two)
	stats.free()
	bus.free()


func test_rarity_scales_gains_by_positive_and_losses_by_negative_multiplier() -> void:
	var factory := _factory()
	for tier in range(LEGENDARY + 1):
		var item := _base_item()
		factory.apply_rarity(item, tier as BaseWeapon.Rarity)
		assert_int(item.rarity).is_equal(tier)
		assert_float(float(item.modifiers["damage"]["flat"])).is_equal_approx(
			snappedf(Item.rarity_value("positive_multipliers", tier), 0.01), 0.001)
		assert_float(float(item.modifiers["armor"]["flat"])).is_equal_approx(
			snappedf(-Item.rarity_value("negative_multipliers", tier), 0.01), 0.001)
	# The design: a rarity's gain grows faster than its loss.
	assert_float(Item.rarity_value("positive_multipliers", LEGENDARY)).is_greater(
		Item.rarity_value("negative_multipliers", LEGENDARY))


func test_buff_payload_scales_with_rarity() -> void:
	var factory := _factory()
	var item := ItemBuilder.make_buff_item("Buff", "", "attack_speed", {"flat": 0.5}, load(BUFF_SCENE))
	factory.apply_rarity(item, LEGENDARY)
	var payload := ItemTooltip.peek_packed_modifiers(item.effect_scene[0])
	assert_float(float(payload["attack_speed"]["flat"])).is_equal_approx(
		snappedf(0.5 * Item.rarity_value("positive_multipliers", LEGENDARY), 0.01), 0.001)


func test_higher_rarity_adds_more_gain_lines_within_its_budget() -> void:
	var factory := _factory()
	var common_extras := 0
	var legendary_extras := 0
	for i in range(300):
		var common := _base_item()
		factory.apply_rarity(common, BaseWeapon.Rarity.COMMON)
		# `_base_item` ships one gain and one loss, so anything past those is an
		# extra row. Gains and the loss share one cap, read from the config so a
		# rebalance of the ladder does not make this stale.
		var common_extra := _count_lines(common, true) + _count_lines(common, false) - 2
		common_extras += common_extra
		var legendary := _base_item()
		factory.apply_rarity(legendary, LEGENDARY)
		var legendary_extra := _count_lines(legendary, true) + _count_lines(legendary, false) - 2
		legendary_extras += legendary_extra
		assert_int(common_extra).is_less_equal(int(Item.rarity_value("max_extra_lines", BaseWeapon.Rarity.COMMON)))
		assert_int(legendary_extra).is_less_equal(int(Item.rarity_value("max_extra_lines", LEGENDARY)))
	# Common's budget is 0, so it never gains a row; the legendary must add more.
	assert_int(common_extras).is_equal(0)
	assert_int(legendary_extras).is_greater(common_extras)


## The cap is the whole point of `max_extra_lines`: over many draws no tier may
## ever exceed it, and the top tier must actually reach it, or the budget would
## be a ceiling nothing uses.
func test_extra_rows_never_exceed_the_budget_and_the_top_tier_reaches_it() -> void:
	var factory := _factory()
	var legendary_reached := false
	for i in range(300):
		for tier in range(LEGENDARY + 1):
			var item := _base_item()
			factory.apply_rarity(item, tier as BaseWeapon.Rarity)
			var extra := _count_lines(item, true) + _count_lines(item, false) - 2
			assert_int(extra).override_failure_message(
				"tier %d exceeded its extra-row budget" % tier).is_less_equal(
					int(Item.rarity_value("max_extra_lines", tier)))
			if tier == LEGENDARY and extra == int(Item.rarity_value("max_extra_lines", tier)):
				legendary_reached = true
	assert_bool(legendary_reached).override_failure_message(
		"a legendary never filled its extra-row budget").is_true()


func test_generated_items_carry_a_rolled_rarity() -> void:
	var factory := _factory()
	var seen := {}
	for i in range(300):
		seen[factory.generate_random_item().rarity] = true
	assert_int(seen.size()).is_greater(1)


func test_price_scales_with_rarity() -> void:
	var analyzer := ItemPriceAnalyzer.new()
	var common := ItemBuilder.make_effect_item("Knock", "", load(KNOCKBACK_SCENE))
	var legendary := ItemBuilder.make_effect_item("Knock", "", load(KNOCKBACK_SCENE))
	legendary.rarity = LEGENDARY
	var common_price := analyzer.get_price(common)
	assert_int(analyzer.get_price(legendary)).is_equal(
		roundi(common_price * Item.rarity_value("positive_multipliers", LEGENDARY)))
	assert_int(analyzer.get_price(legendary)).is_greater(common_price)
	analyzer.free()


func test_shop_weapons_roll_rarity_without_touching_the_shared_resource() -> void:
	var factory := _factory()
	var seen := {}
	for i in range(300):
		var weapon := factory.get_random_weapon()
		seen[weapon.rarity] = true
		# The rolled copy must not be the cached resource, or one roll would
		# upgrade every later offer of that weapon.
		assert_bool(factory.weapon_resources.has(weapon)).is_false()
	assert_int(seen.size()).is_greater(1)
	for cached: BaseWeapon in factory.weapon_resources:
		assert_int(cached.rarity).is_equal(BaseWeapon.Rarity.COMMON)


func test_weapon_price_scales_with_rarity() -> void:
	var analyzer := ItemPriceAnalyzer.new()
	var factory := _factory()
	factory.get_random_weapon()
	var weapon: BaseWeapon = factory.weapon_resources[0]
	var epic := weapon.duplicate() as BaseWeapon
	epic.rarity = BaseWeapon.Rarity.EPIC
	assert_int(analyzer.get_price(epic)).is_equal(
		roundi(analyzer.get_price(weapon) * BaseWeapon.RARITY_DAMAGE_MULTIPLIERS[BaseWeapon.Rarity.EPIC]))
	analyzer.free()


func test_extra_gain_line_on_an_effect_item_renders_as_a_gain() -> void:
	var item := ItemBuilder.make_effect_item("Knock", "", load(KNOCKBACK_SCENE),
		{"damage": {"flat": 0.5}, "armor": {"flat": -1.0}})
	var tones := {}
	for row in ItemTooltip.card_rows(item):
		if row.kind == ItemCardRow.Kind.STAT:
			tones[row.stat_name] = row.tone
	assert_int(tones["damage"]).is_equal(ItemCardRow.Tone.POSITIVE)
	assert_int(tones["armor"]).is_equal(ItemCardRow.Tone.NEGATIVE)
	var lines := ItemTooltip.tooltip_lines(item)
	assert_that(lines).contains("damage flat: 0.5")
	assert_that(lines).contains("tradeoff: armor flat: -1.0")
