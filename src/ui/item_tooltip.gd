extends RefCounted
class_name ItemTooltip

## Static builder of tooltip key-value lines for Item, BaseWeapon and
## CharacterData resources. CharacterData delegates to CharacterTooltip.
## Clarity rules (docs/plans/item-tooltip-clarity.md):
## - Weapons: name/damage/range/attack speed, plus one line per built-in effect
##   declared in BaseWeapon.modifiers (pierce/knockback/poison).
## - Stat items: name + modifier lines only, ignore description.
## - Effect items: name + single `effect:` line (modifier-owned text) + `tradeoff:` lines.
## - Buff/debuff: name + clean flavor? + `buff:`/`debuff:` payload + `tradeoff:` lines.

static var _effect_display_cache: Dictionary = {}

## Plain-text hints explaining what each stat does, shown in the Stats list tooltips.
## Multi-line strings render as separate lines inside the tooltip card.
## Stats stored as a fraction (0.08) but shown as a percent on every row.
const PERCENT_STATS: Array[String] = ["shop_discount", "life_leach", "coin_gain", "interest_rate", "resale_value", "enemy_spawn_rate", "critical_chance_increase", "critical_multiplier_increase", "luck"]

## Stats already stored in percent points (10 = 10%), so only the sign is added.
const POINT_PERCENT_STATS: Array[String] = ["percent_regen_per_second"]

## Stats stored as a multiplier around 1.0 (1.15 = +15%). Shown as the bonus over 1.
const MULTIPLIER_STATS: Array[String] = [
    "damage", "attack_speed",
    "area_size_multiplier", "projectile_speed_multiplier", "attack_range_multiplier",
]


## A stat's current value as the UI shows it: a multiplier becomes its percent
## bonus (1.15 -> "15%", 0.5 -> "-50%"), everything else keeps two decimals.
static func format_stat_value(stat_name: String, value: float) -> String:
    if stat_name in MULTIPLIER_STATS:
        return _percent_text((value - 1.0) * 100.0)
    if stat_name in PERCENT_STATS:
        return _percent_text(value * 100.0)
    if stat_name in POINT_PERCENT_STATS:
        return _percent_text(value)
    return "%.2f" % value


## A flat change to a stat, as opposed to `format_stat_value`'s absolute value:
## a multiplier/fraction stat delta reads as a percent (+0.09 on
## `area_size_multiplier` is "9%"), everything else stays a plain number.
static func format_stat_delta(stat_name: String, value: float) -> String:
    if stat_name in POINT_PERCENT_STATS:
        return _percent_text(value)
    if stat_name in PERCENT_STATS or stat_name in MULTIPLIER_STATS:
        return _percent_text(value * 100.0)
    return format_value(value)


## Fills a stat-list row: "Name: value", red while the shown value is negative.
static func show_stat_row(label: Label, display_name: String, stat_name: String, value: float) -> void:
    var shown := format_stat_value(stat_name, value)
    label.text = "%s: %s" % [display_name, shown]
    if shown.begins_with("-") and shown.to_float() != 0.0 and not stat_name in Stats.NEUTRAL_STATS:
        label.add_theme_color_override("font_color", ItemDisplayPanel.COLOR_NEGATIVE)
    else:
        label.remove_theme_color_override("font_color")


## "15%" / "-50%" / "12.5%": one decimal at most, whole numbers without ".0".
static func _percent_text(points: float) -> String:
    return format_value(snappedf(points, 0.1)) + "%"


