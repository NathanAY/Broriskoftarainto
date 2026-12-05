class_name WeaponClasses
extends RefCounted

## Reads the `weapon_classes` block of `game_config.json` and turns how many
## weapons of a class the player holds into the bonuses that class gives.
##
## The holder owns the counting (`WeaponHolder.class_counts`); this class owns
## what a count means, so the stats the weapons read and the rows the card prints
## are built from the same config in one place.

## Every set-bonus number is published on the holder's `Stats` under this prefix.
## `Stats` hides the prefix from the stat panel: these are rules for the weapon
## getters, not character stats the player spends.
const STAT_PREFIX := "weapon_class_"

## Tier entries that a weapon getter reads as a number.
const STAT_BONUS_KEYS: Array[String] = [
    "pierce",
    "critical_chance_increase",
    "critical_multiplier_increase",
    "attack_speed_increase",
    "area_size_increase",
    "life_leech",
    "spread_reduction",
    "double_shot_every",
]

## Tier entries that attach a bound modifier reacting to the class's hits.
const EFFECT_KEYS: Array[String] = [
    "bounce", "poison", "knockback", "crit_explosion", "armor_shred", "stun",
]

## Extra poison stacks are folded into the poison effect's own `max_stacks`
## rather than published as a stat, because the poison modifier owns that cap.
const POISON_MAX_STACKS_KEY := "poison_max_stacks"

## Fallback thresholds, matching the shipped config. Only a missing key uses them.
const DEFAULT_THRESHOLDS: Array = [2, 4, 6]


static func config() -> Dictionary:
    return GameConfig.section("weapon_classes")


static func thresholds() -> Array:
    var configured = config().get("thresholds", DEFAULT_THRESHOLDS)
    if configured is Array and not configured.is_empty():
        return configured
    return DEFAULT_THRESHOLDS


static func class_configs() -> Dictionary:
    var configured = config().get("classes", {})
    return configured if configured is Dictionary else {}


## The `.tres` key a class bonus is published under, e.g.
## `weapon_class_firearm_pierce`.
static func stat_key(tag: String, bonus: String) -> String:
    return "%s%s_%s" % [STAT_PREFIX, tag.to_lower(), bonus]


## Index of the highest tier `count` reaches, or -1 for no tier yet.
static func tier_for(count: int) -> int:
    var limits := thresholds()
    var reached := -1
    for i in limits.size():
        if count < int(limits[i]):
            break
        reached = i
    return reached


## The next threshold `count` is climbing to, or the last one once every tier is held.
static func next_threshold(count: int) -> int:
    var limits := thresholds()
    for limit in limits:
        if count < int(limit):
            return int(limit)
    return int(limits[limits.size() - 1]) if not limits.is_empty() else 0


## Every stat bonus reached by `counts`, as one `Stats` modifier dictionary:
## `{weapon_class_firearm_pierce: {"flat": 1}, ...}`. Cumulative, so a tier also
## keeps the tiers below it.
static func stat_modifier_entry(counts: Dictionary) -> Dictionary:
    var entry := {}
    var configs := class_configs()
    for tag in counts:
        var tiers: Array = _tiers_for(str(tag), configs)
        for i in tier_for(int(counts[tag])) + 1:
            var tier: Dictionary = tiers[i]
            for key in STAT_BONUS_KEYS:
                if tier.has(key):
                    entry[stat_key(str(tag), key)] = {"flat": float(tier[key])}
    return entry


## Every bound effect reached by `counts`, as `[{key, config, class_name}]`.
static func effect_entries(counts: Dictionary) -> Array:
    var entries := []
    var configs := class_configs()
    for tag in counts:
        var tiers: Array = _tiers_for(str(tag), configs)
        var reached := tier_for(int(counts[tag]))
        var extra_stacks := 0
        for i in reached + 1:
            extra_stacks += int((tiers[i] as Dictionary).get(POISON_MAX_STACKS_KEY, 0))
        for i in reached + 1:
            var tier: Dictionary = tiers[i]
            for key in EFFECT_KEYS:
                if not tier.has(key):
                    continue
                var effect: Dictionary = (tier[key] as Dictionary).duplicate(true)
                if key == "poison" and extra_stacks != 0:
                    effect["max_stacks"] = int(effect.get("max_stacks", 0)) + extra_stacks
                entries.append({"key": key, "config": effect, "class_name": str(tag)})
    return entries


## A class's tier list, or an empty one when the config has no such class.
static func _tiers_for(tag: String, configs: Dictionary) -> Array:
    var cfg = configs.get(tag, {})
    if not cfg is Dictionary:
        return []
    var tiers = cfg.get("tiers", [])
    return tiers if tiers is Array else []


