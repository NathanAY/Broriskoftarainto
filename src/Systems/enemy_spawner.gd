extends Node
class_name EnemySpawner

@export var character: Character
## Optional arena reference. Auto-resolved from the "arena" group in _ready.
## When no arena exists (scenes without ground), spawns stay unclamped.
@export var arena: Arena
## Keep spawn points this far from the arena edge (enemy body radius ~41px).
@export var arena_spawn_margin: float = 64.0
@export var spawn_interval = 1 # base seconds between spawn ticks at target population
@export var min_spawn_wait: float = 0.4 # fastest tick when arena is empty (strong builds stay in danger)
@export var max_spawn_wait: float = 4.0 # slowest tick when overpopulated (never boring, caps old 30s bug)
@export var max_alive_enemies: int = 100 # perf + weak-build protection: skip ticks above this
@export var base_target_enemy_count = 5 # initial target enemies per phase
@export var current_stage: int = 1
@export var spawn_active: bool = true

## Debug knob: scales how many monsters a wave fields, 1.0 being a normal run.
## `test/scenarios/debug_scenario_menu.gd` offers this range and hands the picked
## value to a scenario, which calls `set_spawn_multiplier()` on this spawner. The
## scale is kept here rather than at the call site so a wave can never be half
## scaled: population, batch and cadence all read it through the same helpers.
@export_range(0.1, 20.0, 0.1) var spawn_multiplier: float = 1.0

# Group spawning parameters
@export var group_size = 3  # number of enemies to spawn per group
@export var group_spawn_radius = 120.0  # radius within which group members spawn around center
@export var group_spawn_interval = 0.15  # delay between spawning enemies within a group
@export var min_groups_per_spawn = 1  # minimum number of groups to spawn at once
@export var max_groups_per_spawn = 2  # maximum number of groups to spawn at once (randomized)
@export var use_group_spawning = true  # toggle between single spawn and group spawn mode
## The enemy types this wave can spawn. Each row names a scene, how likely it is
## to come up, and the stage it unlocks on. An empty table falls back to
## `fallback_enemy_scene`, so a scene that forgot to fill it still spawns.
@export var spawn_table: Array[EnemySpawnEntry] = []
## Spawned when the table is empty or every row is still locked behind its stage.
@export var fallback_enemy_scene: PackedScene = preload("res://src/Systems/enemies/Enemy.tscn")
## Keep spawned enemies at least this far apart from each other (any two alive
## enemies at spawn time). Enemy body diameter is ~82 (radius 41), so 90 leaves
## a small gap instead of spawning buddies that immediately shove each other.
@export var min_spawn_separation: float = 90.0
## How many candidate spots to try before falling back to the last candidate,
## so spawning never deadlocks when a packed arena wall forces overlaps.
@export var max_spawn_attempts: int = 12

## Seconds a teleport effect plays on the spot before the enemy appears there.
## 0 spawns instantly.
@export var spawn_telegraph_time: float = SpawnPortal.DEFAULT_DURATION

var enemiesNode: Node = null
## Spots whose teleport effect is still playing. They count as alive and as
## taken, so the telegraph delay cannot cause overshoot or overlapping spawns.
var _pending_spawns: Array[Vector2] = []
var modifiers: Array = []
## The stage's rolled roster (see `_stage_roster()`) and what it was rolled for.
var _roster: Array[EnemySpawnEntry] = []
var _roster_stage: int = -1
var _roster_table_size: int = -1
var target_enemy_count: int
var spawn_timer: Timer = null

## Bounds of the debug multiplier, mirrored by the range on `spawn_multiplier`.
## `set_spawn_multiplier()` clamps to them so a value from the debug picker
## cannot push the arena past what `max_alive_enemies` scaling can cover.
const MIN_SPAWN_MULTIPLIER := 0.1
const MAX_SPAWN_MULTIPLIER := 20.0

## `role` values in `enemies.rarity`, and the group the spawner puts specials in so
## it can count how many are alive.
const ROLE_HORDE := "horde"
const ROLE_SPECIAL := "special"
const SPECIAL_GROUP := "special_enemies"

