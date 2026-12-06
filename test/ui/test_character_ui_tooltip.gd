# The shared TooltipUi / CharacterUI / ShopMenu tooltip features.
class_name CharacterUiTooltipTest
extends GdUnitTestSuite

const CHARACTER_UI_SCENE := "res://src/ui/CharacterUI.tscn"
const SHOP_SCENE := "res://src/Scenes/menu/ShopMenu.tscn"
const PISTOL_WEAPON := "res://src/Resources/weapons/Pistol.tres"
const SHOTGUN_WEAPON := "res://src/Resources/weapons/Shotgun.tres"
const DEATH_AURA := "res://src/Resources/weapons/DeathAura.tres"
const THORNS_WEAPON := "res://src/Resources/weapons/Thorns.tres"
const SPINNING_SHURIKENS_MODIFIER := "res://src/Systems/Items/modifiers/SpinningShurikensModifier.tscn"
const PLUS_DAMAGE_ITEM := "res://src/Resources/items/PlusDamageItem.tres"
const BUFF_SCENE := "res://src/Systems/Items/Buffs/buff.tscn"
const DEBUFF_SCENE := "res://src/Systems/Items/Buffs/DebuffSource.tscn"
const EFFECT_SCENE := "res://src/Systems/Items/modifiers/ProjectileBounceModifier.tscn"
const TOOLTIP_SCENE := "res://src/ui/TooltipUi.tscn"
const DETAIL_SCENE := "res://src/ui/CharacterDetailPanel.tscn"
const SOLDIER := "res://src/Assets/character/soldier/Soldier.tres"
const SOLDIER_EYES := "res://src/Assets/character/soldier/soldier_eyes.png"


## The body line a STAT row renders as: its value, then its stat icon, then the
## stat name.
func _stat_line_bbcode(row: ItemCardRow) -> String:
    return "%s[img=%dx%d]%s[/img] %s" % [
        row.value, ItemDisplayPanel.STAT_ICON_PX, ItemDisplayPanel.STAT_ICON_PX,
        row.icon.resource_path, row.label]


## The stat row `PLUS_DAMAGE_ITEM` shows, read from the item so a rebalance of
## the `.tres` does not touch this suite.
func _plus_damage_text() -> String:
    var item: Item = load(PLUS_DAMAGE_ITEM)
    var row: ItemCardRow = ItemTooltip.card_rows(item)[1]
    return _stat_line_bbcode(row)


func _build_character() -> Character:
    var character := Character.new()
    character.name = " Character"
    var event_manager := EventManager.new()
    event_manager.name = "EventManager"
    character.add_child(event_manager)
    var stats := Stats.new()
    stats.name = "Stats"
    stats.event_manager = event_manager
    character.add_child(stats)
    var item_holder := ItemHolder.new()
    item_holder.name = "ItemHolder"
    character.add_child(item_holder)
    var weapon_holder := WeaponHolder.new()
    weapon_holder.name = "WeaponHolder"
    character.add_child(weapon_holder)
    return character


## A copy of `path` with numbers the test chooses, so these suites check the
## tooltip's labels and units and never pin a balance value from the `.tres`.
func _weapon_with(path: String, modifiers: Dictionary) -> BaseWeapon:
    var weapon: BaseWeapon = load(path).duplicate(true)
    weapon.base_damage = 7.0
    weapon.weapon_range = 1.5
    weapon.base_attack_speed = 0.75
    weapon.modifiers = modifiers
    # These suites check the base card's labels and units; traits have their own
    # suite (`test_weapon_rarity_traits.gd`), so the `.tres` trait data must not
    # add rows or lines here. The same goes for the scaling suffix on the Damage
    # row (`test_weapon_damage_scaling.gd`).
    weapon.rarity_modifiers = []
    weapon.scaling = {}
    return weapon


func test_weapon_tooltip_lines() -> void:
    var weapon := _weapon_with(PISTOL_WEAPON, {"pierce": {"amount": 2}, "knockback": {"strength": 0.5}})
    var lines: PackedStringArray = ItemTooltip.tooltip_lines(weapon)
    assert_that(lines).contains("name: " + weapon.name)
    assert_that(lines).contains("damage: " + str(weapon.rarity_damage()))
    assert_that(lines).contains("range: 1.5 m")
    assert_that(lines).contains("attack speed: 0.75")
    assert_that(lines).contains("pierce: 2")
    assert_that(lines).contains("knockback: 0.5 m/s")
    assert_that(lines).contains("description: " + weapon.description.strip_edges())
    assert_int(lines.size()).is_equal(7)


func test_explosive_shot_line_shows_the_fraction_of_the_hit() -> void:
    var weapon := _weapon_with(SHOTGUN_WEAPON, {"explosive_shot": {"fraction": 0.25}})
    assert_that(ItemTooltip.tooltip_lines(weapon)).contains("explosive shot: 25% of hit damage")


## The radius is a number the player can act on, so a declared one is printed in meters, and
## the holder's area stat scales it.
func test_explosive_shot_line_shows_the_blast_radius_scaled_by_the_area_stat() -> void:
    var weapon := _weapon_with(SHOTGUN_WEAPON, {"explosive_shot": {"fraction": 0.25, "radius": 0.4}})
    assert_that(ItemTooltip.tooltip_lines(weapon)).contains("explosive shot: 25% of hit damage, 0.4 m radius")

    var stats := Stats.new()
    stats.event_manager = EventManager.new()
    auto_free(stats.event_manager)
    auto_free(stats)
    stats.set_base_stat("area_size_multiplier", 2.0)
    weapon.stats = stats
    assert_that(ItemTooltip.tooltip_lines(weapon)).contains("explosive shot: 25% of hit damage, 0.4 (0.8) m radius")


func test_area_weapon_description_reaches_lines_and_card_rows() -> void:
    var aura: BaseWeapon = load(DEATH_AURA)
    var description := aura.description.strip_edges()
    assert_str(description).is_not_empty()
    assert_that(ItemTooltip.tooltip_lines(aura)).contains("description: " + description)
    var texts: Array[String] = []
    for row in ItemTooltip.weapon_card_rows(aura):
        texts.append(row.text)
    assert_that(texts).contains(description)


func test_weapon_card_rows_are_unsigned_and_label_first() -> void:
    # A weapon's base stats belong to the weapon, so they carry no "+" (a "+"
    # reads as a stat the player gains), and attack speed reads as a rate so it
    # cannot be mistaken for a multiplier.
    var weapon := _weapon_with(PISTOL_WEAPON, {"pierce": {"amount": 2}, "knockback": {"strength": 0.5}})
    var displays := _weapon_rows(weapon)
    assert_that(displays).contains("Damage: " + ItemTooltip.format_value(weapon.rarity_damage()))
    assert_that(displays).contains("Range: 1.5 m")
    assert_that(displays).contains("Attack Speed: 0.75 attack/sec")
    assert_that(displays).contains("Pierce: 2")
    assert_that(displays).contains("Knockback: 0.5 m/s")
    for line in displays:
        assert_bool(line.begins_with("+")).override_failure_message(
            "weapon row must not be signed: %s" % line).is_false()