const STAT_HINTS: Dictionary = {
    "health": "Maximum hit points. You die when it reaches 0.",
    "energy_shield": "Shield that absorbs incoming damage before health. Recharges over time.",
    "damage": "Global damage multiplier for weapons and item damage.\nShown as a bonus: 0% = no change, 70% = 1.7x damage.\nFormula: (weapon base damage + its share of ranged/melee/area damage) * damage.",
    "item_damage": "Base damage that belongs to items rather than to a weapon.\nYour weapons ignore this - it only feeds item effects that deal their own damage.",
    "ranged_damage": "Flat damage for ranged weapons, added before any multipliers.\nEach weapon gets its own share of it: a weapon card lists that share after its damage.\nFast weapons get a smaller share, since they hit more often.",
    "melee_damage": "Flat damage for melee weapons, added before any multipliers.\nEach weapon gets its own share of it: a weapon card lists that share after its damage.",
    "area_damage": "Flat damage for area weapons, added before any multipliers.\nEach weapon gets its own share of it: a weapon card lists that share after its damage.\nArea weapons hit every enemy in reach, so their share is small.",
    "attack_speed": "Attack speed multiplier. Higher = more attacks per second = more on-hit effects.",
    "attack_range_multiplier": "Multiplier for how far every weapon you hold reaches: its range in meters times this.\nShown as a bonus, so 0% is no change. Each weapon card shows its range, then yours in brackets.",
    "movement_speed": "Movement speed in meters per second (m/s).",
    "armor": "Reduces incoming damage.\nFormula: final damage x (10 / (10 + armor)).\nExample: 1 armor blocks about 9% (multiplier 0.91).\nExample: 10 armor blocks 50% (multiplier 0.50).",
    "flat_regen_per_second": "Health recovered each second, before damage.\nA life drain item subtracts from this, so a negative number means you are losing health faster than you regain it.",
    "percent_regen_per_second": "Percent of your MAX health recovered each second, before damage.\nA percent life drain item subtracts from this.",
    "critical_chance_increase": "Raises the crit chance of every weapon you hold by this share of that weapon's own crit chance.\nThe weapon card shows its crit chance, then yours in brackets.",
    "critical_multiplier_increase": "Raises the damage of every crit by this share of that weapon's own crit multiplier.\nThe weapon card shows its crit damage, then yours in brackets.",
    "area_size_multiplier": "Multiplier for the size of explosions and area effects.",
    "projectile_pierce": "Number of enemies a projectile can pass through before disappearing.",
    "projectile_bounce": "How many times a projectile can bounce to another enemy after it hits one.\nEach bounce picks the next enemy in range.",
    "projectile_speed_multiplier": "Multiplier for projectile travel speed.",
    "life_leach": "Every hit has this chance to heal you {life_leach_heal} HP, whatever the damage.\nAbove 100% each full 100% always heals, and the rest is the chance of one more.\nExample: 5% heals {life_leach_heal} HP on about 1 hit in 20.\nExample: 120% always heals {life_leach_heal} HP, plus {life_leach_heal} more 20% of the time.",
    "money": "Currency used to buy and reroll items in the shop.",
    "stock_investment": "Pays this many coins every time you enter the shop, then grows by {stock_investment_growth} of itself, so it pays more every stage.",
    "coin_gain": "Extra coins from every kill and boss bounty.",
    "interest_rate": "When you enter the shop, pays this share of all the money you hold, coins earned this wave included.\nCapped per shop.",
    "shop_discount": "Divides every item price in the shop by 1 + this. Rerolls are not discounted.\n100% = half price. Each extra point buys less than the last.",
    "resale_value": "Added to the share of an item's price you get back when you sell it.",
    "free_rerolls": "Rerolls you get for free in every shop visit. Free rerolls do not make the next paid reroll more expensive.",
    "credit_limit": "How far your money may go below zero. You can spend into debt up to this amount in the shop.\nDebt grows every time you enter the shop and lowers your damage by {debt_damage_penalty} while you owe money.",
    "enemy_spawn_rate": "Changes how many enemies each wave fields and how fast they come.\n10% = 10 percent more enemies.\nA negative value divides the wave by 1 + its size, so each point cuts less: -100% = half, -300% = a quarter.\nMore enemies means more coins, fewer means a safer wave.\nNever below {enemy_spawn_rate_floor} of a normal wave.",
    "luck": "Raises the odds the shop and drops roll a rarer offer.\nRarity already climbs with the stage - later stages roll rarer items than stage 1.\nLuck adds to that same climb instead of a separate roll, so {luck_one_stage} luck rolls exactly the odds of one stage further on, {luck_two_stages} of two.\nOn stage {luck_stage} your chance of a rare or better: {luck_rare_odds}. One stage deeper it would be {luck_rare_odds_deeper}.\nNo cap, but common stays the likeliest tier.",
}


## `stats` (optional) is the holder's Stats, so a hint can state the live effect
## of the stat: armor adds the mitigation it gives right now.
static func stat_hint(stat_name: String, stats: Stats = null) -> String:
    var hint := str(STAT_HINTS.get(stat_name, ""))
    if stat_name == "armor" and stats != null:
        var mitigation := 1.0 - Damage.armor_multiplier(stats.get_stat("armor"))
        hint += "\nCurrent mitigation: %d%%." % roundi(mitigation * 100.0)
    if stat_name == "life_leach":
        var heal := float(GameConfig.section("life_leach").get("heal", 1.0))
        hint = hint.replace("{life_leach_heal}", format_value(heal))
    if stat_name == "stock_investment":
        var growth := float(GameConfig.section("economy").get("stock_investment_growth", 0.0))
        hint = hint.replace("{stock_investment_growth}", _percent_text(growth * 100.0))
    if stat_name == "credit_limit":
        var penalty := float(GameConfig.section("modifiers.economy").get("CreditLineModifier", {}).get("debt_damage_penalty", 0.0))
        hint = hint.replace("{debt_damage_penalty}", _percent_text(penalty * 100.0))
    if stat_name == "enemy_spawn_rate":
        var floor_factor := float(GameConfig.section("enemies.spawn_rate").get("min_multiplier", 0.05))
        hint = hint.replace("{enemy_spawn_rate_floor}", _percent_text(floor_factor * 100.0))
    if stat_name == "luck":
        # Every number in the hint is filled from the same rule the roll uses, so
        # it cannot state odds or a stage equivalence the game does not honour.
        var growth := float(GameConfig.section("items.rarity").get("stage_weight_growth", 0.5))
        hint = hint.replace("{luck_one_stage}", _percent_text(growth * 100.0))
        hint = hint.replace("{luck_two_stages}", _percent_text(growth * 2.0 * 100.0))
        # The odds the player actually gets: their luck plus the stage they are
        # on. Without a holder (an item card in a preview) there is no stage to
        # read, so stage 1 is assumed.
        var luck := float(stats.get_stat("luck")) if stats != null else 0.0
        var stage := StageManager.stage_of(stats) if stats != null else 1
        hint = hint.replace("{luck_stage}", str(stage))
        hint = hint.replace("{luck_rare_odds}",
            _percent_text(Item.rarity_odds_at_least(BaseWeapon.Rarity.RARE, Item.rarity_boost(stage, luck)) * 100.0))
        # The same odds one stage later, so "one stage deeper" reads as a number
        # the player can picture rather than a phrase they have to trust.
        hint = hint.replace("{luck_rare_odds_deeper}",
            _percent_text(Item.rarity_odds_at_least(BaseWeapon.Rarity.RARE, Item.rarity_boost(stage + 1, luck)) * 100.0))
    return hint