func _ready():
    spawn_timer = Timer.new()
    spawn_timer.wait_time = spawn_interval
    spawn_timer.one_shot = false
    spawn_timer.timeout.connect(_on_spawn_timer_timeout)
    add_child(spawn_timer)
    add_to_group("enemy_spawner") # enemies that must leave with the wave look it up
    spawn_timer.start()
    enemiesNode = get_node("../../Nodes/Enemies")
    target_enemy_count = scaled_target_enemy_count()
    if arena == null:
        arena = get_tree().get_first_node_in_group("arena") as Arena
    for c in get_children():
        if c.has_method("attach_to_enemy"):
            modifiers.append(c)

## Sets the debug multiplier and re-sizes the wave that is already running. The
## picker hands its value over after `Game.tscn` has booted, so the export alone
## would arrive too late: `StageManager._ready()` has already called
## `start_wave()`, and the first tick lands about a second later.
func set_spawn_multiplier(value: float) -> void:
    spawn_multiplier = clampf(value, MIN_SPAWN_MULTIPLIER, MAX_SPAWN_MULTIPLIER)
    target_enemy_count = scaled_target_enemy_count()


## The scale every wave size and cadence helper reads: the debug multiplier times
## the player's `enemy_spawn_rate` factor. The wave target is re-sized in
## `start_wave()`, so a stat bought in the shop lands next wave.
func effective_spawn_multiplier() -> float:
    var rate := 0.0
    if is_instance_valid(character) and character.stats != null:
        rate = character.stats.get_stat("enemy_spawn_rate")
    return spawn_multiplier * spawn_rate_factor(rate)


## A positive rate adds linearly (+0.5 = 1.5x). A negative one divides
## hyperbolically, `1 / (1 + |rate|)`, so stacking reductions has diminishing
## returns (-1.0 halves the wave, -3.0 quarters it) and never reaches zero. The
## result never drops below `enemy_spawn_rate.min_multiplier`.
static func spawn_rate_factor(rate: float) -> float:
    var factor := 1.0 + rate if rate >= 0.0 else 1.0 / (1.0 - rate)
    var floor_factor := float(GameConfig.section("enemies.spawn_rate").get("min_multiplier", 0.05))
    return maxf(floor_factor, factor)


## How many monsters should be alive in this wave. Floored at one, so a sub-1x
## multiplier means a trickle rather than an empty arena: `StageManager` only
## ends a phase once the arena is empty, so a phase that never fields anything
## would never end.
func scaled_target_enemy_count() -> int:
    # `base_target_enemy_count` is an untyped export, so the sum is a Variant and
    # has to be named before it can be typed.
    var wave_size: int = base_target_enemy_count + current_stage - 1
    return maxi(1, roundi(float(wave_size) * effective_spawn_multiplier()))


## The alive-enemy ceiling, scaled. `max_alive_enemies` is left as the 1.0 value
## so turning the multiplier up and back down cannot compound, and never below
## the wave target, or the cap would fight the size the spawner is aiming for.
func max_alive_for_multiplier() -> int:
    var cap_at_1x := maxi(max_alive_enemies, scaled_target_enemy_count())
    return maxi(cap_at_1x, roundi(float(cap_at_1x) * effective_spawn_multiplier()))


## Monsters one spawned group holds. Floored at one, for the same reason
## `scaled_target_enemy_count()` is.
func scaled_group_size() -> int:
    return maxi(1, roundi(float(group_size) * group_stage_factor() * effective_spawn_multiplier()))


## What every group cap is multiplied by on this stage: it gains
## `enemies.groups.group_growth_per_step` of its own size per
## `enemies.groups.stages_per_step` stages reached, so a big type grows by more
## members than a small one (0 steps turns the growth off).
func group_stage_factor() -> float:
    var groups := GameConfig.section("enemies.groups")
    var step := int(groups.get("stages_per_step", 5))
    if step <= 0:
        return 1.0
    return 1.0 + float(groups.get("group_growth_per_step", 1.0)) * floorf(float(current_stage - 1) / step)


## Tick-rate factor of the current stage (`enemies.groups.interval_speedup_per_stage`
## per stage past the first), so later stages spawn groups more often.
func stage_speedup() -> float:
    var per_stage := float(GameConfig.section("enemies.groups").get("interval_speedup_per_stage", 0.05))
    return 1.0 + per_stage * float(maxi(current_stage - 1, 0))