func _weapon_rows(resource: Resource) -> Array[String]:
    var displays: Array[String] = []
    for row in ItemTooltip.weapon_card_rows(resource):
        var typed: ItemCardRow = row
        if typed.kind == ItemCardRow.Kind.WEAPON:
            displays.append(typed.to_display())
    return displays


func test_weapon_card_rows_include_subclass_details() -> void:
    # The pellet count lives on the subclass; the card must surface it without
    # `ItemTooltip` knowing what a shotgun is.
    var shotgun := _weapon_with(SHOTGUN_WEAPON, {})
    shotgun.pellet_count = 4
    assert_that(_weapon_rows(shotgun)).contains("Pellets: 4")


func test_weapon_card_shows_crit_numbers_with_the_holder_increase_in_brackets() -> void:
    # The weapon's own crit chance and multiplier, then what this holder gets, so
    # a crit increase can be judged against the weapon it would raise.
    var weapon := _weapon_with(PISTOL_WEAPON, {})
    weapon.crit_chance = 0.2
    weapon.crit_multiplier = 2.0
    var bus := EventManager.new()
    auto_free(bus)
    var holder := Stats.new()
    holder.event_manager = bus
    auto_free(holder)
    holder.add_modifier({"critical_chance_increase": {"flat": 0.5}})
    holder.add_modifier({"critical_multiplier_increase": {"flat": 0.5}})

    var displays: Array[String] = []
    for row in ItemTooltip.weapon_card_rows(weapon, holder):
        var typed: ItemCardRow = row
        if typed.kind == ItemCardRow.Kind.WEAPON:
            displays.append(typed.to_display())
    assert_that(displays).contains("Crit Chance: 20% (30%)")
    assert_that(displays).contains("Crit Damage: 2x (3x)")


## An item effect's crit reads like a weapon's: its own numbers, then the holder's in
## brackets. The expected text is derived from the effect's own numbers, not pinned.
func test_item_effect_crit_shows_its_own_numbers_with_the_holder_increase_in_brackets() -> void:
    var shurikens: Node = auto_free(load(SPINNING_SHURIKENS_MODIFIER).instantiate())
    var display := ItemTooltip.display_from_node(shurikens, "Spinning Shurikens")
    var chance: float = display["item_crit_chance"]
    var multiplier: float = display["item_crit_multiplier"]
    assert_float(chance).is_greater(0.0)
    var bus := EventManager.new()
    auto_free(bus)
    var holder := Stats.new()
    holder.event_manager = bus
    auto_free(holder)
    holder.add_modifier({"critical_chance_increase": {"flat": 0.5}})
    holder.add_modifier({"critical_multiplier_increase": {"flat": 0.5}})

    var text := ItemTooltip.effect_row(display, holder).text
    assert_str(text).contains("Crit Chance: %d%% (%d%%)" % [
        roundi(chance * 100.0), roundi(chance * 1.5 * 100.0)])
    assert_str(text).contains("Crit Damage: %sx (%sx)" % [
        ItemTooltip.format_value(snappedf(multiplier, 0.01)),
        ItemTooltip.format_value(snappedf(multiplier * 1.5, 0.01))])


func test_contact_weapon_hides_the_range_row() -> void:
    # Thorns damages whatever touches the holder's hitbox, so it has no reach.
    var thorns: BaseWeapon = load(THORNS_WEAPON)
    assert_bool(thorns.has_tooltip_range()).is_false()
    for line in _weapon_rows(thorns):
        assert_bool(line.begins_with("Range:")).override_failure_message(
            "a contact weapon must not show a Range row, got: %s" % line).is_false()


func test_base_weapon_default_detail_contract() -> void:
    var bare := BaseWeapon.new()
    assert_bool(bare.has_tooltip_range()).is_true()
    assert_array(bare.tooltip_details()).is_empty()


func test_stat_item_lines_show_gains_and_tradeoffs() -> void:
    var item: Item = ItemBuilder.make_stat_item(
        "Amulet of Power", "flavor", {"damage": {"flat": 5.0}, "movement_speed": {"flat": -2.0}})
    var lines: PackedStringArray = ItemTooltip.tooltip_lines(item)
    assert_that(lines).contains("name: Amulet of Power")
    assert_that(lines).contains("damage flat: 5.0")
    assert_that(lines).contains("movement_speed flat: -2.0")
    assert_int(lines.size()).is_equal(3)


func test_effect_item_lines_show_the_effect_and_its_tradeoff() -> void:
    var item: Item = ItemBuilder.make_effect_item(
        "Bounce", "flavor", load(EFFECT_SCENE), {"armor": {"flat": -0.1}})
    var lines: PackedStringArray = ItemTooltip.tooltip_lines(item)
    assert_that(lines).contains("name: Bounce")
    assert_that(lines).contains("tradeoff: armor flat: -0.1")
    assert_int(lines.size()).is_equal(3)
    var effect_lines := Array(lines).filter(func(line: String) -> bool:
        return line.begins_with("effect:") and "Projectile Bounce" in line)
    assert_int(effect_lines.size()).is_equal(1)


# --- characters in the shared ItemDisplayPanel ------------------------------

func test_character_icon_is_built_and_name_is_human_readable() -> void:
    var character: CharacterData = load(SOLDIER)

    # CharacterData has no `name` property, so the generic path used to fall
    # through to str(resource) and print the .tres path in the header.
    assert_str(ItemDisplayPanel.display_name(character)).is_equal("Soldier")
    assert_bool(ItemDisplayPanel.display_name(character).contains("res://")).is_false()

    # ...and the portrait is the same layered stack the in-world rig draws:
    # body first, then the face overlays - never one baked `_icon.png`.
    var icon := ItemDisplayPanel.make_icon(character)
    assert_that(icon).is_not_null()
    var textures := _find_textures(icon)
    assert_int(textures.size()).is_equal(CharacterSprites.layers(character).size())
    assert_that(_atlas(textures[0]).atlas).is_equal(character.body)
    assert_that(_atlas(textures[1]).atlas).is_equal(character.eyes)
    assert_that(_atlas(textures[2]).atlas).is_equal(character.mouth)
    # One shared crop keeps the face on the body while removing the empty
    # margins that made the portrait tiny in the plate.
    var region := _atlas(textures[0]).region
    assert_that(_atlas(textures[1]).region).is_equal(region)
    assert_that(_atlas(textures[2]).region).is_equal(region)
    icon.free()