static func tooltip_lines(resource: Resource) -> PackedStringArray:
    var lines := PackedStringArray()
    if resource is CharacterData:
        return CharacterTooltip.tooltip_lines(resource)
    if resource is BaseWeapon:
        lines.append("name: " + str(resource.name))
        lines.append("damage: " + str(resource.rarity_damage()))
        lines.append("range: " + str(resource.weapon_range) + " m")
        lines.append("attack speed: " + str(resource.base_attack_speed))
        var desc := str(resource.description).strip_edges()
        if not desc.is_empty():
            lines.append("description: " + desc)
        for line in WeaponBuiltinEffects.builtin_tooltip_lines(resource):
            lines.append(line)
        var next_trait := WeaponBuiltinEffects.next_trait_line(resource)
        if not next_trait.is_empty():
            lines.append("next: " + next_trait)
        return lines
    elif resource is Item:
        var item: Item = resource
        if is_buff_item(item):
            _append_buff_debuff_lines(lines, item, "buff")
            return lines
        if is_debuff_item(item):
            _append_buff_debuff_lines(lines, item, "debuff")
            return lines
        if has_effect_scene(item):
            lines.append("name: " + str(item.name))
            _append_effect_line(lines, item)
            _append_tradeoff_lines(lines, item.modifiers)
            return lines
        # Stat item: name + modifier lines, skip description.
        lines.append("name: " + str(item.name))
        for line in modifier_lines(item.modifiers):
            lines.append(line)
        return lines
    return lines


## Structured counterpart of `tooltip_lines()`, used by `ShopItemCard` so
## each line can be colored and get its own stat icon. `tooltip_lines()`
## stays the flat-text source for hover tooltips and is left untouched.
## `holder_stats` matters for weapons (see `weapon_card_rows`) and for effects that
## deal item damage (the "Damage: 2.5 (3)" part of their row).
static func card_rows(resource: Resource, holder_stats: Stats = null) -> Array:
    var rows: Array = []
    if resource is CharacterData:
        return CharacterTooltip.card_rows(resource as CharacterData)
    if resource is BaseWeapon:
        return weapon_card_rows(resource as BaseWeapon, holder_stats)
    if not (resource is Item):
        return rows

    var item: Item = resource
    if is_buff_item(item) or is_debuff_item(item):
        _append_buff_debuff_rows(rows, item)
    else:
        _append_name_row(rows, item.name)
        _append_effect_rows(rows, item, 0, holder_stats)
        _append_modifier_rows(rows, item)
    _append_item_stage_damage_row(rows, item)
    return rows


## An item whose own effect deals damage gets the weapon's `Stage Damage` line, as
## the card's last row, so the shop shows what it dealt in the stage just fought.
static func _append_item_stage_damage_row(rows: Array, item: Item) -> void:
    if not has_effect_scene(item):
        return
    for i in item.effect_scene.size():
        if float(resolve_effect_display_for_item(item, i).get("item_damage_fraction", 0.0)) > 0.0:
            _append_weapon_row(rows, "Stage Damage", format_value(snappedf(item.damage_this_stage, 0.01)))
            return


## `holder_stats` is whose stats the final "(16)" values are computed with: an
## equipped weapon defaults to its own holder's, a shop offer is passed the
## player's. Neither -> base numbers only.
static func weapon_card_rows(weapon: BaseWeapon, holder_stats: Stats = null) -> Array:
    var rows: Array = []
    if weapon == null:
        return rows
    if not is_instance_valid(holder_stats):
        holder_stats = weapon.stats
    _append_name_row(rows, weapon.name)
    # Weapon base stats are the weapon's own numbers, not deltas the holder
    # gains, so they are never signed (contrast `stat_rows`, where a "+" means
    # a gain to the player's stats). Attack speed shows the rate it actually
    # means, "0.8 attack/sec", instead of a bare multiplier-like number.
    # The number it really deals/fires at follows in parentheses: "Damage: 10 (16)".
    # The stats the damage grows from follow the numbers, shown even before the
    # player owns any of them: "5 (5.5) (+50% Melee Damage +50% Armor)".
    var damage_text := _with_final(weapon.rarity_damage(), weapon.damage_with(holder_stats))
    var damage_bbcode := damage_text
    var scaling := scaling_text(weapon)
    if not scaling.is_empty():
        damage_text += " (%s)" % scaling
        damage_bbcode += " (%s)" % scaling_text(weapon, true)
    # Plain `value` for text-only consumers (the gamepedia), BBCode for the card.
    _append_weapon_row(rows, "Damage", damage_text, "" if damage_bbcode == damage_text else damage_bbcode)
    if weapon.has_tooltip_range():
        _append_weapon_row(rows, "Range", _with_final(weapon.weapon_range, weapon.range_with(holder_stats), " m"))
    _append_weapon_row(rows, "Attack Speed",
            _with_final(weapon.base_attack_speed, weapon.attack_speed_with(holder_stats)) + " attack/sec")
    # Crit shows as the weapon's own numbers with the holder's in brackets, so a
    # crit increase reads as a change to a number the player can see.
    _append_weapon_row(rows, "Crit Chance",
            _with_final(weapon.crit_chance * 100.0, weapon.crit_chance_with(holder_stats) * 100.0, "%"))
    _append_weapon_row(rows, "Crit Damage",
            _with_final(weapon.crit_multiplier, weapon.crit_multiplier_with(holder_stats), "x"))
    # Whatever the weapon's own subclass wants to add (a shotgun's pellets, ...).
    # Asked of the weapon rather than branched on here, so a new weapon type is a
    # weapon-script change and never another `if weapon is ...` in this file.
    for detail in weapon.tooltip_details():
        _append_weapon_row(rows, str(detail[0]), str(detail[1]))
    var desc := str(weapon.description).strip_edges()
    if not desc.is_empty():
        var flavor := ItemCardRow.new()
        flavor.kind = ItemCardRow.Kind.FLAVOR
        flavor.text = desc
        rows.append(flavor)
    for line in WeaponBuiltinEffects.builtin_tooltip_lines(weapon):
        var split := _split_key_value(line)
        _append_weapon_row(rows, humanize_effect_name(split[0]), split[1])
    # Class counts live in the header, and the set and rarity tiers live in their
    # own companion cards beside this one, so neither is repeated in the body.
    # Always the last line of the card. A shop offer is not equipped (no `stats`
    # bound yet), so it has no fight to report.
    if weapon.stats != null:
        _append_weapon_row(rows, "Stage Damage", format_value(snappedf(weapon.damage_this_stage, 0.01)))
    return rows