## How many groups a single tick may add, scaled. Returned as `[lowest, highest]`
## rather than sampled here, because the pair is also what `spawn_budget()` needs
## to price a tick. `randi_range` needs a sane pair, so the bounds can only ever
## be pushed apart, never crossed.
func scaled_groups_per_tick() -> Array[int]:
    var lowest := maxi(1, roundi(float(min_groups_per_spawn) * effective_spawn_multiplier()))
    var highest := maxi(lowest, roundi(float(max_groups_per_spawn) * effective_spawn_multiplier()))
    return [lowest, highest]


## How many enemies the next tick is allowed to add, or 0 when nothing should.
##
## Two caps, and both matter. The first is the scaled batch size, so 0.1x and
## 20x change how much a tick carries. The second is how far the arena still is
## short of the wave target, and it is what stops 20x from dumping its whole
## budget at once: the alive-enemy ceiling is only checked *before* a tick, so a
## tick is free to overshoot by up to `unscaled_batch` - exactly the overshoot an
## ordinary spawner already allows, which is also why this returns the shipped
## batch unchanged at 1.0.
func spawn_budget() -> int:
    if enemiesNode == null:
        return 0
    if not use_group_spawning:
        return 1
    var unscaled_batch: int = roundi(float(group_size) * group_stage_factor()) * max_groups_per_spawn
    var scaled_batch := scaled_group_size() * scaled_groups_per_tick()[1]
    var deficit := maxi(target_enemy_count - _alive_count(), 0)
    return mini(scaled_batch, unscaled_batch + deficit)


## Spawn cadence under the multiplier. A 20x wave has to reach a much larger
## population than a 1x one, and a 0.1x wave has to space its single monsters
## out - without this the two ends of the range differ only in how crowded the
## arena gets, and every value below 1x would behave identically.
func scaled_spawn_interval() -> float:
    return spawn_interval / (effective_spawn_multiplier() * stage_speedup())


func scaled_min_spawn_wait() -> float:
    return min_spawn_wait / (effective_spawn_multiplier() * stage_speedup())


func scaled_max_spawn_wait() -> float:
    return max_spawn_wait / effective_spawn_multiplier()


func _on_spawn_timer_timeout():
    if spawn_active:
        if _alive_count() >= max_alive_for_multiplier():
            # Over cap: skip this tick to save perf / protect weak builds.
            spawn_timer.wait_time = scaled_max_spawn_wait()
            spawn_timer.start()
            return
        if use_group_spawning:
            spawn_enemy_group()
        else:
            spawn_enemy()
        _adjust_spawn_rate()
    else:
        # Stop spawning after phase time
        spawn_timer.stop()

## Watchdog: if the player clears the arena mid-tick, shorten a long pending
## wait so empty-arena downtime never exceeds the stage-scaled refill delay.
func _process(_delta: float) -> void:
    if not spawn_active:
        return
    if enemiesNode == null or spawn_timer == null:
        return
    if spawn_timer.is_stopped():
        return
    if _alive_count() == 0:
        # Divided like `scaled_spawn_interval()`: a 0.1x wave wants the refill
        # to be *slower*, which is the opposite of what a faster tick would do.
        var refill := get_empty_refill_delay() / effective_spawn_multiplier()
        if spawn_timer.time_left > refill:
            spawn_timer.wait_time = refill
            spawn_timer.start()

## Picks the scene for the next enemy out of the spawn table.
##
## A row is open once the current stage has reached its `min_stage`, so the roster
## widens as the run goes on rather than every type showing up in wave one.
## The open rows are drawn by weight - a row with no weight never comes up -
## and a table that is empty, or one whose every row is still locked, falls
## back to `fallback_enemy_scene`.
func pick_enemy_scene() -> PackedScene:
    var entry := pick_spawn_entry()
    return entry.scene if entry != null else fallback_enemy_scene


## The row the next enemy is drawn from, or null when the table is empty (or
## every row is still locked), in which case the spawner uses
## `fallback_enemy_scene`. The scene-only wrapper above is what most callers
## want; this one is for the pack and elite fields, which live on the row.
func pick_spawn_entry() -> EnemySpawnEntry:
    var roster := _stage_roster()
    if roster.is_empty():
        return null
    var hordes := _rows_with_role(roster, ROLE_HORDE)
    var specials := _rows_with_role(roster, ROLE_SPECIAL)
    if specials.is_empty():
        return _weighted_draw(hordes)
    if hordes.is_empty():
        return _weighted_draw(specials)
    var share := float(GameConfig.section("enemies.roles").get("special_share", 0.3))
    if _special_alive_count() < max_specials_alive() and randf() < share:
        return _weighted_draw(specials)
    return _weighted_draw(hordes)


