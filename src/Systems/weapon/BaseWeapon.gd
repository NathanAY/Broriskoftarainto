# res://src/scripts/weapons/base_weapon.gd
extends Resource
class_name BaseWeapon

## Raised one step each time two identical weapons are combined
## (`WeaponHolder.combine`). Indexes both tables below.
enum Rarity { COMMON, UNCOMMON, RARE, EPIC, LEGENDARY }

## What `base_damage` is multiplied by at each rarity.
const RARITY_DAMAGE_MULTIPLIERS: Array[float] = [1.0, 1.3, 1.6, 1.9, 2.5]

## Border a weapon's icon tile gets per rarity: green, blue, violet, golden.
## Common is transparent, which `IconCard` reads as "leave the plain border".
const RARITY_COLORS: Array[Color] = [
    Color(0, 0, 0, 0),
    Color(0.35, 0.8, 0.35),
    Color(0.3, 0.55, 1.0),
    Color(0.66, 0.38, 0.95),
    Color(1.0, 0.8, 0.2),
]

@export var name: String
@export var description: String
## Weapon classes this weapon belongs to (Firearm, Precision, Spray, Brawl,
## Ward). Every equipped weapon counts once per tag toward its classes' set
## bonuses; see `WeaponClasses` and `docs/systems/weapons.md`.
@export var classes: Array[String] = []
@export var rarity: Rarity = Rarity.COMMON
@export var base_attack_speed: float = 1.0
@export var base_damage: float = 5.0
## The flat stats this weapon adds a share of to its damage: stat name -> ratio,
## e.g. `{"ranged_damage": 0.35}`. Usually one damage-type stat (`ranged_damage`,
## `melee_damage`, `area_damage`); a plain stat such as `armor` counts only the
## part above its default. Empty means no flat bonus at all (the boss weapons).
## The ratio is weapon data, like `base_damage`; see `docs/systems/weapons.md`.
@export var scaling: Dictionary = {}
## Chance a direct hit crits, as a fraction (0.15 = 15%). Zero means this weapon
## never crits: the holder's `critical_chance_increase` raises it, it does not add to it.
@export_range(0.0, 1.0, 0.01) var crit_chance: float = 0.0
## Damage multiplier of a crit (2.0 = double). The holder's `critical_multiplier_increase` raises it.
@export var crit_multiplier: float = 1.5
@export var modifiers: Dictionary = {}
## One entry per [enum Rarity] step, index 0 = common: the behaviour a weapon
## unlocks as it climbs. Each entry has the same `{effect: config}` shape as
## [member modifiers], and its numbers are a *delta* added on top of the base
## modifiers and every entry below the current rarity. An empty entry is no
## trait. Trait numbers are weapon data, like `base_damage`, so they live in the
## `.tres` rather than in `game_config.json`.
@export var rarity_modifiers: Array[Dictionary] = []
@export var target_selector: TargetSelector
@export var sprite: Texture2D    # assign in .tres
@export var sprite_offset: Vector2 = Vector2.ZERO  # for fine positioning if needed
## Per-weapon size multiplier for the drawn sprite, on top of the automatic
## fit to `AssetSizes.WEAPON_SPRITE`. 1.0 = default, 0.7 = 30% smaller.
@export_range(0.1, 3.0, 0.05) var sprite_scale: float = 1.0
## How far this weapon's sprite kicks backward along its aim line when it fires,
## in holder-local pixels. Purely visual: the sprite leaves its orbit slot for
## [member recoil_duration] seconds and eases home. It never moves the holder and
## never changes the shot's origin, because the kick starts after the shot is
## built. `0` on either field disables the effect.
@export var recoil_strength: float = 0.0
## Seconds a recoil kick takes to ease back to the orbit slot. A short value
## snaps (the SMG), a long one lumbers (the shotgun).
@export var recoil_duration: float = 0.0
@export var attack_sound: Array[Resource] = []
@export var hit_sound: Array[Resource] = []
@export var hit_sound_crit: Array[Resource] = []