static func _append_name_row(rows: Array, display_name: String) -> void:
    var row := ItemCardRow.new()
    row.kind = ItemCardRow.Kind.NAME
    row.label = humanize_effect_name(str(display_name))
    rows.append(row)


## "+50% Melee Damage +50% Armor": every [member BaseWeapon.scaling] entry as
## the share of that stat the weapon adds to its damage. Empty without scaling.
## `with_icons` puts the stat's icon between each percentage and its name, for
## the card body; the plain form stays readable by text-only consumers.
static func scaling_text(weapon: BaseWeapon, with_icons: bool = false) -> String:
    var parts: PackedStringArray = []
    for stat_name in weapon.scaling:
        var ratio := float(weapon.scaling[stat_name])
        var icon := ""
        if with_icons:
            icon = ItemDisplayPanel.inline_icon(Stats.get_stat_icon(str(stat_name)))
        parts.append("+%s%s %s" % [_percent_text(ratio * 100.0), icon, humanize_effect_name(str(stat_name))])
    return " ".join(parts)


## A blast radius as the card prints it: "0.21 (0.28) m radius", the authored meters first and
## the holder's `area_size_multiplier`-scaled value in brackets when it differs.
static func radius_text(base_radius: float, holder_stats: Stats) -> String:
    return _with_final(base_radius, Explosion.radius_with(base_radius, holder_stats)) + " m radius"


## "10 (16)" when the holder's stats change the value, plain "10" otherwise.
## Rounded to 2 decimals so a multiplied float does not print 15 digits.
static func _with_final(base: float, final: float, unit: String = "") -> String:
    var shown := format_value(snappedf(base, 0.01)) + unit
    if is_equal_approx(base, final):
        return shown
    return "%s (%s)" % [shown, format_value(snappedf(final, 0.01)) + unit]


## Weapon rows are the weapon's own numbers, so they are left unsigned: a "+"
## would read as a bonus to the holder's stats, which it never is.
static func _append_weapon_row(rows: Array, label: String, value: String, value_bbcode: String = "") -> void:
    var row := ItemCardRow.new()
    row.kind = ItemCardRow.Kind.WEAPON
    row.tone = _tone_for_value(value)
    row.label = label
    row.value = value
    row.value_bbcode = value_bbcode
    rows.append(row)


## Turns a `{stat: {kind: value}}` modifier dictionary into rows. Shared with
## CharacterTooltip so a character's stat modifiers render exactly like a shop
## item's. `force_tone` overrides the value-derived tone (used for tradeoffs).
static func stat_rows(modifiers: Dictionary, force_tone: int = -1) -> Array:
    var rows: Array = []
    _append_stat_rows(rows, modifiers, force_tone)
    return rows


## `force_tone` stays an `int` because -1 is the "no override" sentinel, so it
## cannot be typed as `Tone` itself. This narrows the result back to `Tone` in
## one place instead of casting at every assignment site.
static func _forced_tone(force_tone: int, derived: ItemCardRow.Tone) -> ItemCardRow.Tone:
    if force_tone < 0:
        return derived
    return force_tone as ItemCardRow.Tone


static func _append_stat_rows(rows: Array, modifiers: Dictionary, force_tone: int = -1) -> void:
    for stat_name in modifiers:
        var mod = modifiers[stat_name]
        if typeof(mod) != TYPE_DICTIONARY:
            continue
        for mod_type in mod:
            var value = mod[mod_type]
            var row := ItemCardRow.new()
            row.kind = ItemCardRow.Kind.STAT
            row.stat_name = str(stat_name)
            row.icon = Stats.get_stat_icon(str(stat_name))
            # "percent" already shows up in the rendered value as a % sign, and
            # "flat" is the default flavour, so only unusual kinds are named.
            row.label = humanize_effect_name(str(stat_name))
            if mod_type != "flat":
                row.label += " %s" % str(mod_type)
            # A fraction stat reads as a percent whatever its modifier kind.
            # A flat change to a multiplier stat is a change in its bonus (+0.15 = +15%).
            if mod_type == "flat" and str(stat_name) in POINT_PERCENT_STATS:
                row.value = _signed(_percent_text(float(value)))
                row.tone = _forced_tone(force_tone, _tone_for_number(float(value)))
            elif mod_type == "percent" or str(stat_name) in PERCENT_STATS or (str(stat_name) in MULTIPLIER_STATS and mod_type == "flat"):
                row.value = _signed(_percent_text(float(value) * 100.0))
                row.tone = _forced_tone(force_tone, _tone_for_number(float(value)))
            else:
                row.value = _signed(str(value))
                row.tone = _forced_tone(force_tone, _tone_for_number(_as_number(value)))
            if str(stat_name) in Stats.NEUTRAL_STATS:
                row.tone = ItemCardRow.Tone.NEUTRAL
            rows.append(row)


