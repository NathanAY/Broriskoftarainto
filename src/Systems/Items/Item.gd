extends Resource
class_name Item

@export var name: String
@export var description: String
@export var modifiers: Dictionary = {} # optional stat modifiers ex: {"damage": {"flat": 5}, "condition": "standing_still"}}
@export var effect_scene: Array [PackedScene] #optional, for special effects (explosions, spread shot, chain projectiles, crit)
@export var effect_scene_condition: Array[String] = [] # optional effect_scene condition. ex: "standing_still"
@export var condition_managers: Array[PackedScene] = [] # optional condition managers
## Rolled by `ItemFactory.apply_rarity()`. Hand-made `.tres` items stay COMMON.
@export var rarity: BaseWeapon.Rarity = BaseWeapon.Rarity.COMMON

## Fallbacks for the `items.rarity` block of `res://game_config.json`. Each list
## has one value per `BaseWeapon.Rarity`; what each means is in
## `docs/systems/game_config.md`.
const RARITY_DEFAULTS: Dictionary = {
    "weights": [60.0, 25.0, 10.0, 4.0, 1.0],
    "positive_multipliers": [1.0, 1.25, 1.5, 1.8, 2.2],
    "negative_multipliers": [1.0, 1.05, 1.1, 1.15, 1.25],
    "extra_positive_chance": [0.0, 0.35, 0.45, 0.55, 0.65],
    "extra_negative_chance": [0.2, 0.15, 0.1, 0.05, 0.02],
    "max_extra_lines": [0.0, 1.0, 2.0, 2.0, 3.0],
}

## The `key` list's entry for `item_rarity`, e.g. the legendary positive multiplier.
static func rarity_value(key: String, item_rarity: int) -> float:
    var values: Array = GameConfig.section("items.rarity").get(key, RARITY_DEFAULTS[key])
    return float(values[clampi(item_rarity, 0, values.size() - 1)])

## Relative roll weight of one rarity tier: its base `weights` entry times
## `1 + boost * tier`. `boost` bundles stage growth and the player's `luck`, so
## both raise the rarer tiers by the same rule. Common (tier 0) never moves.
##
## A negative boost (a luck curse) divides instead of multiplying, the same curve
## `enemy_spawn_rate` uses for losses: each point cuts less than the last and the
## factor never reaches 0, so a rare can always still roll. Multiplying a negative
## `boost` through would zero out every tier past common at luck -100%.
static func rarity_weight(item_rarity: int, boost: float) -> float:
    var factor := 1.0 + boost * item_rarity if boost >= 0.0 else 1.0 / (1.0 - boost * item_rarity)
    return maxf(0.0, rarity_value("weights", item_rarity) * factor)

## Stage growth and luck collapse into one `boost`: the extra share each higher
## tier's weight gains per step up the ladder, so `luck` and stage growth are the
## same dial (`+0.5` luck = one stage deeper at the default growth). The one
## implementation; the factory's roll and the tooltip's printed odds both call it.
static func rarity_boost(stage: int, luck: float) -> float:
    var growth := float(GameConfig.section("items.rarity").get("stage_weight_growth", 0.5))
    return growth * maxi(0, stage - 1) + luck

## Share (0-1) of rolls that land on `item_rarity` or above, for a given boost.
## The tooltip prints this so a luck item states the odds it actually buys.
static func rarity_odds_at_least(item_rarity: int, boost: float) -> float:
    var total := 0.0
    var at_or_above := 0.0
    for tier in range(BaseWeapon.Rarity.LEGENDARY + 1):
        var weight := rarity_weight(tier, boost)
        total += weight
        if tier >= item_rarity:
            at_or_above += weight
    return at_or_above / total if total > 0.0 else 0.0

## Damage this item's own effect (a shuriken, a reflected shot) has dealt in the current
## stage. Credited by `ItemHolder.credit_item_damage`, cleared by `reset_stage_damage`
## when the next stage starts, and kept through the shop like a weapon's.
var damage_this_stage: float = 0.0

func record_damage(amount: float) -> void:
    damage_this_stage += amount

func reset_stage_damage() -> void:
    damage_this_stage = 0.0

# Apply modifiers / effects to a holder (holder = Node that has "Stats" child)
func apply_to(holder: Node) -> void:
    if not holder:
        return
    var stats_node: Stats = holder.get_node_or_null("Stats")
    if stats_node and modifiers:
        stats_node.add_modifier(modifiers)
        # Spawn condition managers
    for cm_scene in condition_managers:
        var cm = cm_scene.instantiate()
        stats_node.add_condition_manager(cm)    

# Remove modifiers
func remove_from(holder: Node) -> void:
    if not holder:
        return
    var stats_node = holder.get_node_or_null("Stats")
    if stats_node and modifiers:
        stats_node.remove_modifier(modifiers)
    #todo remove condition manager too