## The class line the weapon header carries: "Firearm 3/4 · Precision 1/2".
## Without a holder there are no counts to show, so it falls back to the tags.
static func header_text(weapon: BaseWeapon, counts: Dictionary, with_counts: bool) -> String:
    if weapon == null:
        return ""
    var labels := PackedStringArray()
    for tag in weapon.classes:
        if with_counts:
            var count := int(counts.get(tag, 0))
            labels.append("%s %d/%d" % [str(tag), count, next_threshold(count)])
        else:
            labels.append(str(tag))
    return " · ".join(labels)


## The rows the separate set-bonus card shows: **every** tier the weapon's
## classes have, so the player sees the whole path from the first weapon. Tiers
## already reached are positive; the rest are muted. The class count itself lives
## in the weapon header, so it is not repeated here.
static func bonus_rows(weapon: BaseWeapon, counts: Dictionary) -> Array:
    var rows: Array = []
    if weapon == null or weapon.classes.is_empty():
        return rows
    for tag in weapon.classes:
        rows.append_array(bonus_rows_for_class(str(tag), int(counts.get(tag, 0))))
    return rows


## One class's every tier as rows. Split out so the card can put a separator
## between two classes' groups while the flattened `bonus_rows()` keeps the same
## order for callers that only need the lines.
static func bonus_rows_for_class(tag: String, count: int) -> Array:
    var rows: Array = []
    var tiers: Array = _tiers_for(tag, class_configs())
    var limits := thresholds()
    var reached := tier_for(count)
    var tier_count := mini(tiers.size(), limits.size())
    for i in tier_count:
        var tone := ItemCardRow.Tone.POSITIVE if i <= reached else ItemCardRow.Tone.MUTED
        _append_row(rows, "%s (%d)" % [tag, int(limits[i])],
                describe_tier(tiers[i]), tone)
    return rows


static func _append_row(rows: Array, label: String, value: String, tone: ItemCardRow.Tone) -> void:
    var row := ItemCardRow.new()
    row.kind = ItemCardRow.Kind.WEAPON
    row.label = label
    row.value = value
    row.tone = tone
    rows.append(row)


## "1 pierce, shots bounce to 1 more target": every number read from `tier`.
static func describe_tier(tier: Dictionary) -> String:
    var parts := PackedStringArray()
    for key in tier:
        var text := describe_bonus(str(key), tier[key])
        if not text.is_empty():
            parts.append(text)
    return ", ".join(parts)


## The player-facing sentence for one configured bonus. `value` is the tier's
## entry: a number for a stat, a dictionary for an effect.
static func describe_bonus(key: String, value) -> String:
    match key:
        "pierce":
            return "+%d pierce" % int(value)
        "bounce":
            var targets := int((value as Dictionary).get("max_bounces", 1))
            return "shots bounce to %d more target%s" % [targets, "" if targets == 1 else "s"]
        "double_shot_every":
            var every := int(value)
            return "every %s attack fires twice" % _ordinal(every)
        "critical_chance_increase":
            return "+%s crit chance" % _percent(value)
        "critical_multiplier_increase":
            return "+%s crit damage" % _percent(value)
        "attack_speed_increase":
            return "+%s attack speed" % _percent(value)
        "spread_reduction":
            return "-%s spread" % _percent(value)
        "area_size_increase":
            return "+%s area size" % _percent(value)
        "life_leech":
            return "+%s life leech" % _percent(value)
        "crit_explosion":
            var cfg := value as Dictionary
            return "crits explode for %s of the hit" % _percent(cfg.get("fraction", 0.0))
        "armor_shred":
            var cfg := value as Dictionary
            return "hits shred %s armor for %ss" % [
                ItemTooltip.format_value(cfg.get("amount", 0.0)),
                ItemTooltip.format_value(cfg.get("duration", 0.0))]
        "knockback":
            var cfg := value as Dictionary
            return "hits knock back at %s m/s" % ItemTooltip.format_value(cfg.get("strength", 0.0))
        "stun":
            var cfg := value as Dictionary
            return "hits stun for %ss" % ItemTooltip.format_value(cfg.get("duration", 0.0))
        "poison":
            var cfg := value as Dictionary
            return "hits poison (%s chance, %ss)" % [
                _percent(cfg.get("chance", 0.0)),
                ItemTooltip.format_value(cfg.get("duration", 0.0))]
        "poison_max_stacks":
            return "+%d max poison stacks" % int(value)
    return ""


static func _percent(value) -> String:
    return "%d%%" % roundi(float(value) * 100.0)


static func _ordinal(number: int) -> String:
    if number % 100 in [11, 12, 13]:
        return str(number) + "th"
    match number % 10:
        1:
            return str(number) + "st"
        2:
            return str(number) + "nd"
        3:
            return str(number) + "rd"
    return str(number) + "th"
