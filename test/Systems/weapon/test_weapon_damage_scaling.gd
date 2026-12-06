extends GdUnitTestSuite
## `BaseWeapon.scaling`: each weapon adds `ratio x stat` of the flat stats it
## names to its damage, and nothing from any other. The tests set their own
## ratios on a duplicated weapon, so a rebalance of the `.tres` never breaks them.

const PISTOL := "res://src/Resources/weapons/Pistol.tres"


func _make_stats() -> Stats:
	var event_manager := EventManager.new()
	var stats := Stats.new()
	stats.event_manager = event_manager
	stats.add_child(event_manager)
	return auto_free(stats)


func _weapon_scaling(scaling: Dictionary) -> BaseWeapon:
	var weapon: BaseWeapon = load(PISTOL).duplicate()
	weapon.scaling = scaling
	return weapon


func test_damage_rises_by_ratio_times_the_scaling_stat() -> void:
	var stats := _make_stats()
	stats.set_base_stat("damage", 1.5)
	for ratio in [0.35, 0.7]:
		var weapon := _weapon_scaling({"ranged_damage": ratio})
		var unbuilt := weapon.damage_with(stats)
		stats.set_base_stat("ranged_damage", 4.0)
		assert_float(weapon.damage_with(stats) - unbuilt).is_equal_approx(ratio * 4.0 * 1.5, 0.0001)
		stats.set_base_stat("ranged_damage", 0.0)


func test_doubling_the_ratio_doubles_the_gain() -> void:
	var stats := _make_stats()
	var low := _weapon_scaling({"melee_damage": 0.4})
	var high := _weapon_scaling({"melee_damage": 0.8})
	var low_base := low.damage_with(stats)
	var high_base := high.damage_with(stats)
	stats.set_base_stat("melee_damage", 3.0)
	assert_float(high.damage_with(stats) - high_base).is_equal_approx(2.0 * (low.damage_with(stats) - low_base), 0.0001)


func test_a_weapon_ignores_damage_types_it_does_not_scale_from() -> void:
	var stats := _make_stats()
	var weapon := _weapon_scaling({"melee_damage": 1.0})
	var unbuilt := weapon.damage_with(stats)
	for stat_name in ["ranged_damage", "area_damage"]:
		stats.set_base_stat(stat_name, 5.0)
	assert_float(weapon.damage_with(stats)).is_equal(unbuilt)


func test_scaling_entries_add_up_and_a_plain_stat_counts_from_its_default() -> void:
	# Armor's default is 0 and area size's is 1.0: both read only the part above
	# the default, so an unbuilt character gains nothing from either.
	var stats := _make_stats()
	var weapon := _weapon_scaling({"melee_damage": 0.5, "armor": 0.5, "area_size_multiplier": 2.0})
	var unbuilt := weapon.damage_with(stats)
	assert_float(unbuilt).is_equal(weapon.rarity_damage())
	stats.set_base_stat("melee_damage", 2.0)
	stats.set_base_stat("armor", 6.0)
	stats.set_base_stat("area_size_multiplier", 1.25)
	var expected_gain := 0.5 * 2.0 + 0.5 * 6.0 + 2.0 * 0.25
	assert_float(weapon.damage_with(stats) - unbuilt).is_equal_approx(expected_gain, 0.0001)


func test_a_curse_below_zero_never_makes_a_hit_heal() -> void:
	var stats := _make_stats()
	var weapon := _weapon_scaling({"ranged_damage": 1.0})
	stats.set_base_stat("ranged_damage", -1000.0)
	assert_float(weapon.damage_with(stats)).is_equal(0.0)


func test_the_damage_row_names_every_scaling_stat_after_the_numbers() -> void:
	# "5 (5.5) (+50% Melee Damage +50% Armor)": the player's damage first, then
	# what it grows from. Shown before the player owns any of it, so it tells
	# them which stat to buy for this weapon.
	var stats := _make_stats()
	var weapon := _weapon_scaling({"melee_damage": 0.5, "armor": 0.35})
	stats.set_base_stat("melee_damage", 4.0)
	var numbers := "%s (%s)" % [
		ItemTooltip.format_value(snappedf(weapon.rarity_damage(), 0.01)),
		ItemTooltip.format_value(snappedf(weapon.damage_with(stats), 0.01)),
	]
	assert_array(_rows(weapon, stats, "Damage")).contains_exactly([
		"%s (+%s Melee Damage +%s Armor)" % [numbers, _percent(50.0), _percent(35.0)]])
	assert_array(_rows(weapon, stats, "Scales")).is_empty()


func test_a_weapon_without_scaling_shows_only_its_damage_numbers() -> void:
	var weapon := _weapon_scaling({})
	var base := ItemTooltip.format_value(snappedf(weapon.rarity_damage(), 0.01))
	assert_array(_rows(weapon, _make_stats(), "Damage")).contains_exactly([base])


func test_the_damage_row_puts_the_scaling_stat_icon_between_percentage_and_name() -> void:
	# The card renders "+40%[icon] Ranged Damage". `value` stays plain because the
	# gamepedia draws it in a Label, which would print the BBCode tags as text.
	var stats := _make_stats()
	var weapon := _weapon_scaling({"ranged_damage": 0.4, "armor": 0.35})
	var row := _row(weapon, stats, "Damage")
	var bbcode := ItemDisplayPanel.build_bbcode([row])
	for stat_name in weapon.scaling:
		var icon: Texture2D = Stats.get_stat_icon(str(stat_name))
		var percentage := "+" + _percent(float(weapon.scaling[stat_name]) * 100.0)
		assert_str(bbcode).contains("%s[img=%dx%d]%s[/img] %s" % [
			percentage, ItemDisplayPanel.STAT_ICON_PX, ItemDisplayPanel.STAT_ICON_PX,
			icon.resource_path, ItemTooltip.humanize_effect_name(str(stat_name))])
	assert_str(row.value).not_contains("[img=")


func _percent(points: float) -> String:
	return ItemTooltip.format_value(snappedf(points, 0.1)) + "%"


func _row(weapon: BaseWeapon, stats: Stats, label: String) -> ItemCardRow:
	for row in ItemTooltip.weapon_card_rows(weapon, stats):
		var typed: ItemCardRow = row
		if typed.kind == ItemCardRow.Kind.WEAPON and typed.label == label:
			return typed
	return null


func _rows(weapon: BaseWeapon, stats: Stats, label: String) -> Array:
	var values: Array = []
	for row in ItemTooltip.weapon_card_rows(weapon, stats):
		var typed: ItemCardRow = row
		if typed.kind == ItemCardRow.Kind.WEAPON and typed.label == label:
			values.append(typed.value)
	return values