func test_character_portrait_crops_the_canvas_margins() -> void:
    var character: CharacterData = load(SOLDIER)
    var icon := ItemDisplayPanel.make_icon(character, Vector2(88, 88))
    var textures := _find_textures(icon)
    var region := _atlas(textures[0]).region
    var body_size: Vector2 = character.body.get_size()
    # The body fills less than half of its canvas; the crop has to be smaller
    # than the canvas for the portrait to fill the plate.
    assert_float(region.size.x).is_less(body_size.x)
    assert_float(region.size.y).is_less(body_size.y)
    # A square crop, so the plate's aspect does not distort the art.
    assert_float(region.size.x).is_equal_approx(region.size.y, 0.01)
    icon.free()


func test_character_without_a_body_falls_back_to_the_shared_body() -> void:
    # A face with no body still draws: the shared potato body is underneath it.
    var face_only := CharacterData.new()
    face_only.eyes = load(SOLDIER_EYES)
    var layers := CharacterSprites.layers(face_only)
    assert_int(layers.size()).is_equal(2)
    assert_str(String(layers[0][0])).is_equal("body")
    assert_that(layers[0][1]).is_equal(load(CharacterSprites.DEFAULT_BODY))
    assert_str(String(layers[1][0])).is_equal("eyes")

    # Nothing assigned at all: still a body, never an empty plate.
    var bare := CharacterData.new()
    var placeholder := ItemDisplayPanel.make_icon(bare)
    var textures := _find_textures(placeholder)
    assert_int(textures.size()).is_equal(1)
    assert_that(_atlas(textures[0]).atlas).is_equal(load(CharacterSprites.DEFAULT_BODY))
    placeholder.free()


func test_character_tooltip_renders_the_header_and_rows() -> void:
    var tooltip_ui = load(TOOLTIP_SCENE).instantiate()
    add_child(tooltip_ui)
    var character: CharacterData = load(SOLDIER)

    tooltip_ui.show_for(character)

    assert_str(tooltip_ui.name_label.text).is_equal("Soldier")
    assert_bool(tooltip_ui.type_badge.visible).is_false()
    assert_int(tooltip_ui.icon_holder.get_child_count()).is_equal(1)
    # Colored rows, not the raw "base health: 120.0" flat text. Icon paths are
    # the one `res://` a body may carry; a `.tres` path would still mean the
    # panel fell back to the resource's string form.
    assert_bool(tooltip_ui.label.text.contains("Health")).is_true()
    assert_bool(tooltip_ui.label.text.contains(".tres")).is_false()
    assert_bool(tooltip_ui.label.text.contains("base health:")).is_false()

    tooltip_ui.free()


func test_tooltip_and_detail_panel_share_the_same_skeleton() -> void:
    var tooltip_ui = load(TOOLTIP_SCENE).instantiate()
    add_child(tooltip_ui)
    var detail = load(DETAIL_SCENE).instantiate()
    add_child(detail)

    for node in [tooltip_ui, detail]:
        for path in ["Margin/VBox/Header/IconPlate/IconHolder", "Margin/VBox/Header/NameBox/NameLabel",
                "Margin/VBox/InfoScroll/InfoLabel"]:
            assert_that(node.get_node_or_null(path)).is_not_null()

    # Both hug their content. A zero-height scroll area is why: the panels must
    # disable scrolling for the container to report the label's real height.
    assert_int(tooltip_ui.info_scroll.vertical_scroll_mode).is_equal(ScrollContainer.SCROLL_MODE_DISABLED)
    assert_int(detail.info_scroll.vertical_scroll_mode).is_equal(ScrollContainer.SCROLL_MODE_DISABLED)
    # autowrap at width 0 breaks every word onto its own line and explodes the
    # measured height, so the label needs a wrap-width floor.
    assert_float(detail.info_label.custom_minimum_size.x).is_greater(0.0)

    tooltip_ui.free()
    detail.free()


## Every TextureRect found under `node`, in tree order (the draw order).
func _find_textures(node: Node) -> Array[TextureRect]:
    var found: Array[TextureRect] = []
    if node is TextureRect:
        found.append(node)
    for child in node.get_children():
        found.append_array(_find_textures(child))
    return found


## The cropped drawing behind a portrait layer.
func _atlas(rect: TextureRect) -> AtlasTexture:
    return rect.texture as AtlasTexture


## First TextureRect found anywhere under `node`, or null.
func _find_texture(node: Node) -> TextureRect:
    if node is TextureRect:
        return node
    for child in node.get_children():
        var found := _find_texture(child)
        if found != null:
            return found
    return null


func test_every_modifier_effect_line_carries_its_own_stats_and_trigger() -> void:
    # One sweep over every effect scene instead of one test per modifier: the
    # line must be "effect: <Name> — <the modifier's own get_tooltip_stats()>",
    # followed by "(Triggers on <trigger>)" only when the modifier has a trigger.
    # The stats text comes from the modifier, so no balance number is pinned here.
    var scenes: Array[PackedScene] = ItemBuilder.load_scenes_from_dir("res://src/Systems/Items/modifiers")
    assert_int(scenes.size()).is_greater(0)
    for scene in scenes:
        var item: Item = ItemBuilder.make_effect_item("Test Item", "flavor", scene, {})
        var effect_lines: Array[String] = []
        for line in ItemTooltip.tooltip_lines(item):
            assert_bool(line.begins_with("effects:")).is_false()
            assert_bool("when triggered" in line).is_false()
            assert_bool("on on " in line).is_false()
            if line.begins_with("effect:"):
                effect_lines.append(line)
        assert_int(effect_lines.size()).override_failure_message(
            "%s must produce exactly one effect line" % scene.resource_path).is_equal(1)
        if effect_lines.size() != 1:
            continue
        var line := effect_lines[0]
        var head := line.trim_prefix("effect: ").strip_edges()
        assert_bool(head.is_empty() or head.begins_with("—")).override_failure_message(
            "%s has no effect name: %s" % [scene.resource_path, line]).is_false()
        var instance: Node = scene.instantiate()
        if instance.has_method("get_tooltip_stats"):
            assert_str(line).contains(instance.get_tooltip_stats())
        instance.free()
        var trigger := ItemTooltip.peek_packed_trigger(scene)
        if trigger.is_empty():
            assert_str(line).not_contains("(Triggers")
        else:
            assert_str(line).ends_with("(Triggers on %s)" % ItemTooltip.humanize_trigger(trigger))


func test_heal_on_event_tooltip_follows_configured_values() -> void:
    # The factory randomises the trigger and amount; the tooltip must show them.
    var inst: Node = load("res://src/Systems/Items/modifiers/HealOnEventModifier.tscn").instantiate()
    inst.set("trigger_event", "on_hit")
    inst.set("default_heal", 2)
    var configured: PackedScene = ItemBuilder.pack_instance(inst)
    inst.free()
    var item: Item = ItemBuilder.make_effect_item("Heal On Event Modifier", "flavor", configured, {})
    assert_that(ItemTooltip.tooltip_lines(item)).contains("effect: Heal On Event — Heals 2 HP (Triggers on hit)")