## Clips used when a weapon has no `hit_sound` / `hit_sound_crit` of its own, and
## by projectiles with no weapon behind them (pickups, modifier-spawned shots).
const DEFAULT_HIT_SOUNDS: Array[AudioStream] = [
    preload("res://src/Assets/sounds/weapon/hit/sandback_punch/hit_impact_01.wav"),
    preload("res://src/Assets/sounds/weapon/hit/sandback_punch/hit_impact_02.wav"),
    preload("res://src/Assets/sounds/weapon/hit/sandback_punch/hit_impact_03.wav"),
    preload("res://src/Assets/sounds/weapon/hit/sandback_punch/hit_impact_04.wav"),
]
const DEFAULT_CRIT_SOUNDS: Array[AudioStream] = [
    preload("res://src/Assets/sounds/weapon/crit/ricochet_01.wav"),
    preload("res://src/Assets/sounds/weapon/crit/ricochet_02.wav"),
    preload("res://src/Assets/sounds/weapon/crit/ricochet_03.wav"),
    preload("res://src/Assets/sounds/weapon/crit/ricochet_04.wav"),
]

## Plays one random `hit_sound` for a landed hit, or a default clip when the
## weapon has none.
func play_hit_sound() -> void:
    SoundManager.play_random(hit_sound, DEFAULT_HIT_SOUNDS, 0, 0)

## Plays one random `hit_sound_crit` for a landed crit, or a default clip.
func play_hit_sound_crit() -> void:
    SoundManager.play_random(hit_sound_crit, DEFAULT_CRIT_SOUNDS, 0, 0)

## The default clip for a hit with no weapon behind it.
static func play_default_hit_sound(is_crit: bool) -> void:
    SoundManager.play_random(DEFAULT_CRIT_SOUNDS if is_crit else DEFAULT_HIT_SOUNDS, [], 0, 0)

## How far this weapon reaches, **in meters**. The unit the player is shown, so
## a `.tres` reads 1.0 rather than 300 and a designer can compare two weapons
## without converting. Convert at the point of use with [method get_range_px]
## rather than reading this field directly.
@export var weapon_range: float = 1.33

## [member weapon_range] in pixels - the only form the target selectors, the
## melee swing and the aura's radius take. A getter rather than a separate
## field so the number damage is measured against cannot drift from the number
## the tooltip prints.
func get_range_px() -> float:
    return Stats.meters_to_px(range_with(stats))

## Reach in meters as `holder_stats` sees it: the weapon's own `weapon_range`
## times the holder's `attack_range_multiplier`. Unequipped, there is no holder,
## so it is the authored number. An `AreaWeapon` also scales it with `area_size_multiplier`.
func range_with(holder_stats: Stats) -> float:
    if not is_instance_valid(holder_stats):
        return weapon_range
    return weapon_range * holder_stats.get_stat("attack_range_multiplier")

# --- tooltip contract --------------------------------------------------------
# `ItemTooltip.weapon_card_rows` owns the card's row format; a weapon only says
# *what* to show. Both hooks are virtual, so a new weapon surfaces its own
# numbers by overriding them here instead of `ItemTooltip` growing another
# `if weapon is ShotgunWeapon` branch.

## Extra `[label, value]` rows the card shows after the shared damage / range /
## attack-speed rows. Override and append for numbers only the subclass knows
## (a shotgun's pellet count). Keep it additive: call `super()` first.
func tooltip_details() -> Array:
    return []

## Whether the shared "Range" row applies. A contact weapon (Thorns) is driven
## by the holder's own hitbox rather than a reach, so it has no range to show.
func has_tooltip_range() -> bool:
    return true

## `base_damage` scaled by rarity - the weapon's own damage, and the number the
## card prints.
func rarity_damage() -> float:
    return base_damage * RARITY_DAMAGE_MULTIPLIERS[rarity]

## Two weapons combine when they are the same weapon at the same rarity and
## there is a rarity left to climb to. Identity is the name: an equipped weapon
## is a duplicate of its `.tres`, so it has no resource path to compare.
func can_combine_with(other: BaseWeapon) -> bool:
    return other != null and other != self and other.name == name \
            and other.rarity == rarity and rarity < Rarity.LEGENDARY

## Damage one swing deals: (rarity_damage() + scaling_bonus_with()) * damage.
##
## This is a getter rather than a cached field on purpose. `BaseWeapon` is a
## Resource, so a member initializer runs while the object is still bare -
## before Godot writes the `.tres` values into it. Seeding the field from
## `base_damage` there captured the *script default* (5.0) instead of the
## weapon's configured value, and nothing recomputed it until the first
## `on_stat_changes` event arrived. That made the first hit of a run deal the
## default damage while every hit after it dealt the real value.
##
## Computing on read also keeps damage correct for a weapon whose holder has no
## Stats yet: `apply_to` may not have run, and a stat that changes without an
## event can no longer leave a stale number behind.
##
## No leading underscore: every weapon subclass and `melee_weapon_node.gd` read
## this, and a getter-only member that this class never reads itself is reported
## as unused.
var current_damage: float:
    get:
        return damage_with(stats)

