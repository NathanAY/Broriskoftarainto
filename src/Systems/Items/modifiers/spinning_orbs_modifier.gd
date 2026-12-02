extends BaseModifier

@export var orb_scene: PackedScene = preload("res://src/Scenes/OrbitingOrb.tscn")

var ignore_groups: Array[StringName] = []
@export var display_name: String = "Spinning Orbs"
var modifier_meta := "spawned_by_SpinningOrbsModifier"
# Export so the value survives PackedScene.pack() if ever dynamically configured.
@export var trigger_event := "on_hit"# "on_hit" "on_kill"
## One of these clips plays for each direct hit that adds or refreshes an orb.
## Set in `SpinningOrbsModifier.tscn` (`src/Assets/sounds/spinning_orbs/hit/`).
@export var hit_sounds: Array[AudioStream] = []
## Live orbs, oldest first. A refresh moves the refreshed orb to the back.
var _orbs: Array[SpinningOrb] = []
## The orbit slot each live orb holds. A slot is the orb's place on the ring and
## stays with the orb until it expires.
var _slot_of: Dictionary = {}
## Angle of the whole ring in degrees. Every orb turns with it, so spacing holds.
var _spin := 0.0

func attachEventManager(em: Node):
    _cache_holder(em)
    ignore_groups = holder.get_groups().filter(func(g): return g != "damageable")
    event_manager.subscribe(trigger_event, Callable(self, "_on_trigger"))

func get_tooltip_stats() -> String:
    return "Orbs hit for %d%% of item damage.\n+%d orbs per stack." % [
        roundi(_damage_fraction() * 100.0), _orbs_per_stack()]

func crit_section() -> String:
    return "spinning_orbs"

## Share of `item_damage` each orb deals; the tooltip turns it into a number.
func tooltip_item_damage_fraction() -> float:
    return _damage_fraction()

func _on_trigger(event: Dictionary):
    # Only a weapon's direct hit makes an orb: Damage.deal() emits on_hit only when
    # a weapon is behind the hit, so an orb's own damage never reaches this.
    var dc: DamageContext = event.get("damage_context")
    if dc == null or dc.weapon == null:
        return
    call_deferred("_add_orb")

func _add_orb():
    var cap := _orbs_per_stack() * _active_stacks()
    _orbs = _living_orbs()
    if _orbs.size() >= cap:
        # At the cap, refresh the oldest orb and send it to the back of the queue, so
        # the next capped hit refreshes the next-oldest. Fast hits keep every orb alive.
        var oldest := _orbs.pop_front() as SpinningOrb
        oldest.life_left = _duration()
        _orbs.append(oldest)
        return

    var orb: SpinningOrb = orb_scene.instantiate()
    orb.orbit_center = holder
    orb.orbit_radius = _setting("orbit_radius", 0.3)
    # Read live: the item's stats can land before this effect attaches, so a value
    # cached from `on_stat_changes` would stay 0 until some stat changed.
    orb.damage = stats.get_stat("item_damage") * _damage_fraction() * stats.get_stat("damage")
    orb.ignore_groups = ignore_groups
    orb.hit_sounds = hit_sounds
    orb.event_manager = event_manager
    orb.source_modifier = self
    orb.life_left = _duration()
    orb.set_meta(modifier_meta, true)
    holder.add_child(orb)
    _orbs.append(orb)

## Turn the ring and place every live orb on its slot. With `cap` slots the orbs sit
## 360 / cap degrees apart: 2 slots are 180 apart, 4 are 90 apart.
func _process(delta: float) -> void:
    _spin = fposmod(_spin + _setting("orbit_speed", 180.0) * delta, 360.0)
    _orbs = _living_orbs()
    var cap := _orbs_per_stack() * _active_stacks()
    _assign_slots(cap)
    for orb in _orbs:
        orb.orbit_angle = _slot_of[orb] * 360.0 / cap + _spin

## Give every live orb a slot in 0..cap-1. An orb keeps its slot while it lives and
## the cap stays the same. A new orb, or one whose slot no longer exists, takes the
## free slot farthest from the others.
func _assign_slots(cap: int) -> void:
    var kept := {}
    var taken := {}
    for orb in _orbs:
        if _slot_of.has(orb) and _slot_of[orb] < cap:
            kept[orb] = _slot_of[orb]
            taken[_slot_of[orb]] = true
    _slot_of = kept
    for orb in _orbs:
        if not _slot_of.has(orb):
            var slot := maxi(_free_slot(cap, taken), 0)
            _slot_of[orb] = slot
            taken[slot] = true

## The free slot whose nearest taken slot is farthest around the ring. A new orb
## therefore lands opposite the others: with 4 slots, 2 orbs take slots 0 and 2.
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

func _living_orbs() -> Array[SpinningOrb]:
    var living: Array[SpinningOrb] = []
    for orb in _orbs:
        if is_instance_valid(orb) and orb.life_left > 0.0:
            living.append(orb)
    return living

func _setting(key: String, fallback: float) -> float:
    return float(GameConfig.section("spinning_orbs").get(key, fallback))

func _orbs_per_stack() -> int:
    return int(_setting("orbs_per_stack", 2))

func _duration() -> float:
    return _setting("duration", 3.0)

func _damage_fraction() -> float:
    return _setting("damage_fraction", 0.5)