func test_stat_on_kill_tooltip_follows_configured_stat() -> void:
    # The factory randomises target_stat / add_amount; the tooltip must show them
    # formatted like every other stat - a readable name and a percent for a
    # multiplier stat - not the raw key and its raw delta.
    var cases := [
        {"stat": "area_size_multiplier", "amount": 0.09, "expected": "9% Area size multiplier"},
        {"stat": "health", "amount": 2.0, "expected": "2 Health"},
    ]
    for entry in cases:
        var inst: Node = load("res://src/Systems/Items/modifiers/StatOnKillModifier.tscn").instantiate()
        inst.set("target_stat", entry["stat"])
        inst.set("add_amount", entry["amount"])
        var chance_text := str(snappedf(float(inst.call("proc_chance")) * 100.0, 0.1))
        var configured: PackedScene = ItemBuilder.pack_instance(inst)
        inst.free()
        var item: Item = ItemBuilder.make_effect_item("Stat On Kill", "flavor", configured, {})
        assert_that(ItemTooltip.tooltip_lines(item)).contains(
            "effect: Stat On Kill — %s%% chance per kill to gain %s per stack (Triggers on kill)" % [chance_text, entry["expected"]])


## The effect row carries "Damage: base (final)" like a weapon card, derived from the
## holder's item_damage and damage stats, never from a literal.
func test_item_damage_effects_show_damage_number_like_weapons() -> void:
    var stats: Stats = auto_free(Stats.new())
    stats.stats["item_damage"] = 8.0
    stats.stats["damage"] = 1.5
    for path in ["res://src/Systems/Items/modifiers/SpinningShurikensModifier.tscn", "res://src/Systems/Items/modifiers/ReflectProjectilesModifier.tscn"]:
        var scene: PackedScene = load(path)
        var item: Item = ItemBuilder.make_effect_item("Test Item", "flavor", scene, {})
        var display: Dictionary = ItemTooltip.resolve_effect_display_for_item(item, 0)
        var fraction: float = display["item_damage_fraction"]
        assert_float(fraction).is_greater(0.0)
        var base: float = 8.0 * fraction
        var expected := "Damage: %s (%s)" % [ItemTooltip.format_value(snappedf(base, 0.01)), ItemTooltip.format_value(snappedf(base * 1.5, 0.01))]
        var text := ""
        for row in ItemTooltip.card_rows(item, stats):
            if (row as ItemCardRow).kind == ItemCardRow.Kind.EFFECT:
                text = (row as ItemCardRow).text
        assert_str(text).contains(expected)


func test_life_drain_tooltips_show_a_per_second_rate() -> void:
    # Rate is derived from the modifier's own tick size and interval, so the
    # text stays right when either is rebalanced.
    var flat: Node = load("res://src/Systems/Items/modifiers/FlatLifeDrainModifier.tscn").instantiate()
    var percent: Node = load("res://src/Systems/Items/modifiers/PercentLifeDrainModifier.tscn").instantiate()
    var flat_rate := ItemTooltip.format_value(snappedf(absf(flat.health_delta) / flat.interval, 0.01))
    var percent_rate := ItemTooltip.format_value(snappedf(absf(percent.health_delta_percent) / percent.interval * 100.0, 0.01))
    assert_str(flat.get_tooltip_stats()).is_equal("Loses %s health every second" % flat_rate)
    assert_str(percent.get_tooltip_stats()).is_equal("Loses %s%% HP every second" % percent_rate)
    flat.free()
    percent.free()


func test_stat_multiplier_tooltip() -> void:
    # No .tscn for this one: pack a script instance like the builder test does.
    var modifier = preload("res://src/Systems/Items/modifiers/stat_multiplier_modifier.gd").new()
    var packed: PackedScene = ItemBuilder.pack_instance(modifier)
    var item: Item = ItemBuilder.make_effect_item("Test Item", "flavor", packed, {})
    var lines: PackedStringArray = ItemTooltip.tooltip_lines(item)
    assert_that(lines).contains("effect: Stat Multiplier — %s (Triggers on item added)" % modifier.get_tooltip_stats())
    assert_str(modifier.get_tooltip_stats()).contains("from items")
    modifier.free()


func test_buff_item_tooltip_lines_via_builder() -> void:
    # Fully deterministic: buff payload + tradeoff live in known places.
    var item: Item = ItemBuilder.make_buff_item(
        "Haste Buff",
        "Grants a temporary attack speed buff",
        "attack_speed",
        {"flat": 0.1},
        load(BUFF_SCENE)
    )
    assert_object(item).is_not_null()
    assert_that(item.get_meta("type")).is_equal("buff")
    assert_int(item.effect_scene.size()).is_equal(1)

    var lines: PackedStringArray = ItemTooltip.tooltip_lines(item)
    assert_that(lines).contains("name: Haste Buff")
    assert_that(lines).contains("Grants a temporary attack speed buff (Triggers on hit)")
    assert_that(lines).contains("buff: attack_speed flat: 0.1")
    assert_int(lines.size()).is_equal(3)

    var buff: Buff = item.effect_scene[0].instantiate()
    assert_object(buff).is_not_null()
    assert_that(buff.modifiers).is_equal({"attack_speed": {"flat": 0.1}})
    buff.free()


func test_debuff_item_tooltip_lines_via_builder() -> void:
    # Fully deterministic: debuff payload with hardcoded values.
    var item: Item = ItemBuilder.make_debuff_item(
        "Rust Debuff",
        "Grants an armor debuff",
        "armor",
        {"flat": -10.0},
        load(DEBUFF_SCENE)
    )
    assert_object(item).is_not_null()
    assert_that(item.get_meta("type")).is_equal("debuff")
    assert_int(item.effect_scene.size()).is_equal(1)

    var lines: PackedStringArray = ItemTooltip.tooltip_lines(item)
    assert_that(lines).contains("name: Rust Debuff")
    assert_that(lines).contains("Grants an armor debuff (Triggers on after deal damage)")
    assert_that(lines).contains("debuff: armor flat: -10.0")
    assert_int(lines.size()).is_equal(3)

    var debuff: DebuffSource = item.effect_scene[0].instantiate()
    assert_object(debuff).is_not_null()
    assert_that(debuff.modifiers).is_equal({"armor": {"flat": -10.0}})
    debuff.free()


func test_humanize_trigger_strips_on_prefix() -> void:
    # "on_hit" must not render as "Triggers on on hit".
    assert_that(ItemTooltip.humanize_trigger("on_hit")).is_equal("hit")
    assert_that(ItemTooltip.humanize_trigger("on_crit")).is_equal("crit")
    assert_that(ItemTooltip.humanize_trigger("before_take_damage")).is_equal("before take damage")
    assert_that(ItemTooltip.humanize_trigger("after_deal_damage")).is_equal("after deal damage")


