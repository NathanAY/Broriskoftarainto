extends Node
class_name ItemPriceAnalyzer

## Returns the shop cost of an offer: its type price (stat, buff/debuff, effect,
## weapon), times its rarity's positive multiplier, times the stage growth
## `1 + item_price_growth_per_stage * (stage - 1)`, rounded. Every number is in the
## `economy` block of `game_config.json`.


## `stage` 0 means the stage of the running game. `discount` is the buyer's
## `shop_discount` power (`Wallet.discount()`): the price is divided by
## `1 + discount`, so 1.0 halves it and each extra point buys less. A discounted
## price never drops below 1.
func get_price(resource: Resource, stage: int = 0, discount: float = 0.0) -> int:
    var price := float(_type_price(resource))
    if resource is Item:
        price *= Item.rarity_value("positive_multipliers", (resource as Item).rarity)
    elif resource is BaseWeapon:
        # Priced by the damage the rarity adds.
        price *= BaseWeapon.RARITY_DAMAGE_MULTIPLIERS[(resource as BaseWeapon).rarity]
    price = roundi(price * _stage_growth(stage))
    if discount == 0.0:
        return int(price)
    return maxi(1, roundi(price / (1.0 + discount)))


## The price by type alone: `min_item_price` times the type's multiplier. `get_price` scales it by rarity and stage.
func _type_price(resource: Resource) -> int:
    var multipliers: Dictionary = Wallet.config().get("type_price_multipliers", {})
    var type := "stat"
    if resource is BaseWeapon:
        type = "weapon"
    elif resource is Item:
        var item := resource as Item
        if ItemTooltip.is_buff_item(item) or ItemTooltip.is_debuff_item(item):
            type = "buff"
        elif ItemTooltip.has_effect_scene(item):
            type = "effect"
    return roundi(float(Wallet.config().get("min_item_price", 0)) * float(multipliers.get(type, 1.0)))


func _stage_growth(stage: int) -> float:
    if stage <= 0:
        stage = StageManager.stage_of(self)
    var growth := float(Wallet.config().get("item_price_growth_per_stage", 0.0))
    return 1.0 + growth * (stage - 1)


## Sell value: a ratio of the current shop price (`sell_ratio` when `ratio` is
## negative), never below 1. It is a ratio of the *discounted* price, so a
## discount plus resale can never turn buy-then-sell into a profit.
func get_sell_price(resource: Resource, ratio: float = -1.0, stage: int = 0, discount: float = 0.0) -> int:
    if ratio < 0.0:
        ratio = float(Wallet.config().get("sell_ratio", 0.5))
    return mini(maxi(1, roundi(get_price(resource, stage, discount) * ratio)), get_price(resource, stage, discount))
