extends BaseModifier

@export var shuriken_scene: PackedScene = preload("res://src/Scenes/SpinningShuriken.tscn")

var ignore_groups: Array[StringName] = []
@export var display_name: String = "Spinning Shurikens"
var modifier_meta := "spawned_by_SpinningShurikensModifier"
# Export so the value survives PackedScene.pack() if ever dynamically configured.
@export var trigger_event := "on_hit"# "on_hit" "on_kill"
## One of these clips plays for each direct hit that adds or refreshes a shuriken.
## Set in `SpinningShurikensModifier.tscn` (`src/Assets/sounds/spinning_shurikens/hit/`).
@export var hit_sounds: Array[AudioStream] = []
## Live shurikens, oldest first. A refresh moves the refreshed shuriken to the back.
var _shurikens: Array[SpinningShuriken] = []
## The orbit slot each live shuriken holds. A slot is the shuriken's place on the ring and
## stays with the shuriken until it expires.
var _slot_of: Dictionary = {}
## Angle of the whole ring in degrees. Every shuriken turns with it, so spacing holds.
var _spin := 0.0

func attachEventManager(em: Node):
    _cache_holder(em)
    ignore_groups = holder.get_groups().filter(func(g): return g != "damageable")
    _subscribe(trigger_event, Callable(self, "_on_trigger"))

func get_tooltip_stats() -> String:
    return "Shurikens hit for %d%% of item damage.\n+%d shurikens per stack." % [
        roundi(_damage_fraction() * 100.0), _shurikens_per_stack()]

func crit_section() -> String:
    return "modifiers.spinning_shurikens"

## Share of `item_damage` each shuriken deals; the tooltip turns it into a number.
func tooltip_item_damage_fraction() -> float:
    return _damage_fraction()

func _on_trigger(event: Dictionary):
    # Any direct hit makes a shuriken, a weapon's or an item's. The subscription already
    # skips this modifier's own hits and the hits it caused, so shurikens cannot multiply.
    var dc: DamageContext = event.get("damage_context")
    if dc == null or (dc.weapon == null and dc.item_effect == null):
        return
    call_deferred("_add_shuriken", Damage.causes_of(dc))

func _add_shuriken(causes: Array[BaseModifier]):
    var cap := _shurikens_per_stack() * _active_stacks()
    _shurikens = _living_shurikens()
    if _shurikens.size() >= cap:
        # At the cap, refresh the oldest shuriken and send it to the back of the queue, so
        # the next capped hit refreshes the next-oldest. Fast hits keep every shuriken alive.
        var oldest := _shurikens.pop_front() as SpinningShuriken
        oldest.life_left = _duration()
        _shurikens.append(oldest)
        return

    var shuriken: SpinningShuriken = shuriken_scene.instantiate()
    shuriken.orbit_center = holder
    shuriken.orbit_radius = _setting("orbit_radius", 0.3)
    # Read live: the item's stats can land before this effect attaches, so a value
    # cached from `on_stat_changes` would stay 0 until some stat changed.
    shuriken.damage = stats.get_stat("item_damage") * _damage_fraction() * stats.get_stat("damage")
    shuriken.ignore_groups = ignore_groups
    shuriken.hit_sounds = hit_sounds
    shuriken.event_manager = event_manager
    shuriken.source_modifier = self
    shuriken.causes = causes
    shuriken.life_left = _duration()
    shuriken.set_meta(modifier_meta, true)
    holder.add_child(shuriken)
    _shurikens.append(shuriken)

## Turn the ring and place every live shuriken on its slot. With `cap` slots the shurikens sit
## 360 / cap degrees apart: 2 slots are 180 apart, 4 are 90 apart.
func _process(delta: float) -> void:
    _spin = fposmod(_spin + _setting("orbit_speed", 180.0) * delta, 360.0)
    _shurikens = _living_shurikens()
    var cap := _shurikens_per_stack() * _active_stacks()
    _assign_slots(cap)
    for shuriken in _shurikens:
        shuriken.orbit_angle = _slot_of[shuriken] * 360.0 / cap + _spin

## Give every live shuriken a slot in 0..cap-1. A shuriken keeps its slot while it lives and
## the cap stays the same. A new shuriken, or one whose slot no longer exists, takes the
## free slot farthest from the others.
func _assign_slots(cap: int) -> void:
    var kept := {}
    var taken := {}
    for shuriken in _shurikens:
        if _slot_of.has(shuriken) and _slot_of[shuriken] < cap:
            kept[shuriken] = _slot_of[shuriken]
            taken[_slot_of[shuriken]] = true
    _slot_of = kept
    for shuriken in _shurikens:
        if not _slot_of.has(shuriken):
            var slot := maxi(_free_slot(cap, taken), 0)
            _slot_of[shuriken] = slot
            taken[slot] = true

## The free slot whose nearest taken slot is farthest around the ring. A new shuriken
## therefore lands opposite the others: with 4 slots, 2 shurikens take slots 0 and 2.
func _free_slot(cap: int, taken: Dictionary) -> int:
    var best := -1
    var best_gap := -1
    for slot in cap:
        if taken.has(slot):
            continue
        var gap := cap
        for other in taken:
            var apart := absi(slot - other)
            gap = mini(gap, mini(apart, cap - apart))
        if gap > best_gap:
            best = slot
            best_gap = gap
    return best

func _living_shurikens() -> Array[SpinningShuriken]:
    var living: Array[SpinningShuriken] = []
    for shuriken in _shurikens:
        if is_instance_valid(shuriken) and shuriken.life_left > 0.0:
            living.append(shuriken)
    return living

func _setting(key: String, fallback: float) -> float:
    return float(GameConfig.section("modifiers.spinning_shurikens").get(key, fallback))

func _shurikens_per_stack() -> int:
    return int(_setting("shurikens_per_stack", 2))

func _duration() -> float:
    return _setting("duration", 3.0)

func _damage_fraction() -> float:
    return _setting("damage_fraction", 0.5)