func test_effect_trigger_has_no_doubled_on() -> void:
    var scene: PackedScene = load(EFFECT_SCENE)
    var item: Item = ItemBuilder.make_effect_item("Bounce", "flavor", scene, {})
    var lines: PackedStringArray = ItemTooltip.tooltip_lines(item)
    for line in lines:
        assert_bool("on on " in line).is_false()


func test_stale_when_triggered_flavor_is_rewritten() -> void:
    # Old factory descriptions said "when triggered" without naming the event.
    # The tooltip must resolve the packed instance's actual trigger instead.
    var item: Item = ItemBuilder.make_buff_item(
        "Haste Buff",
        "Grants a temporary buff: increases attack_speed when triggered.",
        "attack_speed",
        {"flat": 0.1},
        load(BUFF_SCENE)
    )
    var lines: PackedStringArray = ItemTooltip.tooltip_lines(item)
    assert_that(lines).contains("Grants a temporary buff: increases attack_speed on hit.")
    for line in lines:
        assert_bool("when triggered" in line).is_false()

    var debuff_item: Item = ItemBuilder.make_debuff_item(
        "Rust Debuff",
        "Grants a debuff: decreases armor when triggered.",
        "armor",
        {"flat": -10.0},
        load(DEBUFF_SCENE)
    )
    var debuff_lines: PackedStringArray = ItemTooltip.tooltip_lines(debuff_item)
    assert_that(debuff_lines).contains("Grants a debuff: decreases armor on after deal damage.")
    for line in debuff_lines:
        assert_bool("when triggered" in line).is_false()


func test_character_ui_items_are_laid_out_as_a_grid_table() -> void:
    var character := _build_character()
    var prev_character: Character = GlobalGameState.current_character
    GlobalGameState.current_character = character

    var ui = load(CHARACTER_UI_SCENE).instantiate()
    var item_holder: ItemHolder = character.get_node("ItemHolder")
    var items: Array[Item] = [
        load("res://src/Resources/items/ArmorPlate.tres"),
        load("res://src/Resources/items/AttackSpeedItem.tres"),
        load("res://src/Resources/items/BootsOfSpeed.tres"),
        load("res://src/Resources/items/CritGlass.tres"),
        load("res://src/Resources/items/Knockback.tres"),
        load("res://src/Resources/items/PlusDamageItem.tres"),
        load("res://src/Resources/items/PoisonHit.tres"),
    ]
    for item in items:
        item_holder.add_item(item)
    add_child(ui)
    await get_tree().process_frame
    await get_tree().process_frame

    # Same widget as the weapons area: a GridContainer, so cells fill a row and
    # wrap onto the next one instead of being stacked in a single column.
    assert_that(ui.items_container is GridContainer).is_true()
    assert_int(ui.items_container.columns).is_equal(ui.weapons_container.columns)
    assert_int(ui.items_container.get_child_count()).is_equal(items.size())

    # Every cell is the character-select tile at this screen's denser scale, so
    # a long name truncates here instead of stretching the column.
    for index in items.size():
        var cell: Control = ui.items_container.get_child(index)
        assert_that(cell is IconCard).is_true()
        assert_vector(cell.custom_minimum_size).is_equal(IconCard.CARD_SIZE * IconCard.COMPACT_SCALE)
        assert_str((cell as IconCard).name_label.text).is_equal(
            ItemDisplayPanel.display_name(items[index]))
        assert_int((cell as IconCard).icon_holder.get_child_count()).is_equal(1)

    # 7 cells in 5 columns: the first five share a row, the rest start the next.
    var first_row_y: float = (ui.items_container.get_child(0) as Control).position.y
    assert_float((ui.items_container.get_child(4) as Control).position.y).is_equal(first_row_y)
    assert_bool((ui.items_container.get_child(5) as Control).position.y > first_row_y).is_true()

    # Fixed-size tiles: a row is as wide as its tiles, not stretched by the
    # widest name in it.
    var widest: float = 0.0
    for index in 5:
        widest = maxf(widest, (ui.items_container.get_child(index) as Control).size.x)
    assert_float(widest).is_equal(IconCard.CARD_SIZE.x * IconCard.COMPACT_SCALE)

    GlobalGameState.current_character = prev_character if is_instance_valid(prev_character) else null
    ui.free()
    character.free()


func test_character_ui_weapons_use_the_same_card_as_the_items() -> void:
    var character := _build_character()
    var prev_character: Character = GlobalGameState.current_character
    GlobalGameState.current_character = character

    var ui = load(CHARACTER_UI_SCENE).instantiate()
    var weapon_holder: WeaponHolder = character.get_node("WeaponHolder")
    var weapons: Array[BaseWeapon] = [
        load("res://src/Resources/weapons/Fist.tres"),
        load("res://src/Resources/weapons/Pistol.tres"),
        load("res://src/Resources/weapons/Shotgun.tres"),
        load("res://src/Resources/weapons/DeathAura.tres"),
        load("res://src/Resources/weapons/Fist.tres"),
        load("res://src/Resources/weapons/Thorns.tres"),
    ]
    for weapon in weapons:
        weapon_holder.weapons.append(weapon)
    add_child(ui)
    await get_tree().process_frame
    await get_tree().process_frame

    assert_int(ui.weapons_container.get_child_count()).is_equal(weapons.size())

    # Same tile as the Items grid and the character select grid, at this
    # screen's denser scale.
    for index in weapons.size():
        var card: Control = ui.weapons_container.get_child(index)
        assert_that(card is IconCard).is_true()
        assert_vector(card.custom_minimum_size).is_equal(IconCard.CARD_SIZE * IconCard.COMPACT_SCALE)
        assert_str((card as IconCard).name_label.text).is_equal(
            ItemDisplayPanel.display_name(weapons[index]))
        assert_int((card as IconCard).icon_holder.get_child_count()).is_equal(1)

    # 6 tiles in 5 columns wrap onto a second row.
    var first_row_y: float = (ui.weapons_container.get_child(0) as Control).position.y
    assert_float((ui.weapons_container.get_child(4) as Control).position.y).is_equal(first_row_y)
    assert_bool((ui.weapons_container.get_child(5) as Control).position.y > first_row_y).is_true()

    # Hovering a weapon tile shows its detail in the shared tooltip.
    var hovered: Control = ui.weapons_container.get_child(1)
    hovered.emit_signal("mouse_entered")
    assert_bool(ui.tooltip.visible).is_true()
    assert_str(ui.tooltip.name_label.text).contains("Pistol")
    hovered.emit_signal("mouse_exited")
    assert_bool(ui.tooltip.visible).is_false()

    GlobalGameState.current_character = prev_character if is_instance_valid(prev_character) else null
    ui.free()
    character.free()