## Damage this weapon would deal held by `holder_stats` - also asked of a shop
## offer that is not equipped yet, so its tooltip can show the player's number.
func damage_with(holder_stats: Stats) -> float:
    if not is_instance_valid(holder_stats):
        return rarity_damage()
    if _holder_disarms_weapons():
        return 0.0
    # Clamped so a curse that drives a stat below zero never turns a hit into a heal.
    return maxf(0.0, (rarity_damage() + scaling_bonus_with(holder_stats)) * holder_stats.get_stat("damage"))

## The flat damage [member scaling] adds for `holder_stats`: each ratio times how
## far its stat sits above [method Stats.default_stat].
func scaling_bonus_with(holder_stats: Stats) -> float:
    if not is_instance_valid(holder_stats):
        return 0.0
    var total := 0.0
    for stat_name in scaling:
        var above_default := holder_stats.get_stat(stat_name) - Stats.default_stat(stat_name)
        total += float(scaling[stat_name]) * above_default
    return total

## Whether the holder this weapon is equipped on deals no weapon damage (the
## Artificer). A weapon not equipped yet has no holder, so its shop card shows
## the normal number.
func _holder_disarms_weapons() -> bool:
    if holder_ref == null:
        return false
    var owner_node := holder_ref.get_ref() as Node
    if owner_node == null:
        return false
    var weapon_holder := owner_node.get_node_or_null("WeaponHolder") as WeaponHolder
    return weapon_holder != null and weapon_holder.weapons_deal_no_damage

## The effect set this weapon has at `rarity_step`: [member modifiers] with every
## [member rarity_modifiers] entry up to it merged in as a delta. The traits of a
## lower rarity are always kept, so they stack.
func effective_modifiers_at(rarity_step: int) -> Dictionary:
    var result := modifiers.duplicate(true)
    var last := mini(rarity_step, rarity_modifiers.size() - 1)
    for step in range(last + 1):
        var entry = rarity_modifiers[step]
        if entry is Dictionary:
            _merge_effect_delta(result, entry)
    return result

## The effect set at this weapon's current rarity.
func effective_modifiers() -> Dictionary:
    return effective_modifiers_at(rarity)

## The sum of one numeric rarity trait, authored like an effect delta
## (`{"pellets": {"amount": 1}}`). Zero when the weapon has none. Used by a
## weapon whose per-rarity bonus is a number rather than a bound modifier.
func rarity_number(key: String) -> int:
    var config = effective_modifiers().get(key, {})
    if config is Dictionary:
        return int(config.get("amount", 0))
    return 0

## The next trait above this weapon's rarity, as `{rarity, entry}`, or `{}` when
## every trait is already unlocked. Rarities with an empty entry are skipped, so a
## card can name the trait the next combine actually unlocks rather than the next
## rarity the weapon merely passes through.
func next_trait() -> Dictionary:
    for step in range(rarity + 1, rarity_modifiers.size()):
        var entry = rarity_modifiers[step]
        if entry is Dictionary and not entry.is_empty():
            return {"rarity": step, "entry": entry}
    return {}

## Adds `delta` to `target` in place. A key present in both is merged field by
## field: numeric fields add, so a trait's "+1 pierce" is authored as `1` rather
## than as the resulting `3`, and that keeps the base number free to be rebalanced.
## Anything non-numeric is replaced; a key only in `delta` is copied.
static func _merge_effect_delta(target: Dictionary, delta: Dictionary) -> void:
    for key in delta:
        var incoming = delta[key]
        if target.has(key) and target[key] is Dictionary and incoming is Dictionary:
            var current: Dictionary = target[key]
            for field in incoming:
                var value = incoming[field]
                var existing = current.get(field)
                if existing is int and value is int:
                    current[field] = int(existing) + int(value)
                elif (existing is int or existing is float) and (value is int or value is float):
                    current[field] = float(existing) + float(value)
                else:
                    current[field] = value
        elif incoming is Dictionary:
            target[key] = (incoming as Dictionary).duplicate(true)
        else:
            target[key] = incoming

