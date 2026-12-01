extends "res://src/Systems/Items/modifiers/regen_modifier.gd"

## Declared a COST so the card tints its effect line red. The behaviour itself is
## nothing special: a negative delta on the regen base, which routes through
## `Health.apply_damage` so the drain can kill and so armor / energy shield /
## death FX all still run.
@export var health_delta: float = -0.25  # flat HP lost per tick (-0.25 / 0.5s = -0.5 HP/s)

func _init():
    display_name = "Life Drain"
    effect_kind = EffectKind.COST

func _regen_stat_name() -> String:
    # The same stat as flat regen: the panel row is the character's net HP/s, and
    # this half is simply the negative contribution.
    return "flat_regen_per_second"

func _regen_per_second() -> float:
    return health_delta / interval

## Dynamic fragment so generated values are always shown, never stale static text.
func get_tooltip_stats() -> String:
    return "Loses %s health every second" % ItemTooltip.format_value(snappedf(absf(_regen_per_second()), 0.01))

func _health_delta_per_tick(_h: Health) -> float:
    return health_delta