## Renders a raw stat value without a sign. Used for absolute values (a
## character's `base_stats`) where the colour, not the prefix, says whether
## the number is high or low. Whole floats drop the ".0" noise.
static func format_value(value) -> String:
    var trimmed := str(value).strip_edges()
    if trimmed.is_valid_float():
        var number := trimmed.to_float()
        if number == floorf(number):
            return str(int(number))
    return trimmed


## One EFFECT row per entry of `item.effect_scene` from `start_index` on, in
## order, each toned by its own `BaseModifier.effect_kind`. An item that carries
## both a helpful and a harmful modifier therefore shows both lines - showing only
## the first would hide the downside from the player while the holder still
## applied it.
static func _append_effect_rows(rows: Array, item: Item, start_index: int = 0, holder_stats: Stats = null) -> void:
    if not has_effect_scene(item):
        return
    for i in range(maxi(0, start_index), item.effect_scene.size()):
        _append_effect_row(rows, item, i, holder_stats)


static func _append_effect_row(rows: Array, item: Item, index: int, holder_stats: Stats = null) -> void:
    var display := resolve_effect_display_for_item(item, index)
    # A regen or drain effect is shown as its stat line alone: the prose would
    # repeat the same rate ("Regenerates 8 health every second" beside "+8").
    var stat_row := _effect_stat_row(display)
    if stat_row != null:
        rows.append(stat_row)
        return
    var row := effect_row(display, holder_stats)
    if row != null:
        rows.append(row)


## The rate a regen or drain effect feeds into its stat, as a STAT row like the
## item's own modifier rows. The stat panel shows it once the item is bought, so
## the card states the same number up front. Null for an effect with no stat.
static func _effect_stat_row(display: Dictionary) -> ItemCardRow:
    var stat: Dictionary = display.get("stat", {})
    var stat_name := str(stat.get("stat_name", ""))
    if stat_name.is_empty():
        return null
    var value := float(stat.get("value", 0.0))
    var row := ItemCardRow.new()
    row.kind = ItemCardRow.Kind.STAT
    row.stat_name = stat_name
    row.icon = Stats.get_stat_icon(stat_name)
    row.label = humanize_effect_name(stat_name)
    row.value = _signed(format_stat_value(stat_name, value))
    row.tone = _tone_for_number(value)
    return row


## The EFFECT row for one effect display dictionary, or null when it has no name.
## Shared by item cards and the character menu's Modifiers tab so both read alike.
static func effect_row(display: Dictionary, holder_stats: Stats = null) -> ItemCardRow:
    var effect_name := humanize_effect_name(str(display.get("name", "")))
    if effect_name.is_empty():
        return null
    var body_parts := PackedStringArray()
    var text := str(display.get("text", ""))
    if not text.is_empty():
        body_parts.append(text)
    var stats := str(display.get("stats", ""))
    if not stats.is_empty():
        body_parts.append(stats)
    var blast_radius := float(display.get("explosion_radius", 0.0))
    if blast_radius > 0.0:
        body_parts.append(radius_text(blast_radius, _holder_or_player(holder_stats)))
    var item_fraction := float(display.get("item_damage_fraction", 0.0))
    if item_fraction > 0.0:
        body_parts.append("Damage: " + _item_damage_text(item_fraction, float(display.get("item_armor_ratio", 0.0)), holder_stats))
    var crit_chance := float(display.get("item_crit_chance", 0.0))
    if crit_chance > 0.0:
        body_parts.append(_item_crit_text(crit_chance, float(display.get("item_crit_multiplier", 1.0)), holder_stats))
    var row := ItemCardRow.new()
    row.kind = ItemCardRow.Kind.EFFECT
    row.tone = _tone_for_effect_kind(int(display.get("effect_kind", BaseModifier.EffectKind.BENEFIT)))
    row.text = " — ".join([effect_name] + Array(body_parts))
    var trigger := str(display.get("trigger", ""))
    if not trigger.is_empty():
        row.text += " (on %s)" % humanize_trigger(trigger)
    return row


## "10 (25)" for an effect that deals `fraction` of `item_damage` plus `armor_ratio` of the
## holder's armor, in the weapon tooltip's "base (final)" shape. The base is the item damage
## alone; the final adds the armor share and the holder's `damage` multiplier. Whose stats:
## the given holder's, else the player's, else the defaults (base number only).
static func _item_damage_text(fraction: float, armor_ratio: float, holder_stats: Stats) -> String:
    holder_stats = _holder_or_player(holder_stats)
    if not is_instance_valid(holder_stats):
        return format_value(snappedf(Stats.default_stat("item_damage") * fraction, 0.01))
    var item_damage := holder_stats.get_stat("item_damage")
    var armor := maxf(holder_stats.get_stat("armor"), 0.0)
    var base := item_damage * fraction
    var final := (item_damage + armor * armor_ratio) * fraction * holder_stats.get_stat("damage")
    return _with_final(base, final)


## "Crit Chance: 10% (15%), Crit Damage: 2x (3x)" for an effect's own crit: its base
## numbers, then the holder's in brackets, the same shape a weapon's crit rows use.
static func _item_crit_text(chance: float, multiplier: float, holder_stats: Stats) -> String:
    holder_stats = _holder_or_player(holder_stats)
    return "Crit Chance: %s, Crit Damage: %s" % [
        _with_final(chance * 100.0, BaseModifier.raised_by(chance, holder_stats, "critical_chance_increase") * 100.0, "%"),
        _with_final(multiplier, BaseModifier.raised_by(multiplier, holder_stats, "critical_multiplier_increase"), "x"),
    ]


## The `WeaponHolder` belonging to the entity whose `Stats` were passed, so a
## weapon card can print that holder's class counts. Null for a Stat node with no
## owner, or an owner with no WeaponHolder.
static func weapon_holder_for(holder_stats: Stats) -> WeaponHolder:
    if not is_instance_valid(holder_stats):
        return null
    var owner_node := holder_stats.get_parent()
    if owner_node == null:
        return null
    return owner_node.get_node_or_null("WeaponHolder") as WeaponHolder