## How many specials may be alive at once: `special_alive_base` plus
## `special_alive_per_stage` for every stage past the first.
func max_specials_alive() -> int:
    var roles := GameConfig.section("enemies.roles")
    return int(roles.get("special_alive_base", 2)) + int(roles.get("special_alive_per_stage", 1)) * maxi(current_stage - 1, 0)


func _special_alive_count() -> int:
    return get_tree().get_nodes_in_group(SPECIAL_GROUP).size() if is_inside_tree() else 0


## "horde" or "special", from the row's `role` in `enemies.rarity`. A scene the
## config does not list is a horde enemy.
func _role(entry: EnemySpawnEntry) -> String:
    return str(_rarity(entry).get("role", ROLE_HORDE))


func _rows_with_role(rows: Array[EnemySpawnEntry], role: String) -> Array[EnemySpawnEntry]:
    var matching: Array[EnemySpawnEntry] = []
    for entry in rows:
        if _role(entry) == role:
            matching.append(entry)
    return matching


## One weighted draw from `rows`, which must not be empty.
func _weighted_draw(rows: Array[EnemySpawnEntry]) -> EnemySpawnEntry:
    var total := 0.0
    for entry in rows:
        total += _entry_weight(entry)
    var roll := randf() * total
    for entry in rows:
        roll -= _entry_weight(entry)
        if roll <= 0.0:
            return entry
    return rows[rows.size() - 1]


## Rows that are unlocked and weigh something at the current stage.
func _open_rows() -> Array[EnemySpawnEntry]:
    var open: Array[EnemySpawnEntry] = []
    for entry in spawn_table:
        if entry == null or entry.scene == null:
            continue
        if current_stage < entry.min_stage or _entry_weight(entry) <= 0.0:
            continue
        open.append(entry)
    return open


## Most distinct types of one role (`ROLE_HORDE` / `ROLE_SPECIAL`) a stage may
## field (`enemies.roles` in the config).
func max_types_for_role(role: String) -> int:
    var roles := GameConfig.section("enemies.roles")
    var key := "%s_types_stage_1" % role if current_stage <= 1 else "%s_types" % role
    return maxi(1, int(roles.get(key, 2)))


## The rows this stage draws from, rolled once per stage so the arena is not a
## zoo. Each role fills its own slots, so every stage has a horde type and (when
## the table has one open) a special type. The horde's heaviest row is always
## in; special slots are drawn purely by weight.
func _stage_roster() -> Array[EnemySpawnEntry]:
    if _roster_stage == current_stage and _roster_table_size == spawn_table.size() and not _roster.is_empty():
        return _roster
    var open := _open_rows()
    var roster: Array[EnemySpawnEntry] = []
    roster.append_array(_roll_role(_rows_with_role(open, ROLE_HORDE), max_types_for_role(ROLE_HORDE), true))
    roster.append_array(_roll_role(_rows_with_role(open, ROLE_SPECIAL), max_types_for_role(ROLE_SPECIAL), false))
    _roster = roster
    _roster_stage = current_stage
    _roster_table_size = spawn_table.size()
    return _roster

## Picks up to `limit` of `rows`: the heaviest first when `heaviest_first`, the
## rest drawn by weight.
func _roll_role(rows: Array[EnemySpawnEntry], limit: int, heaviest_first: bool) -> Array[EnemySpawnEntry]:
    var picked: Array[EnemySpawnEntry] = []
    var pool := rows.duplicate()
    if heaviest_first and not pool.is_empty():
        var heaviest: EnemySpawnEntry = pool[0]
        for entry in pool:
            if _entry_weight(entry) > _entry_weight(heaviest):
                heaviest = entry
        picked.append(heaviest)
        pool.erase(heaviest)
    while picked.size() < limit and not pool.is_empty():
        var drawn := _weighted_draw(pool)
        picked.append(drawn)
        pool.erase(drawn)
    return picked


## The `enemies.rarity` block of `game_config.json` for a row's scene, keyed by the
## scene's file name. An unlisted scene is a common enemy: nothing changes.
func _rarity(entry: EnemySpawnEntry) -> Dictionary:
    if entry == null or entry.scene == null:
        return {}
    var key := entry.scene.resource_path.get_file().get_basename()
    return GameConfig.section("enemies.rarity").get(key, {})


