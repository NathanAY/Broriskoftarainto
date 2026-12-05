extends WeaponBonusPanel
class_name WeaponRarityBonuses

## The small card beside a weapon tooltip or shop offer: every trait the
## weapon's `rarity_modifiers` declares, reached rarities green and the rest
## muted. It mirrors `WeaponSetBonuses`, so the two companion cards read as one
## kit.


## Fills and shows the card for `weapon`. Returns false and stays hidden when
## the weapon declares no rarity traits.
func show_for(weapon: BaseWeapon) -> bool:
    if not is_node_ready():
        return false
    if weapon == null:
        return _show_bodies([])
    var rows := WeaponBuiltinEffects.trait_rows(weapon)
    return _show_bodies([rows] if not rows.is_empty() else [])