func test_hover_shows_and_hides_tooltip() -> void:
    var character := _build_character()
    var prev_character: Character = GlobalGameState.current_character
    GlobalGameState.current_character = character

    var ui = load(CHARACTER_UI_SCENE).instantiate()
    var item: Item = load(PLUS_DAMAGE_ITEM)
    character.get_node("ItemHolder").add_item(item)
    add_child(ui)

    assert_bool(ui.tooltip.visible).is_false()

    var row: Control = ui.items_container.get_child(0)
    row.emit_signal("mouse_entered")
    assert_bool(ui.tooltip.visible).is_true()
    # The name lives in the tooltip header; the body carries the stat rows.
    assert_str(ui.tooltip.name_label.text).contains("Damage Amulet")
    assert_str(ui.tooltip.label.text).contains(_plus_damage_text())

    row.emit_signal("mouse_exited")
    assert_bool(ui.tooltip.visible).is_false()

    GlobalGameState.current_character = prev_character if is_instance_valid(prev_character) else null
    ui.free()
    character.free()


func test_tooltip_ui_bind_to_row() -> void:
    var tooltip_ui = load("res://src/ui/TooltipUi.tscn").instantiate()
    add_child(tooltip_ui)

    var item: Item = load(PLUS_DAMAGE_ITEM)
    var row: Control = HBoxContainer.new()
    row.add_child(Label.new())
    add_child(row)

    tooltip_ui.bind_to_row(row, item)
    assert_bool(tooltip_ui.visible).is_false()

    row.emit_signal("mouse_entered")
    assert_bool(tooltip_ui.visible).is_true()
    assert_str(tooltip_ui.name_label.text).contains("Damage Amulet")
    assert_str(tooltip_ui.label.text).contains(_plus_damage_text())

    row.emit_signal("mouse_exited")
    assert_bool(tooltip_ui.visible).is_false()

    row.free()
    tooltip_ui.free()


func test_shop_menu_character_info_tooltips() -> void:
    var character := _build_character()
    var item: Item = load(PLUS_DAMAGE_ITEM)
    var weapon: BaseWeapon = load(PISTOL_WEAPON)
    character.get_node("ItemHolder").add_item(item)
    character.get_node("WeaponHolder").weapons.append(weapon)

    var shop = load(SHOP_SCENE).instantiate()
    add_child(shop)
    shop.character = character
    shop._update_character_info()

    # Items
    assert_int(shop.collected_items_container.get_child_count()).is_equal(1)
    var item_row: Control = shop.collected_items_container.get_child(0)
    item_row.emit_signal("mouse_entered")
    assert_bool(shop.tooltip.visible).is_true()
    assert_str(shop.tooltip.name_label.text).contains("Damage Amulet")
    assert_str(shop.tooltip.label.text).contains(_plus_damage_text())
    item_row.emit_signal("mouse_exited")
    assert_bool(shop.tooltip.visible).is_false()

    # Weapons
    assert_int(shop.weapons_container.get_child_count()).is_equal(1)
    var weapon_row: Control = shop.weapons_container.get_child(0)
    weapon_row.emit_signal("mouse_entered")
    assert_bool(shop.tooltip.visible).is_true()
    assert_str(shop.tooltip.name_label.text).contains("Pistol")
    # Weapon stats are label-first and unsigned in the card/tooltip body.
    assert_str(shop.tooltip.label.text).contains("Range: ")
    assert_str(shop.tooltip.label.text).contains(" attack/sec")
    weapon_row.emit_signal("mouse_exited")
    assert_bool(shop.tooltip.visible).is_false()

    shop.free()
    character.free()


func test_every_stat_hint_is_filled_in() -> void:
    for stat_name in ItemTooltip.STAT_HINTS:
        assert_str(ItemTooltip.stat_hint(stat_name)).override_failure_message(
            "stat '%s' has an empty hint" % stat_name).is_not_empty()


func test_armor_hint_examples_match_the_damage_formula() -> void:
    # The hint text is written by hand; its worked examples must agree with
    # `Damage.armor_multiplier`, or a rebalance of armor leaves the hint lying.
    var hint: String = ItemTooltip.stat_hint("armor")
    var one := roundi((1.0 - Damage.armor_multiplier(1.0)) * 100.0)
    var ten := roundi((1.0 - Damage.armor_multiplier(10.0)) * 100.0)
    assert_that(hint).contains("1 armor blocks about %d%%" % one)
    assert_that(hint).contains("10 armor blocks %d%%" % ten)


func test_tooltip_ui_bind_to_row_text() -> void:
    var tooltip_ui = load("res://src/ui/TooltipUi.tscn").instantiate()
    add_child(tooltip_ui)

    var row: Control = HBoxContainer.new()
    row.add_child(Label.new())
    add_child(row)

    tooltip_ui.bind_to_row_text(row, "some hint")
    assert_bool(tooltip_ui.visible).is_false()

    row.emit_signal("mouse_entered")
    assert_bool(tooltip_ui.visible).is_true()
    assert_str(tooltip_ui.label.text).contains("some hint")

    row.emit_signal("mouse_exited")
    assert_bool(tooltip_ui.visible).is_false()

    row.free()
    tooltip_ui.free()


func test_tooltip_body_hugs_its_content() -> void:
    # A ScrollContainer reports zero minimum height on a scrolling axis, which
    # would collapse a self-sizing tooltip. Disabling scroll and giving the
    # label a definite wrap width is what keeps the body visible.
    var tooltip_ui = load("res://src/ui/TooltipUi.tscn").instantiate()
    add_child(tooltip_ui)
    tooltip_ui.show_for(load(PLUS_DAMAGE_ITEM))

    assert_int(tooltip_ui.info_scroll.vertical_scroll_mode).is_equal(ScrollContainer.SCROLL_MODE_DISABLED)
    assert_int(tooltip_ui.info_scroll.horizontal_scroll_mode).is_equal(ScrollContainer.SCROLL_MODE_DISABLED)
    # A zero width would make autowrap break every word onto its own line,
    # inflating the measured height.
    assert_float(tooltip_ui.info_label.custom_minimum_size.x).is_greater(0.0)
    # The scroll area and the panel must both report a real height, otherwise
    # the body collapses to nothing and nothing is drawn.
    assert_float(tooltip_ui.info_scroll.get_minimum_size().y).is_greater(0.0)
    assert_float(tooltip_ui.get_combined_minimum_size().y).is_greater(0.0)

    tooltip_ui.free()