## Spawn weight from the config's `weight`; a scene it does not list weighs 1.
func _entry_weight(entry: EnemySpawnEntry) -> float:
    return float(_rarity(entry).get("weight", 1.0))


func spawn_enemy_group():
    if not character or not spawn_active:
        return

    var budget := spawn_budget()
    if budget <= 0:
        return

    var groups_per_tick := randi_range(scaled_groups_per_tick()[0], scaled_groups_per_tick()[1])
    var spawned := 0
    for i in range(groups_per_tick):
        if spawned >= budget:
            break
        # One row per group, so a pack arrives together rather than being split
        # across draws.
        var entry := pick_spawn_entry()
        # Read after the previous group's members were reserved as pending, so a
        # second group in the same tick sees the room the first one used.
        var wanted := group_size_for(entry)
        # Choose a center point for this group
        var character_position: Vector2 = character.global_position
        var group_center_angle = randf_range(0, TAU)
        var group_center_radius = 500.0
        var group_center = clamp_spawn_position(character_position + Vector2(cos(group_center_angle), sin(group_center_angle)) * group_center_radius)

        # Spawn enemies within the group
        var reserved: Array = [group_center]
        var in_this_group := mini(wanted, budget - spawned)
        for j in range(in_this_group):
            # The wave can end (the debug skip, a phase change) while a group is
            # still being staggered in; the rest of the group belongs to it too.
            if not spawn_active:
                return
            var spawn_position = _pick_spawn_position(func() -> Vector2:
                var angle = randf_range(0, TAU)
                var radius = randf_range(0, group_spawn_radius)
                return group_center + Vector2(cos(angle), sin(angle)) * radius
            , reserved)
            reserved.append(spawn_position)
            _spawn_from_entry(entry, spawn_position)

            # Stagger spawning within the group. Divided like
            # `scaled_spawn_interval()`, so a 20x wave does not take half a
            # minute to walk 60 monsters into the arena.
            spawned += 1
            if j < in_this_group - 1:
                await get_tree().create_timer(group_spawn_interval / effective_spawn_multiplier()).timeout

func spawn_enemy():
    if not character or not spawn_active:
        return

    var entry := pick_spawn_entry()
    var pack := _pack_size(entry)
    var character_position: Vector2 = character.global_position
    var reserved: Array = []
    for i in range(pack):
        var spawn_position = _pick_spawn_position(func() -> Vector2:
            var angle = randf_range(0, TAU)
            return character_position + Vector2(cos(angle), sin(angle)) * 500.0
        , reserved)
        reserved.append(spawn_position)
        _spawn_from_entry(entry, spawn_position)


## How many enemies the next group of `entry` holds. A pack row always spawns its
## whole pack. Any other row spawns as many as the arena has room for under the
## wave target, capped by that type's `group_max` (`enemies.rarity`, falling back to
## `group_size`) and never below one. So a build that clears fast has a big
## deficit and gets full hordes, a crowded arena gets single spawns, and a
## special with a small `group_max` never arrives in a horde.
func group_size_for(entry: EnemySpawnEntry) -> int:
    var pack := _pack_size(entry)
    if pack > 1:
        return pack
    var base_cap := int(_rarity(entry).get("group_max", group_size))
    var cap := maxi(1, roundi(float(base_cap) * group_stage_factor() * effective_spawn_multiplier()))
    return clampi(target_enemy_count - _alive_count(), 1, cap)


## How many bodies one draw of `entry` spawns. The fallback scene has no row, so
## it is always a pack of one.
func _pack_size(entry: EnemySpawnEntry) -> int:
    return maxi(entry.pack_size, 1) if entry != null else 1


## Enemies in the arena plus those still teleporting in.
func _alive_count() -> int:
    var alive := _pending_spawns.size()
    if enemiesNode != null:
        alive += enemiesNode.get_child_count()
    return alive