## Whether this weapon carries `tag` and therefore gains that class's set bonuses.
func has_class(tag: String) -> bool:
    return classes.has(tag)

## This weapon's share of one class bonus, summed over its tags. A Pistol is
## Firearm and Precision, so it reads both `weapon_class_firearm_*` and
## `weapon_class_precision_*`; a Fist reads only Precision and Brawl. A weapon
## with no tag gets 0, which is what keeps a mixed build from collecting a
## bonus its class does not earn.
func class_stat_with(holder_stats: Stats, bonus: String) -> float:
    if not is_instance_valid(holder_stats):
        return 0.0
    var total := 0.0
    for tag in classes:
        total += holder_stats.get_stat(WeaponClasses.stat_key(tag, bonus))
    return total

## Chance a direct hit crits, as `holder_stats` sees it: this weapon's own chance
## times (1 + the holder's `critical_chance_increase`) times its classes'
## increases. Also asked of a shop offer, so its card can show the player's number.
func crit_chance_with(holder_stats: Stats) -> float:
    if not is_instance_valid(holder_stats):
        return crit_chance
    var increase := holder_stats.get_stat("critical_chance_increase") \
            + class_stat_with(holder_stats, "critical_chance_increase")
    return crit_chance * (1.0 + increase)

## Damage multiplier of a crit, as `holder_stats` sees it: this weapon's own
## multiplier times (1 + the holder's `critical_multiplier_increase`) times its
## classes' increases.
func crit_multiplier_with(holder_stats: Stats) -> float:
    if not is_instance_valid(holder_stats):
        return crit_multiplier
    var increase := holder_stats.get_stat("critical_multiplier_increase") \
            + class_stat_with(holder_stats, "critical_multiplier_increase")
    return crit_multiplier * (1.0 + increase)

## Attacks per second held by `holder_stats`; the same number the fire timer uses.
func attack_speed_with(holder_stats: Stats) -> float:
    if not is_instance_valid(holder_stats):
        return base_attack_speed
    var speed := holder_stats.get_stat("attack_speed")
    return base_attack_speed * speed * (1.0 + class_stat_with(holder_stats, "attack_speed_increase"))

## Fire a second volley every Nth attack (0 = never). A class bonus; read by
## `_on_timeout` so it applies to every attack regardless of weapon subclass.
func double_shot_every_with(holder_stats: Stats) -> int:
    return int(class_stat_with(holder_stats, "double_shot_every"))

## Damage this weapon's direct hits have dealt in the current stage. It keeps its
## value through the shop and is cleared when the next stage starts
## (`StageManager.start_new_stage`), so the shop still shows the stage just fought.
var damage_this_stage: float = 0.0

## Credits a direct hit's damage. Called by `Damage.deal` only for hits a weapon landed.
func record_damage(amount: float) -> void:
    damage_this_stage += amount

## Starts the count over for a new stage.
func reset_stage_damage() -> void:
    damage_this_stage = 0.0

var _current_attack_speed

## Extra seconds this weapon's *first* shot waits beyond one normal fire cycle,
## so weapons equipped together do not all fire on the same frame. One
## `first_shot_stagger` step per slot on the holder (`_first_shot_stagger`). It
## only shifts the opening shot: `_start_timer` restores `wait_time` right after
## the longer countdown starts, so sustained fire is untouched. Zero for the first
## weapon on a holder, so a lone weapon starts exactly as it always did.
var _first_shot_delay: float = 0.0

## Attacks landed since `apply_to`, counted for the Firearm set bonus's
## "every Nth attack fires twice". Reset per equip so a combine or swap does not
## carry a half-finished cycle.
var _attack_count: int = 0

## Handle to the tween easing a recoil kick home. A Resource cannot create a
## tween, so the node owns it; this is only here so the next shot can kill it
## before restarting the kick from the orbit slot.
var _recoil_tween: Tween

var holder_ref: WeakRef
var stats: Stats
var event_manager: Node
var timer: Timer     # each weapon has its own firing timer
var sprite_node: Sprite2D  # visual instance of this weapon

# Bound built-in modifier nodes created from this weapon's `modifiers` dict.
# Owned by `WeaponBuiltinEffects`, which fills and clears it from outside this
# class - hence no leading underscore. GDScript reports an underscore-prefixed
# member that is never read *inside* its own class as unused, which this is not.
var bound_effect_nodes: Array[Node] = []

