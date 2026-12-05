extends WeaponBonusPanel
class_name WeaponSetBonuses

## The small card beside a weapon tooltip or shop offer: every set tier the
## weapon's classes have, reached tiers green and the rest muted. The class
## counts themselves live in the weapon header, so this card holds only the
## bonus lines.
##
## Each class is its own group, separated by the same `HSeparator` the weapon
## card uses between its header and body, so a two-tag weapon reads as two sets
## instead of one long list.


## Fills and shows the card for `weapon` at `counts`. Returns false and stays
## hidden when the weapon has no classes or no configured tiers.
func show_for(weapon: BaseWeapon, counts: Dictionary) -> bool:
    if not is_node_ready():
        return false
    if weapon == null:
        return _show_bodies([])
    var bodies: Array = []
    for tag in weapon.classes:
        var rows := WeaponClasses.bonus_rows_for_class(str(tag), int(counts.get(tag, 0)))
        if not rows.is_empty():
            bodies.append(rows)
    return _show_bodies(bodies)