## Instantiates one enemy from `entry`, applies the spawner's modifiers, the
## row's elite scaling and the stage's phase scaling, then adds it to the shared
## enemy container and points it at the player. Both spawn paths go through
## here so a pack member and a lone spawn cannot drift apart. With a telegraph
## time the enemy only appears after the teleport effect has played, so callers
## must not rely on it existing when this returns.
func _spawn_from_entry(entry: EnemySpawnEntry, spawn_position: Vector2) -> Enemy:
    if spawn_telegraph_time > 0.0:
        _pending_spawns.append(spawn_position)
        SpawnPortal.play(enemiesNode.get_parent(), spawn_position, spawn_telegraph_time)
        await get_tree().create_timer(spawn_telegraph_time).timeout
        _pending_spawns.erase(spawn_position)
        if not is_instance_valid(enemiesNode) or not enemiesNode.is_inside_tree():
            return null
        # The wave ended while this enemy was still teleporting in. The boss
        # phase (or shop) it would land in does not own it.
        if not spawn_active:
            return null
    # The character can die during the telegraph (or between a group's staggered
    # spawns). Modifiers take it as a typed argument, so a freed one is a hard error.
    if not is_instance_valid(character):
        return null
    var scene: PackedScene = entry.scene if entry != null else fallback_enemy_scene
    var enemy := scene.instantiate() as Enemy
    enemy.global_position = spawn_position
    for mod in modifiers:
        mod.attach_to_enemy(enemy, character)
    _apply_rarity_health(enemy, entry)
    _apply_elite_scaling(enemy, entry)
    _apply_stage_scaling(enemy)
    if _role(entry) == ROLE_SPECIAL:
        enemy.add_to_group(SPECIAL_GROUP)
    enemiesNode.add_child(enemy)
    enemy.set_target_position(character)
    return enemy


## Special enemies are rarer but tougher: the config's `base_health` for the
## row's scene replaces the health in the enemy's Stats node, before elite and
## stage scaling. A scene with no `base_health` keeps its own.
func _apply_rarity_health(enemy: Node, entry: EnemySpawnEntry) -> void:
    var rarity := _rarity(entry)
    var stats = enemy.get_node_or_null("Stats")
    if stats and rarity.has("base_health"):
        stats.set_base_stat("health", float(rarity["base_health"]))


## Applies a row's elite multipliers once the run has reached its
## `elite_min_stage`. The tint goes on the visual container rather than the
## sprite: `HitFlashManager` tweens the sprite's own modulate and resets it to
## white on every hit, which would wipe an elite's colour the first time it is
## struck.
func _apply_elite_scaling(enemy: Node, entry: EnemySpawnEntry) -> void:
    if entry == null or entry.elite_min_stage <= 0 or current_stage < entry.elite_min_stage:
        return
    var stats = enemy.get_node_or_null("Stats")
    if stats:
        stats.set_base_stat("health", stats.stats["health"] * entry.elite_health_multiplier)
        stats.set_base_stat("damage", stats.stats["damage"] * entry.elite_damage_multiplier)
    var visual := enemy.get_node_or_null("Node2D") as CanvasItem
    if visual != null:
        visual.modulate = entry.elite_tint

## Clamp a spawn point inside the arena (no-op when no arena is present,
## so scenes without ground keep the old ring-around-character behavior).
func clamp_spawn_position(pos: Vector2) -> Vector2:
    if arena == null or not is_instance_valid(arena):
        return pos
    return arena.clamp_to_arena(pos, arena_spawn_margin)

## Ask `candidate` for spots until one keeps `min_spawn_separation` from every
## alive enemy and every reserved point of the current spawn batch. Falls back
## to the last candidate after `max_spawn_attempts` so a packed arena wall can
## never make a spawn silently drop. Candidates are clamped to the arena.
func _pick_spawn_position(candidate: Callable, reserved: Array) -> Vector2:
    var chosen: Vector2 = clamp_spawn_position(candidate.call())
    for attempt in max_spawn_attempts:
        chosen = clamp_spawn_position(candidate.call())
        if not _is_too_close_to_any(chosen, reserved):
            return chosen
    return chosen

func _is_too_close_to_any(pos: Vector2, reserved: Array) -> bool:
    var min_dist_sq := min_spawn_separation * min_spawn_separation
    for other in reserved + _pending_spawns:
        if pos.distance_squared_to(other) < min_dist_sq:
            return true
    if enemiesNode != null:
        for enemy in enemiesNode.get_children():
            if enemy is Node2D:
                if pos.distance_squared_to((enemy as Node2D).global_position) < min_dist_sq:
                    return true
    return false


func _apply_stage_scaling(enemy: Node) -> void:
    var stats = enemy.get_node_or_null("Stats")
    if not stats:
        return
    # Scale only by phase
    stats.set_base_stat("health", stats.stats["health"] * (1.0 + health_bonus(current_stage)))
    stats.set_base_stat("damage",
        stats.stats["damage"] * damage_multiplier(current_stage) * damage_dealt_multiplier())