## The holder that answers for `weapon` on a card: the explicit `holder_stats`
## (a shop offer), else the weapon's own bound `Stats` (an equipped weapon).
static func weapon_holder(weapon: BaseWeapon, holder_stats: Stats) -> WeaponHolder:
    var stats_node := holder_stats
    if not is_instance_valid(stats_node) and weapon != null:
        stats_node = weapon.stats
    return weapon_holder_for(stats_node)


## The given holder's stats, else the player's; null when neither exists.
static func _holder_or_player(holder_stats: Stats) -> Stats:
    if not is_instance_valid(holder_stats) and is_instance_valid(GlobalGameState.current_character):
        return GlobalGameState.current_character.stats
    return holder_stats if is_instance_valid(holder_stats) else null


## Each stat modifier keeps the tone its own sign implies. An item's modifiers
## can mix gains and losses on any item type - a rare effect item carries extra
## gain lines next to its curse - so tone is never forced by the item's type.
static func _append_modifier_rows(rows: Array, item: Item) -> void:
    _append_stat_rows(rows, item.modifiers)


## A modifier that declares itself a COST (life drain, ...) gets a red effect
## line; everything else stays neutral, which the card renders as heading gold.
## Mapped by name rather than cast: `EffectKind` and `Tone` are separate enums
## and are free to number their entries differently.
static func _tone_for_effect_kind(effect_kind: int) -> ItemCardRow.Tone:
    match effect_kind:
        BaseModifier.EffectKind.COST:
            return ItemCardRow.Tone.NEGATIVE
        _:
            return ItemCardRow.Tone.NEUTRAL


## A buff or debuff payload row is a gain **for the player** in both cases: a
## buff lifts the holder, a debuff drags the enemy down, and the card is priced
## and read from the player's side. The sign on the number still says which way
## the stat moved - a debuff shows `-0.12 Critical Multiplier` - but painting it
## red made the card read as a penalty the player was paying for, which is the
## opposite of what the item does. The item's *own* curse is a real loss and
## keeps its red through `_append_modifier_rows` / `_append_effect_rows`.
static func _append_buff_debuff_rows(rows: Array, item: Item) -> void:
    _append_name_row(rows, item.name)
    var flavor := str(item.description)
    if not flavor.is_empty() and is_clean_flavor(flavor):
        var row := ItemCardRow.new()
        row.kind = ItemCardRow.Kind.FLAVOR
        row.text = _leads_into_next_row(_flavor_with_trigger(flavor, item))
        rows.append(row)
    var payload := peek_packed_modifiers(item.effect_scene[0] if has_effect_scene(item) else null)
    _append_stat_rows(rows, payload, ItemCardRow.Tone.POSITIVE)
    # Index 0 is the buff/debuff payload itself and is already rendered as the
    # toned stat rows above. Any scene after it is a harmful modifier the factory
    # added as this item's curse, so it has to be shown or the item reads as a
    # free upgrade.
    _append_effect_rows(rows, item, 1)
    _append_modifier_rows(rows, item)


## The grey sentence introduces the stat line under it, so a trailing full stop
## would close the sentence before the number that completes it. Swapping it for
## a colon ties the two into one readable block.
static func _leads_into_next_row(flavor: String) -> String:
    var trimmed := flavor.strip_edges()
    if trimmed.is_empty():
        return flavor
    if trimmed.ends_with("."):
        return trimmed.substr(0, trimmed.length() - 1) + ":"
    if trimmed.ends_with(":"):
        return trimmed
    return trimmed + ":"


## Splits "pierce: 1" into ["pierce", "1"]. Falls back to ["text", ""].
static func _split_key_value(line: String) -> Array:
    var idx := line.find(":")
    if idx < 0:
        return [line, ""]
    return [line.substr(0, idx).strip_edges(), line.substr(idx + 1).strip_edges()]


## Adds an explicit "+" to non-negative numbers so gains and losses read
## the same way as the stat icons beside them.
static func _signed(value: String) -> String:
    var trimmed := value.strip_edges()
    if trimmed.is_empty() or trimmed.begins_with("+") or trimmed.begins_with("-"):
        return trimmed
    # Whole floats render as "5.0" in GDScript; the trailing ".0" is noise on
    # a stat line, so drop it. Values that are not whole keep full precision.
    if trimmed.is_valid_float():
        var number := trimmed.to_float()
        if number == floorf(number):
            trimmed = str(int(number))
    return "+" + trimmed


## Modifier payloads can hold ints, floats or pre-formatted strings.
## Returns NAN for anything non-numeric so it falls back to NEUTRAL.
static func _as_number(value) -> float:
    if value is int or value is float:
        return float(value)
    return String(str(value)).to_float()


## Tone comes from the numeric value, not the rendered string: a positive
## float renders as "5.0" which never carries an explicit "+".
static func _tone_for_number(number: float) -> ItemCardRow.Tone:
    if number < 0.0:
        return ItemCardRow.Tone.NEGATIVE
    if number > 0.0:
        return ItemCardRow.Tone.POSITIVE
    return ItemCardRow.Tone.NEUTRAL


static func _tone_for_value(value: String) -> ItemCardRow.Tone:
    var trimmed := value.strip_edges()
    if trimmed.begins_with("-"):
        return ItemCardRow.Tone.NEGATIVE
    if trimmed.begins_with("+"):
        return ItemCardRow.Tone.POSITIVE
    return ItemCardRow.Tone.NEUTRAL