#groups to ignore (friendly fire)
var ignore_groups: Array = []

func apply_to(holder: Node) -> void:
    holder_ref = weakref(holder)
    event_manager = holder.get_node_or_null("EventManager")
    stats = holder.get_node_or_null("Stats")
    ignore_groups = holder.get_groups().filter(func(g): return g != "damageable")
    _attack_count = 0

    # create and start timer
    timer = Timer.new()
    timer.one_shot = false
    holder.add_child(timer) # attach to holder so it ticks
    timer.timeout.connect(_on_timeout)
    _update_timer_wait()
    # Stagger the opening volley by this weapon's slot, so several weapons equipped
    # in one frame do not all fire on the same frame. Slot 0 keeps no offset. The
    # step is a fraction of this weapon's own cycle, so the spread scales with its
    # cadence and is small next to a slow weapon's long wait (see
    # `_first_shot_stagger`).
    var weapon_holder := holder.get_node_or_null("WeaponHolder") as WeaponHolder
    var slot := weapon_holder.weapons.find(self) if weapon_holder else 0
    if slot > 0:
        _first_shot_delay = _first_shot_stagger() * float(slot) * timer.wait_time
    # A Timer only ticks once it is inside the scene tree, and calling start()
    # before that is an engine error rather than a deferred start. Weapons can be
    # equipped while their holder is still off-tree - buying in the shop builds
    # the character before it enters the phase - so in that case wait and start
    # from the tree instead. Starting immediately when the timer is already live
    # keeps the common path byte-for-byte as it was.
    #
    # The signal is the *timer's* own `tree_entered`, not the holder's: Godot
    # emits a parent's `tree_entered` before it recurses into the children, so a
    # handler on the holder would still see an off-tree timer and fail exactly as
    # before. Waiting on the timer itself cannot run early.
    if timer.is_inside_tree():
        _start_timer()
    else:
        timer.tree_entered.connect(_start_timer_when_holder_enters_tree, CONNECT_ONE_SHOT)

    if event_manager:
        event_manager.subscribe("on_stat_changes", Callable(self, "_on_stat_changes"))

    WeaponBuiltinEffects.attach_for_weapon(self, holder, event_manager)

## Deferred half of the timer start in `apply_to`, for a holder that was still
## off-tree when the weapon was equipped. One-shot, so it fires at most once.
func _start_timer_when_holder_enters_tree() -> void:
    if timer and is_instance_valid(timer):
        _start_timer()

## Starts the firing timer, holding the first shot back by [member _first_shot_delay].
##
## `Timer.start(time_sec)` waits `time_sec` for the first timeout **and writes
## `wait_time` to it**, which would slow every later shot too. Restoring `wait_time`
## immediately after keeps the longer first countdown while the timer reverts to
## the weapon's real cycle from the second shot on, so the offset never changes the
## sustained rate. Zero delay passes no argument, so a lone weapon starts the way
## it always did.
func _start_timer() -> void:
    if _first_shot_delay > 0.0:
        var cycle := timer.wait_time
        timer.start(cycle + _first_shot_delay)
        timer.wait_time = cycle
    else:
        timer.start()

## Share of one firing cycle each slot past the first adds to its first-shot wait,
## read from `game_config.json`. With 0.1 a six-weapon loadout spreads its opening
## volley over half a cycle.
func _first_shot_stagger() -> float:
    var stagger: float = GameConfig.section("weapons").get("first_shot_stagger", 0.1)
    return stagger

## Kicks this weapon's sprite backward along its aim line and eases it home over
## [member recoil_duration]. Called once per attack by `_on_timeout`, after the
## shot (or aura pulse) is built, so the kick is feel only: the projectile and the
## aura burst still start from the orbit slot.
##
## The backward direction is `-Vector2.RIGHT.rotated(rotation)` because `aim()`
## turns the node to face the target, so its local forward is the aim line. A
## plain `Sprite2D` (Thorns builds one with no texture) has nothing to kick.
func play_recoil() -> void:
    if recoil_strength <= 0.0 or recoil_duration <= 0.0:
        return
    var visual := sprite_node as WeaponVisual
    if visual == null or not is_instance_valid(visual) or visual.texture == null:
        return
    # A Tween only runs when bound to a node inside the tree, and a firing
    # weapon's visual always is. Off-tree (a shop preview) has nothing to animate.
    if not visual.is_inside_tree():
        return
    stop_recoil()
    var aim_dir := Vector2.RIGHT.rotated(visual.rotation)
    visual.position = visual.base_position - aim_dir * recoil_strength
    _recoil_tween = visual.create_tween()
    _recoil_tween.tween_property(visual, "position", visual.base_position, recoil_duration) \
            .set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