func test_tooltip_hides_header_chrome_for_text_hints() -> void:
    var tooltip_ui = load("res://src/ui/TooltipUi.tscn").instantiate()
    add_child(tooltip_ui)

    tooltip_ui.show_for(load(PLUS_DAMAGE_ITEM))
    assert_bool(tooltip_ui.icon_plate.visible).is_true()
    assert_bool(tooltip_ui.separator.visible).is_true()

    # No icon given: the plate is collapsed instead of leaving an empty strip
    # above the text.
    tooltip_ui.show_text("just a hint")
    assert_bool(tooltip_ui.icon_plate.visible).is_false()
    assert_bool(tooltip_ui.separator.visible).is_false()
    assert_str(tooltip_ui.name_label.text).is_empty()

    # Going back to a resource restores the header.
    tooltip_ui.show_for(load(PLUS_DAMAGE_ITEM))
    assert_bool(tooltip_ui.icon_plate.visible).is_true()
    assert_bool(tooltip_ui.separator.visible).is_true()

    tooltip_ui.free()


# --- shared ItemDisplayPanel ------------------------------------------------

func test_tooltip_and_card_share_the_same_base() -> void:
    # Both are the same widget at two scales, so the shared rendering lives in
    # one place instead of being copy-pasted.
    var tooltip_ui = load("res://src/ui/TooltipUi.tscn").instantiate()
    add_child(tooltip_ui)
    var card = load("res://src/Scenes/menu/ShopItemCard.tscn").instantiate()
    add_child(card)

    assert_that(tooltip_ui is ItemDisplayPanel).is_true()
    assert_that(card is ItemDisplayPanel).is_true()
    assert_that(card is TooltipUi).is_false()

    # Same node skeleton, so the header/body slots resolve identically.
    for panel in [tooltip_ui, card]:
        assert_that(panel.get_node("Margin/VBox/Header/IconPlate/IconHolder")).is_not_null()
        assert_that(panel.get_node("Margin/VBox/InfoScroll/InfoLabel")).is_not_null()
        assert_that(panel.name_label).is_same(panel.get_node("Margin/VBox/Header/NameBox/NameLabel"))

    tooltip_ui.free()
    card.free()


func test_tooltip_is_smaller_than_card() -> void:
    var tooltip_ui = load("res://src/ui/TooltipUi.tscn").instantiate()
    add_child(tooltip_ui)
    var card = load("res://src/Scenes/menu/ShopItemCard.tscn").instantiate()
    add_child(card)

    assert_bool(tooltip_ui.custom_minimum_size.x < card.custom_minimum_size.x).is_true()
    var tip_icon: Vector2 = tooltip_ui.get_node("Margin/VBox/Header/IconPlate").custom_minimum_size
    var card_icon: Vector2 = card.get_node("Margin/VBox/Header/IconPlate").custom_minimum_size
    assert_bool(tip_icon.x < card_icon.x).is_true()

    # Body text is set at a smaller font size too.
    assert_int(tooltip_ui.info_label.get_theme_font_size("normal_font_size")).is_less(
        card.info_label.get_theme_font_size("normal_font_size"))

    tooltip_ui.free()
    card.free()


func test_tooltip_renders_item_with_header_and_toned_body() -> void:
    var tooltip_ui = load("res://src/ui/TooltipUi.tscn").instantiate()
    add_child(tooltip_ui)

    var item: Item = load("res://src/Resources/items/ProjSlow.tres")
    tooltip_ui.show_for(item)

    # Name in the header, raw id humanized; stat rows in the body, each with its
    # own icon after the number.
    assert_str(tooltip_ui.name_label.text).is_equal("Proj Slow")
    assert_bool(tooltip_ui.is_weapon).is_false()
    var stat_row: ItemCardRow = ItemTooltip.card_rows(item)[1]
    assert_str(tooltip_ui.label.text).contains(_stat_line_bbcode(stat_row))
    assert_str(tooltip_ui.label.text).contains(ItemDisplayPanel.COLOR_NEGATIVE.to_html(false))
    # Negative stat, so no name line repeated in the body.
    assert_bool(tooltip_ui.label.text.contains("Proj Slow")).is_false()

    tooltip_ui.free()


func test_tooltip_marks_weapons_with_badge() -> void:
    var tooltip_ui = load("res://src/ui/TooltipUi.tscn").instantiate()
    add_child(tooltip_ui)

    var weapon: BaseWeapon = load(PISTOL_WEAPON)
    tooltip_ui.show_for(weapon)

    assert_bool(tooltip_ui.is_weapon).is_true()
    assert_bool(tooltip_ui.type_badge.visible).is_true()
    assert_str(tooltip_ui.name_label.text).is_equal("Pistol")

    tooltip_ui.free()


func test_tooltip_icon_is_replaced_not_stacked() -> void:
    var tooltip_ui = load("res://src/ui/TooltipUi.tscn").instantiate()
    add_child(tooltip_ui)
    tooltip_ui.show_for(load(PLUS_DAMAGE_ITEM))
    assert_int(tooltip_ui.icon_holder.get_child_count()).is_equal(1)

    # Zero, not one: the old icon is detached immediately rather than left in
    # the tree until the end of the frame.
    tooltip_ui.show_text("just a hint")
    assert_int(tooltip_ui.icon_holder.get_child_count()).is_equal(0)
    assert_str(tooltip_ui.name_label.text).is_empty()
    assert_bool(tooltip_ui.type_badge.visible).is_false()
    assert_str(tooltip_ui.label.text).contains("just a hint")

    # A second hint must not stack a second icon on the first.
    tooltip_ui.show_text("another hint", Stats.get_stat_icon("damage"))
    assert_int(tooltip_ui.icon_holder.get_child_count()).is_equal(1)

    tooltip_ui.free()


func test_tooltip_text_hint_shows_stat_icon() -> void:
    var tooltip_ui = load("res://src/ui/TooltipUi.tscn").instantiate()
    add_child(tooltip_ui)

    # A stat hint passes its own icon, so the plate is filled instead of leaving
    # an empty strip above the text.
    var icon: Texture2D = Stats.get_stat_icon("health")
    assert_object(icon).is_not_null()
    tooltip_ui.show_text(ItemTooltip.stat_hint("health"), icon)

    assert_bool(tooltip_ui.icon_plate.visible).is_true()
    assert_int(tooltip_ui.icon_holder.get_child_count()).is_equal(1)
    var icon_rect: TextureRect = _find_texture_rect(tooltip_ui.icon_holder)
    assert_object(icon_rect).is_not_null()
    assert_object(icon_rect.texture).is_same(icon)
    # Sized to the tooltip plate, not the card's 48px item icon.
    assert_vector(icon_rect.get_parent().custom_minimum_size).is_equal(TooltipUi.HINT_ICON_SIZE)
    # Still a plain hint: no name, no badge, prose body.
    assert_str(tooltip_ui.name_label.text).is_empty()
    assert_bool(tooltip_ui.type_badge.visible).is_false()
    assert_bool(tooltip_ui.separator.visible).is_false()
    assert_str(tooltip_ui.label.text).contains(ItemTooltip.stat_hint("health"))

    tooltip_ui.free()