static func modifier_lines(modifiers: Dictionary) -> PackedStringArray:
    var lines := PackedStringArray()
    for stat_name in modifiers:
        var mod = modifiers[stat_name]
        if typeof(mod) != TYPE_DICTIONARY:
            continue
        for mod_type in mod:
            var value = mod[mod_type]
            if mod_type == "percent":
                lines.append("%s %s: %d%%" % [stat_name, mod_type, round(float(value) * 100.0)])
            else:
                lines.append("%s %s: %s" % [stat_name, mod_type, str(value)])
    return lines


static func is_buff_item(item: Item) -> bool:
    return item.has_meta("type") and str(item.get_meta("type")) == "buff"


static func is_debuff_item(item: Item) -> bool:
    return item.has_meta("type") and str(item.get_meta("type")) == "debuff"


static func has_effect_scene(item: Item) -> bool:
    return item.effect_scene != null and item.effect_scene.size() > 0


## Only a loss is a "tradeoff:"; a rarity's extra gain line stays a plain stat line.
static func _append_tradeoff_lines(lines: PackedStringArray, modifiers: Dictionary) -> void:
    for stat_name in modifiers:
        var mod = modifiers[stat_name]
        var is_loss: bool = mod is Dictionary and mod.values().any(func(v): return _as_number(v) < 0.0)
        for line in modifier_lines({stat_name: mod}):
            lines.append(("tradeoff: " if is_loss else "") + line)


static func _append_effect_line(lines: PackedStringArray, item: Item) -> void:
    # Every scene, not just the first: an item with a positive and a harmful
    # modifier must name both here too, or the hover tooltip would disagree with
    # the card.
    if not has_effect_scene(item):
        return
    for i in item.effect_scene.size():
        var line := _effect_line_text(item, i)
        if not line.is_empty():
            lines.append("effect: " + line)


static func _effect_line_text(item: Item, index: int) -> String:
    var display: Dictionary = resolve_effect_display_for_item(item, index)
    var effect_name := str(display.get("name", ""))
    if effect_name.is_empty():
        return ""
    var head := effect_name
    var body_parts := PackedStringArray()
    var text := str(display.get("text", ""))
    if not text.is_empty():
        body_parts.append(text)
    var stats := str(display.get("stats", ""))
    if not stats.is_empty():
        body_parts.append(stats)
    if body_parts.size() > 0:
        head += " — " + " ".join(body_parts)
    var trigger := str(display.get("trigger", ""))
    if not trigger.is_empty():
        head += " (Triggers on %s)" % humanize_trigger(trigger)
    return head


static func _append_buff_debuff_lines(lines: PackedStringArray, item: Item, prefix: String) -> void:
    lines.append("name: " + str(item.name))
    var flavor := str(item.description)
    if not flavor.is_empty() and is_clean_flavor(flavor):
        lines.append(_flavor_with_trigger(flavor, item))
    var payload := peek_packed_modifiers(item.effect_scene[0] if has_effect_scene(item) else null)
    for line in modifier_lines(payload):
        lines.append(prefix + ": " + line)
    # Scene 0 is the payload (rendered above); anything after it is a harmful
    # modifier that is this item's curse, so it needs a line of its own.
    if has_effect_scene(item):
        for i in range(1, item.effect_scene.size()):
            var line := _effect_line_text(item, i)
            if not line.is_empty():
                lines.append("effect: " + line)
    _append_tradeoff_lines(lines, item.modifiers)


static func is_clean_flavor(description: String) -> bool:
    # Transitional guard: old factory descriptions embedded raw dicts ("{...}").
    # Clean flavor (flavor + trigger only) never contains braces.
    return not ("{" in description or "}" in description)


## Steady state (Q8-C): prefer build-time resolved values stored on the item;
## fallback (Q8-A): temp instantiate, read contract fields, free, cache per path.
##
## `item` may carry several effect scenes (a positive plus a harmful one), so the
## cache is an Array **aligned by index with `item.effect_scene`** - the same
## convention as `Item.effect_scene_condition`. Keying by scene path would not
## work: `_configure_dynamic_modifier` repacks randomized modifiers into a
## `PackedScene` with an empty `resource_path`.
static func resolve_effect_displays_for_item(item: Item) -> Array:
    if item != null and item.has_meta("effect_displays"):
        var cached = item.get_meta("effect_displays")
        if typeof(cached) == TYPE_ARRAY:
            return cached
    return []


## Cached display for `effect_scene[index]`, falling back to reflecting on the
## scene when the item was never passed through `ItemFactory`.
static func resolve_effect_display_for_item(item: Item, index: int) -> Dictionary:
    var cached := resolve_effect_displays_for_item(item)
    if index >= 0 and index < cached.size():
        return cached[index]
    if item != null and item.effect_scene != null and index >= 0 and index < item.effect_scene.size():
        return resolve_effect_display(item.effect_scene[index])
    return _empty_effect_display()


static func resolve_effect_display(scene: PackedScene) -> Dictionary:
    var empty := _empty_effect_display()
    if scene == null:
        return empty.duplicate()
    var path := str(scene.resource_path)
    if not path.is_empty() and _effect_display_cache.has(path):
        return (_effect_display_cache[path] as Dictionary).duplicate()
    var display := _read_display_from_scene(scene)
    if not path.is_empty() and not str(display.get("name", "")).is_empty():
        _effect_display_cache[path] = display.duplicate()
    return display


static func _empty_effect_display() -> Dictionary:
    return {
        "name": "",
        "text": "",
        "stats": "",
        "trigger": "",
        "effect_kind": BaseModifier.EffectKind.BENEFIT,
        "explosion_radius": 0.0,
        "item_damage_fraction": 0.0,
        "item_armor_ratio": 0.0,
        "item_crit_chance": 0.0,
        "item_crit_multiplier": 1.0,
        "stat": {},
    }


