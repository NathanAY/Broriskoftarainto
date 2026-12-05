# res://src/scripts/weapons/ShotgunWeapon.gd
extends ProjectileWeapon
class_name ShotgunWeapon

@export var pellet_count: int = 8
@export var spread_angle: float = 15.0

## The pellet count is what makes the shotgun read differently from the pistol,
## and nothing in the shared base stats carries it - so the subclass reports it.
func tooltip_details() -> Array:
    var details := super.tooltip_details()
    details.append(["Pellets", str(pellet_count_with())])
    return details

## `pellet_count` plus the weapon's rarity trait, authored as
## `{"pellets": {"amount": 1}}` in `rarity_modifiers`.
func pellet_count_with() -> int:
    return pellet_count + rarity_number("pellets")

func projectiles_per_attack() -> int:
    return pellet_count_with()

## This weapon's cone as `holder_stats` sees it, after the Spray set bonus.
func spread_with(holder_stats: Stats) -> float:
    return maxf(0.0, spread_angle * (1.0 - class_stat_with(holder_stats, "spread_reduction")))

func try_shoot(targets: Array[Node]) -> void:
    SoundManager.play_random(attack_sound, [], -20, 0.2)
    var dir = (targets[0].global_position - sprite_node.global_position).normalized()
    var spread := spread_with(stats)
    for i in range(pellet_count_with()):
        var p: Projectile = shoot_projectile(targets[0])
        var angle = deg_to_rad(randf_range(-spread, spread))
        var rotated = dir.rotated(angle)
        p.set_direction(rotated)
        p.damage = current_damage
        p.base_speed = randf_range(p.base_speed * 0.9, p.base_speed * 1.1)