func _find_texture_rect(node: Node) -> TextureRect:
    if node is TextureRect:
        return node
    for child in node.get_children():
        var found: TextureRect = _find_texture_rect(child)
        if found != null:
            return found
    return null


func test_item_display_panel_build_bbcode_skips_name_and_colors_tones() -> void:
    var item: Item = load(PLUS_DAMAGE_ITEM)
    var rows: Array = ItemTooltip.card_rows(item)
    var bbcode := ItemDisplayPanel.build_bbcode(rows, item)

    # The name row is dropped because it lives in the header.
    assert_bool(bbcode.contains("Damage Amulet")).is_false()
    assert_str(bbcode).contains(_plus_damage_text())
    assert_str(bbcode).contains(ItemDisplayPanel.COLOR_POSITIVE.to_html(false))


func test_stat_line_puts_its_stat_icon_between_the_value_and_the_name() -> void:
    var item: Item = load(PLUS_DAMAGE_ITEM)
    var rows: Array = ItemTooltip.card_rows(item)
    var stat_row: ItemCardRow = rows[1]
    var bbcode := ItemDisplayPanel.build_bbcode(rows, item)

    assert_str(bbcode).contains(_stat_line_bbcode(stat_row))
    # Value first, then the icon, then the stat name.
    var value_at := bbcode.find(stat_row.value)
    var icon_at := bbcode.find("[img=")
    var name_at := bbcode.find(stat_row.label, icon_at)
    assert_int(icon_at).is_greater(value_at)
    assert_int(name_at).is_greater(icon_at)
    # The stat's own art, not the fallback icon.
    assert_str(bbcode).contains(stat_row.icon.resource_path)

    # A row with no icon still renders its plain label/value text. No scaling,
    # so the Damage row has no BBCode value either.
    var weapon := _weapon_with(PISTOL_WEAPON, {})
    var weapon_rows: Array = ItemTooltip.weapon_card_rows(weapon)
    var weapon_row: ItemCardRow = weapon_rows[1]
    assert_str(ItemDisplayPanel.build_bbcode(weapon_rows, weapon)).contains(weapon_row.to_display())


func test_item_display_panel_falls_back_to_plain_lines() -> void:
    # CharacterData has no card_rows(), so the body must still render.
    var character: CharacterData = CharacterData.new()
    character.display_name = "Brawler"
    var bbcode := ItemDisplayPanel.build_bbcode(ItemTooltip.card_rows(character), character)
    assert_str(bbcode).contains("name: Brawler")


func test_item_display_panel_make_icon_handles_item_and_weapon() -> void:
    var item_icon := ItemDisplayPanel.make_icon(load(PLUS_DAMAGE_ITEM))
    assert_that(item_icon).is_not_null()

    # A weapon with no sprite must fall back to the default, not crash.
    var bare := BaseWeapon.new()
    bare.name = "Bare"
    var weapon_icon := ItemDisplayPanel.make_icon(bare)
    assert_that(weapon_icon).is_not_null()

    # Unknown resource kinds return an empty holder rather than null.
    var other_icon := ItemDisplayPanel.make_icon(CharacterData.new())
    assert_that(other_icon).is_not_null()

    item_icon.free()
    weapon_icon.free()
    other_icon.free()


func test_character_ui_stat_rows_have_tooltips() -> void:
    var character := _build_character()
    var prev_character: Character = GlobalGameState.current_character
    GlobalGameState.current_character = character

    var ui = load(CHARACTER_UI_SCENE).instantiate()
    add_child(ui)

    assert_int(ui.stats_container.get_child_count()).is_greater(0)
    var row: Control = ui.stats_container.get_child(0)
    # The row and the tooltip show the same stat icon, so hovering never leaves
    # an empty strip above the hint.
    var stat_name: String = str((row.get_child(1) as Label).name).replace("value_", "")
    var expected: Texture2D = Stats.get_stat_icon(stat_name)
    assert_object((row.get_child(0) as TextureRect).texture).is_same(expected)

    row.emit_signal("mouse_entered")
    assert_bool(ui.tooltip.visible).is_true()
    assert_bool(ui.tooltip.label.text.is_empty()).is_false()
    assert_bool(ui.tooltip.icon_plate.visible).is_true()
    var icon_rect: TextureRect = _find_texture_rect(ui.tooltip.icon_holder)
    assert_object(icon_rect).is_not_null()
    assert_object(icon_rect.texture).is_same(expected)
    row.emit_signal("mouse_exited")
    assert_bool(ui.tooltip.visible).is_false()

    GlobalGameState.current_character = prev_character if is_instance_valid(prev_character) else null
    ui.free()
    character.free()


func test_shop_menu_stat_rows_have_tooltips() -> void:
    var character := _build_character()

    var shop = load(SHOP_SCENE).instantiate()
    add_child(shop)
    shop.character = character
    shop._update_stats()

    assert_int(shop.stats_container.get_child_count()).is_greater(0)
    var row: Control = shop.stats_container.get_child(0)
    var stat_name: String = str((row.get_child(1) as Label).name).replace("value_", "")
    var expected: Texture2D = Stats.get_stat_icon(stat_name)
    row.emit_signal("mouse_entered")
    assert_bool(shop.tooltip.visible).is_true()
    assert_bool(shop.tooltip.label.text.is_empty()).is_false()
    assert_bool(shop.tooltip.icon_plate.visible).is_true()
    var icon_rect: TextureRect = _find_texture_rect(shop.tooltip.icon_holder)
    assert_object(icon_rect).is_not_null()
    assert_object(icon_rect.texture).is_same(expected)
    row.emit_signal("mouse_exited")
    assert_bool(shop.tooltip.visible).is_false()

    shop.free()
    character.free()


func test_freeing_character_clears_global() -> void:
    # Regression: Character._ready publishes itself to GlobalGameState.current_character.
    # It must retract that reference on free, otherwise the autoload dangles to a freed
    # instance and the restore below raises "Invalid assignment ... 'previously freed'"
    # (see test_hover_shows_and_hides_tooltip failing in full-suite runs).
    var character = load("res://src/Systems/Character.tscn").instantiate()
    add_child(character)
    assert_that(GlobalGameState.current_character).is_same(character)

    character.free()
    # Re-assigning the stale autoload value is exactly what breaks in batch runs.
    # With a live (mismatched) value this would corrupt the global, so assert null:
    GlobalGameState.current_character = GlobalGameState.current_character
    assert_that(GlobalGameState.current_character).is_null()


## The effect line a modifier should render, built from its own `get_tooltip_stats()`
## so the test pins the line's shape rather than a copy of its wording and numbers.