## Cancels a running recoil and puts the sprite back on its orbit slot. The holder
## calls this before re-laying the orbit, so a weapon added or removed mid-kick
## cannot leave the tween dragging the sprite to the old slot.
func stop_recoil() -> void:
    if _recoil_tween != null and _recoil_tween.is_valid():
        _recoil_tween.kill()
    _recoil_tween = null
    var visual := sprite_node as WeaponVisual
    if visual != null and is_instance_valid(visual):
        visual.position = visual.base_position

func remove_from(_holder: Node) -> void:
    WeaponBuiltinEffects.detach(self)

    # Cancel the deferred start if the weapon is removed before it ever reaches
    # the tree, otherwise this stays wired to a dead weapon.
    if timer and is_instance_valid(timer) \
            and timer.tree_entered.is_connected(_start_timer_when_holder_enters_tree):
        timer.tree_entered.disconnect(_start_timer_when_holder_enters_tree)

    if timer and is_instance_valid(timer):
        timer.stop()
        timer.queue_free()
    timer = null

    if _recoil_tween != null and _recoil_tween.is_valid():
        _recoil_tween.kill()
    _recoil_tween = null

    if sprite_node and is_instance_valid(sprite_node):
        sprite_node.queue_free()
    sprite_node = null

    if event_manager:
        event_manager.unsubscribe("on_stat_changes", Callable(self, "_on_stat_changes"))
    event_manager = null
    holder_ref = null

func get_holder() -> Node:
    return holder_ref.get_ref() if holder_ref and holder_ref.get_ref() else null

# --- runtime loop ---
func _on_timeout() -> void:
    var holder = get_holder()
    if not holder: return
    var weapon_holder := holder.get_node_or_null("WeaponHolder") as WeaponHolder
    if weapon_holder and weapon_holder.hold_fire:
        return

    var targets: Array[Node] = []
    if target_selector:
        targets = target_selector.find_targets(sprite_node, get_range_px(), holder)

    if targets.size() > 0:
        _attack_count += 1
        try_shoot(targets)
        # A class bonus can make every Nth attack a double volley. Counted here
        # rather than in a subclass so Pistol, SMG and Shotgun all share it.
        var every := double_shot_every_with(stats)
        if every > 0 and _attack_count % every == 0:
            try_shoot(targets)
        # After the shot is built, so the kick is feel only and never shifts the
        # projectile or aura burst away from the orbit slot.
        play_recoil()

func _update_timer_wait() -> void:
    if not timer: return
    _current_attack_speed = attack_speed_with(stats)
    if _current_attack_speed <= 0.001:
        _current_attack_speed = 0.001
    timer.wait_time = 1.0 / _current_attack_speed

func _on_stat_changes(_event) -> void:
    _update_timer_wait()

func aim() -> void:
    if not sprite_node or not is_instance_valid(sprite_node):
        return
    var holder = get_holder()
    if not holder: return

    var targets: Array[Node] = []
    if target_selector:
        targets = target_selector.find_targets(sprite_node, get_range_px(), holder)

    var dir: Vector2
    if targets.size() == 0:
        dir = _idle_direction(holder)
    else:
        dir = (targets[0].global_position - sprite_node.global_position).normalized()
    sprite_node.rotation = dir.angle()
    sprite_node.flip_v = dir.x < 0

## Where the weapon points with nothing to shoot at: straight the way the
## holder's body sprite faces (`flip_h` = left, the direction every movement
## behaviour writes), straight right when the holder has no such sprite.
func _idle_direction(holder: Node) -> Vector2:
    var body := holder.get_node_or_null("Node2D/Sprite2D") as Sprite2D
    return Vector2.LEFT if body != null and body.flip_h else Vector2.RIGHT

# --- abstract shoot ---
func try_shoot(_targets: Array[Node]) -> void:
    push_warning("BaseWeapon: try_shoot not implemented for %s" % name)