## The factor every enemy and boss damage stat is multiplied by at `stage`. Each
## stage past the first multiplies by the same step, so the curve is geometric:
## with `damage_growth_per_stage` 0.2 it is 1.0, 1.2, 1.44, 1.728, ... Shared by
## `BossSpawner`, so bosses and enemies follow one curve.
static func damage_multiplier(stage: int) -> float:
    var step := 1.0 + float(GameConfig.section("enemies.scaling")["damage_growth_per_stage"])
    return pow(step, maxi(stage - 1, 0))


## How much of its own number an enemy's hit lands, as a fraction. Every attack an
## enemy makes - contact, a gun, a boss coin or attack - has this baked into its
## `damage` stat when the enemy is created, so the roster is softened in one place
## instead of in each weapon `.tres`. `game_config.json` `enemies.scaling`
## (`0.5` = enemies deal half). Because it is the enemy's own stat, a weapon the
## roster shares with the player (`Thorns`, `Pistol`) is untouched for the player.
static func damage_dealt_multiplier() -> float:
    return float(GameConfig.section("enemies.scaling").get("damage_dealt_multiplier", 1.0))


## Bakes [method damage_dealt_multiplier] into an enemy's `damage` stat. Call it
## exactly once per enemy, at creation. The spawner and boss spawner fold it into
## the stage scaling they already apply; the paths that create an enemy with no
## stage scaling (hatchling, egg, boss adds) call this directly. A split child
## inherits the parent's already-scaled stat and must not call it again.
static func apply_damage_dealt_multiplier(enemy: Node) -> void:
    var stats = enemy.get_node_or_null("Stats")
    if stats != null:
        stats.set_base_stat("damage", stats.stats["damage"] * damage_dealt_multiplier())


## The fraction of its own health an enemy gains at `stage` (0.2 = +20%). The
## `enemies.scaling` config gives a pattern that repeats every `pattern.size()`
## stages, so hard and easy stages alternate (a sawtooth), plus a step added once
## per finished cycle so each cycle's peak is higher than the last. Static, so
## `TreeSpawner` scales its trees by the same curve.
static func health_bonus(stage: int) -> float:
    var scaling := GameConfig.section("enemies.scaling")
    var pattern: Array = scaling.get("health_bonus_pattern", [0.0])
    if pattern.is_empty():
        return 0.0
    var index := maxi(stage - 1, 0)
    var cycles := floori(float(index) / pattern.size())
    return float(pattern[index % pattern.size()]) + float(scaling.get("health_bonus_cycle_step", 0.0)) * cycles

func _adjust_spawn_rate():
    var current_enemies = _alive_count()
    if current_enemies == 0:
        # Empty arena: stage-scaled fast refill (later Stages refill faster).
        spawn_timer.wait_time = get_empty_refill_delay()
        spawn_timer.start()
        return
    var multiplier = 1.0
    if current_enemies < target_enemy_count:
        multiplier = 1.0 + float(target_enemy_count - current_enemies)
    elif current_enemies > target_enemy_count:
        multiplier = max(0.1, float(target_enemy_count) / current_enemies)
    spawn_timer.wait_time = clampf(scaled_spawn_interval() / multiplier, scaled_min_spawn_wait(), scaled_max_spawn_wait())
    spawn_timer.start()

## Stage-scaled empty-arena refill: L1=1.0s, L2=0.85s, L3=0.7s, ... floor 0.3s.
func get_empty_refill_delay() -> float:
    return maxf(0.3, 1.0 - 0.15 * float(current_stage - 1))

## Wave entry point: (re)starts the cadence so a fresh Wave never inherits a
## stale long wait or a stopped timer. First tick lands ~spawn_interval (1s).
func start_wave() -> void:
    spawn_active = true
    _roster.clear() # re-roll the roster for this stage
    # Scaled, because a debug multiplier can land either side of this call:
    # the picker applies one before this node exists, and a scenario can change
    # one after (which goes through `set_spawn_multiplier()`).
    target_enemy_count = scaled_target_enemy_count()
    if spawn_timer == null:
        return
    spawn_timer.wait_time = float(scaled_spawn_interval())
    spawn_timer.start()

func _on_next_stage():
    current_stage += 1
    start_wave()
    print("Stage %d started! Target enemies: %d" % [current_stage, target_enemy_count])