static func _read_display_from_scene(scene: PackedScene) -> Dictionary:
    var instance: Node = scene.instantiate()
    if instance == null:
        return _empty_effect_display()
    var display := display_from_node(instance, str(scene.resource_path.get_file().get_basename()))
    instance.free()
    return display


## The same display contract read off an effect node, live or freshly
## instantiated. `fallback_name` names it when the node declares no `display_name`.
static func display_from_node(instance: Node, fallback_name: String) -> Dictionary:
    var display := _empty_effect_display()
    var props := {}
    for p in instance.get_property_list():
        props[p.name] = true
    if props.has("display_name"):
        display["name"] = str(instance.get("display_name"))
    if props.has("tooltip_text"):
        display["text"] = str(instance.get("tooltip_text"))
    # Optional dynamic fragment with the configured numbers (heal amount,
    # damage %, regen values). Lives on the modifier so it always reads
    # live values, never stale static text.
    if instance.has_method("get_tooltip_stats"):
        display["stats"] = str(instance.call("get_tooltip_stats"))
    if instance.has_method("tooltip_explosion_radius"):
        display["explosion_radius"] = float(instance.call("tooltip_explosion_radius"))
    if instance.has_method("tooltip_item_damage_fraction"):
        display["item_damage_fraction"] = float(instance.call("tooltip_item_damage_fraction"))
    if instance.has_method("tooltip_item_armor_ratio"):
        display["item_armor_ratio"] = float(instance.call("tooltip_item_armor_ratio"))
    if instance.has_method("tooltip_item_crit_chance"):
        display["item_crit_chance"] = float(instance.call("tooltip_item_crit_chance"))
        display["item_crit_multiplier"] = float(instance.call("tooltip_item_crit_multiplier"))
    if instance.has_method("tooltip_stat"):
        display["stat"] = instance.call("tooltip_stat")
    if props.has("trigger_event"):
        var trig = instance.get("trigger_event")
        if trig != null:
            display["trigger"] = str(trig)
    # BENEFIT / COST marker read from the BaseModifier export. Present on every
    # modifier via the base class, but still probed defensively because this
    # also sees plain effect scenes (explosions, projectile spawners) that are
    # not BaseModifiers at all.
    if props.has("effect_kind"):
        display["effect_kind"] = int(instance.get("effect_kind"))
    if str(display["name"]).is_empty():
        display["name"] = humanize_effect_name(fallback_name)
    return display


## Flavor line always names the actual trigger. Stale "when triggered"
## descriptions are rewritten with the packed instance's trigger; clean
## descriptions without any trigger mention get a "(Triggers on X)" suffix
## so randomly generated triggers are always visible. Descriptions that
## already name a trigger are left untouched to avoid duplication.
static func _flavor_with_trigger(flavor: String, item: Item) -> String:
    var trigger := ""
    if has_effect_scene(item):
        trigger = peek_packed_trigger(item.effect_scene[0])
    if trigger.is_empty():
        return flavor
    var named := humanize_trigger(trigger)
    if "when triggered" in flavor:
        return flavor.replace("when triggered", "on " + named)
    if "riggers on" in flavor:
        return flavor
    return "%s (Triggers on %s)" % [flavor, named]


static func peek_packed_trigger(scene: PackedScene) -> String:
    if scene == null:
        return ""
    var instance: Node = scene.instantiate()
    if instance == null:
        return ""
    var trigger := ""
    for p in instance.get_property_list():
        if p.name == "trigger_event":
            var trig = instance.get("trigger_event")
            if trig != null:
                trigger = str(trig)
            break
    instance.free()
    return trigger


## Humanize event names for display: "on_hit" -> "hit" (avoids the
## "Triggers on on hit" doubling), "before_take_damage" -> "before take damage".
static func humanize_trigger(trigger: String) -> String:
    var s := trigger.strip_edges()
    if s.begins_with("on_"):
        s = s.substr(3)
    return s.replace("_", " ").strip_edges()


static func peek_packed_modifiers(scene: PackedScene) -> Dictionary:
    if scene == null:
        return {}
    var instance: Node = scene.instantiate()
    if instance == null:
        return {}
    var payload := {}
    for p in instance.get_property_list():
        if p.name == "modifiers":
            var value = instance.get("modifiers")
            if typeof(value) == TYPE_DICTIONARY:
                payload = (value as Dictionary).duplicate()
            break
    instance.free()
    return payload


static func humanize_effect_name(raw: String) -> String:
    var s := raw.strip_edges().replace("_", " ").replace("-", " ")
    if s.is_empty():
        return ""
    # Drop generic suffixes so `ProjectileBounceModifier` -> `Projectile Bounce`.
    for suffix in ["Modifier", "Effect"]:
        if s.ends_with(suffix) and s.length() > suffix.length():
            s = s.substr(0, s.length() - suffix.length()).strip_edges()
            break
    # Split PascalCase / camelCase on lower->Upper boundaries.
    var spaced := ""
    for i in range(s.length()):
        var c := s[i]
        if i > 0 and s[i - 1] != " " and _is_upper(c) and _is_lower(s[i - 1]):
            spaced += " "
        spaced += c
    # Title-case each word for a stable human-readable noun.
    var words := spaced.split(" ", false)
    for i in range(words.size()):
        words[i] = words[i].capitalize()
    return " ".join(words)


static func _is_upper(c: String) -> bool:
    return c == c.to_upper() and c != c.to_lower()


static func _is_lower(c: String) -> bool:
    return c == c.to_lower() and c != c.to_upper()
