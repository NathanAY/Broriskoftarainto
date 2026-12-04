# The spawner used to spawn one hardcoded scene - `src/Systems/enemies/Enemy.tscn` -
# for every wave of every run. The spawn table replaces that with a list of
# enemy types, each with a weight and the stage it unlocks on, so a roster can
# be mixed in from the inspector.
class_name EnemySpawnTableTest
extends GdUnitTestSuite

const ENEMY_SCENE := "res://src/Systems/enemies/Enemy.tscn"
const BOSS_SCENE := "res://src/Systems/enemies/EnemyBoss.tscn"


## Weights live in `game_config.json` (`enemies.rarity`), not on the row, so a test
## that needs a particular weight sets it there with `_set_weight`.
func _entry(scene_path: String, min_stage: int = 1) -> EnemySpawnEntry:
    var entry := EnemySpawnEntry.new()
    entry.scene = load(scene_path)
    entry.min_stage = min_stage
    return entry


## The `damage` stat a scene ships with, before any spawn-time scaling.
func _scene_damage(scene_path: String) -> float:
    var probe: Enemy = load(scene_path).instantiate()
    var damage := float((probe.get_node("Stats") as Stats).stats["damage"])
    probe.free()
    return damage


var _saved_rarity: Dictionary = {}


## Overrides one scene's `weight` in the live config block; `after_test` restores it.
func _set_weight(scene_path: String, weight: float) -> void:
    var block := GameConfig.section("enemies.rarity")
    var key := scene_path.get_file().get_basename()
    if not _saved_rarity.has(key):
        _saved_rarity[key] = block.get(key, null)
    block[key] = {"weight": weight}


func after_test() -> void:
    var block := GameConfig.section("enemies.rarity")
    for key in _saved_rarity:
        if _saved_rarity[key] == null:
            block.erase(key)
        else:
            block[key] = _saved_rarity[key]
    _saved_rarity.clear()

## The tree every enemy-spawning test wants: TestRoot/Nodes/Enemies,
## TestRoot/StageManager/<spawner>, TestRoot/Character. The spawner reaches its
## enemy container with a relative `get_node("../../Nodes/Enemies")`, so its
## place in that tree is part of its contract.
func _build_tree() -> Dictionary:
    var root: Node = auto_free(Node.new())
    root.name = "TestRoot"
    add_child(root)
    var nodes := Node.new()
    nodes.name = "Nodes"
    root.add_child(nodes)
    var enemies := Node.new()
    enemies.name = "Enemies"
    nodes.add_child(enemies)
    var phase := Node.new()
    phase.name = "StageManager"
    root.add_child(phase)
    var character: Character = auto_free(load("res://src/Systems/Character.tscn").instantiate())
    root.add_child(character)
    var spawner: EnemySpawner = auto_free(load("res://src/Systems/EnemySpawner.tscn").instantiate())
    spawner.set("character", character)
    spawner.spawn_telegraph_time = 0.0 # these tests read the enemy straight after the call
    phase.add_child(spawner)
    return {"root": root, "enemies": enemies, "character": character, "spawner": spawner}


func test_empty_table_falls_back_to_the_fallback_scene() -> void:
    var spawner: EnemySpawner = _build_tree()["spawner"]
    assert_that(spawner.pick_enemy_scene()).is_equal(spawner.fallback_enemy_scene)


func test_a_row_locked_behind_a_later_stage_is_not_picked() -> void:
    var spawner: EnemySpawner = _build_tree()["spawner"]
    spawner.spawn_table = [_entry(BOSS_SCENE, 2)]

    spawner.current_stage = 1
    assert_that(spawner.pick_enemy_scene()).is_equal(spawner.fallback_enemy_scene)

    spawner.current_stage = 2
    assert_that(spawner.pick_enemy_scene()).is_equal(load(BOSS_SCENE))


func test_a_row_with_no_weight_never_comes_up() -> void:
    var spawner: EnemySpawner = _build_tree()["spawner"]
    _set_weight(ENEMY_SCENE, 0.0)
    _set_weight(BOSS_SCENE, 1.0)
    spawner.spawn_table = [_entry(ENEMY_SCENE), _entry(BOSS_SCENE)]

    for _i in range(20):
        assert_that(spawner.pick_enemy_scene()).is_equal(load(BOSS_SCENE))


func test_a_heavier_row_comes_up_more_often() -> void:
    var spawner: EnemySpawner = _build_tree()["spawner"]
    _set_weight(ENEMY_SCENE, 1.0)
    _set_weight(BOSS_SCENE, 9.0)
    spawner.spawn_table = [_entry(ENEMY_SCENE), _entry(BOSS_SCENE)]
    spawner.current_stage = 2 # stage 1 fields a single horde type

    var light := 0
    var heavy := 0
    for _i in range(200):
        if spawner.pick_enemy_scene() == load(BOSS_SCENE):
            heavy += 1
        else:
            light += 1

    assert_int(heavy).is_greater(light)
    assert_int(light).is_greater(0)


func test_the_spawner_spawns_the_scene_the_table_picks() -> void:
    var ctx := _build_tree()
    var spawner: EnemySpawner = ctx["spawner"]
    var enemies: Node = ctx["enemies"]
    spawner.use_group_spawning = false
    spawner.spawn_table = [_entry(BOSS_SCENE)]

    spawner.spawn_enemy()

    assert_int(enemies.get_child_count()).is_equal(1)
    var spawned := enemies.get_child(0) as Enemy
    assert_object(spawned).is_not_null()
    assert_that(spawned.scene_file_path).is_equal(BOSS_SCENE)


func test_a_pack_row_spawns_its_whole_pack() -> void:
    var ctx := _build_tree()
    var spawner: EnemySpawner = ctx["spawner"]
    var enemies: Node = ctx["enemies"]
    spawner.use_group_spawning = false
    var entry := _entry(ENEMY_SCENE)
    entry.pack_size = 8
    spawner.spawn_table = [entry]

    spawner.spawn_enemy()

    assert_int(enemies.get_child_count()).override_failure_message(
        "a pack row spawned fewer bodies than its pack size"
    ).is_equal(entry.pack_size)


func test_an_elite_row_scales_the_enemy_from_its_unlock_stage() -> void:
    var ctx := _build_tree()
    var spawner: EnemySpawner = ctx["spawner"]
    var enemies: Node = ctx["enemies"]
    spawner.use_group_spawning = false
    var entry := _entry(ENEMY_SCENE)
    entry.elite_min_stage = 3
    spawner.spawn_table = [entry]

    spawner.current_stage = 1
    spawner.spawn_enemy()
    var normal := enemies.get_child(0) as Enemy
    var normal_health := normal.stats.get_stat("health")

    spawner.current_stage = 3
    spawner.spawn_enemy()
    var elite := enemies.get_child(1) as Enemy

    assert_float(elite.stats.get_stat("health")).override_failure_message(
        "an elite row spawned a normal-health enemy at its unlock stage"
    ).is_greater(normal_health)
    var visual := elite.get_node("Node2D") as CanvasItem
    assert_bool(visual.modulate.is_equal_approx(Color.WHITE)).override_failure_message(
        "an elite was not tinted, so it reads as an ordinary enemy"
    ).is_false()


func test_a_row_below_its_elite_stage_is_not_elite() -> void:
    var ctx := _build_tree()
    var spawner: EnemySpawner = ctx["spawner"]
    var enemies: Node = ctx["enemies"]
    spawner.use_group_spawning = false
    var entry := _entry(ENEMY_SCENE)
    entry.elite_min_stage = 3
    spawner.spawn_table = [entry]

    spawner.current_stage = 1
    spawner.spawn_enemy()

    var normal := enemies.get_child(0) as Enemy
    var visual := normal.get_node("Node2D") as CanvasItem
    assert_bool(visual.modulate.is_equal_approx(Color.WHITE)).override_failure_message(
        "an enemy was elite before its row's unlock stage"
    ).is_true()


const BULWARK_SCENE := "res://src/Systems/enemies/EnemyBulwark.tscn"
const LANCER_SCENE := "res://src/Systems/enemies/EnemyLancer.tscn"


## Rarity numbers are read from `game_config.json`, so the tests derive their
## expectation from the same block instead of pinning a literal.
func _rarity(scene_path: String) -> Dictionary:
    return GameConfig.section("enemies.rarity").get(scene_path.get_file().get_basename(), {})


func test_a_row_weight_comes_from_the_config() -> void:
    var spawner: EnemySpawner = _build_tree()["spawner"]

    assert_float(spawner._entry_weight(_entry(BULWARK_SCENE))).is_equal_approx(
        float(_rarity(BULWARK_SCENE)["weight"]), 0.0001)


func test_a_scene_missing_from_the_config_weighs_one() -> void:
    var spawner: EnemySpawner = _build_tree()["spawner"]

    assert_float(spawner._entry_weight(_entry(BOSS_SCENE))).is_equal_approx(1.0, 0.0001)


func test_a_special_enemy_health_comes_from_the_config() -> void:
    var ctx := _build_tree()
    var spawner: EnemySpawner = ctx["spawner"]
    var enemies: Node = ctx["enemies"]
    spawner.use_group_spawning = false
    spawner.spawn_table = [_entry(LANCER_SCENE)]

    spawner.spawn_enemy()

    var spawned := enemies.get_child(0) as Enemy
    assert_float(spawned.stats.get_stat("health")).is_equal_approx(
        float(_rarity(LANCER_SCENE)["base_health"]), 0.0001)


## The test owns the pattern: it swaps the config block for its own numbers and
## puts the original back, so a balance pass on `enemies.scaling` breaks nothing.
func _with_scaling(pattern: Array, step: float) -> Dictionary:
    var block := GameConfig.section("enemies.scaling")
    var saved := block.duplicate(true)
    block["health_bonus_pattern"] = pattern
    block["health_bonus_cycle_step"] = step
    return saved


func _restore_scaling(saved: Dictionary) -> void:
    var block := GameConfig.section("enemies.scaling")
    block.clear()
    block.merge(saved)


func test_health_bonus_repeats_the_pattern_and_rises_each_cycle() -> void:
    var spawner: EnemySpawner = _build_tree()["spawner"]
    var saved := _with_scaling([0.0, 0.5, 1.0, 0.5], 0.25)

    # Hard and easy stages alternate inside a cycle, and the next cycle repeats
    # the shape on a higher base.
    var expected := [0.0, 0.5, 1.0, 0.5, 0.25, 0.75, 1.25, 0.75, 0.5]
    for i in expected.size():
        assert_float(EnemySpawner.health_bonus(i + 1)).override_failure_message(
            "stage %d health bonus left the sawtooth" % (i + 1)
        ).is_equal_approx(expected[i], 0.0001)

    _restore_scaling(saved)


func test_stage_scaling_multiplies_health_by_the_stage_bonus() -> void:
    var ctx := _build_tree()
    var spawner: EnemySpawner = ctx["spawner"]
    var enemies: Node = ctx["enemies"]
    spawner.use_group_spawning = false
    spawner.spawn_table = [_entry(LANCER_SCENE)]
    var saved := _with_scaling([0.0, 0.5], 0.0)

    spawner.current_stage = 1
    spawner.spawn_enemy()
    spawner.current_stage = 2
    spawner.spawn_enemy()
    var base := enemies.get_child(0) as Enemy
    var scaled := enemies.get_child(1) as Enemy

    # A percentage of the enemy's own health, not a flat amount: the ratio is the
    # bonus whatever health the row carries.
    assert_float(scaled.stats.get_stat("health")).is_equal_approx(
        base.stats.get_stat("health") * 1.5, 0.0001)

    _restore_scaling(saved)


## The roster-wide damage dial is baked into a spawned enemy's `damage` stat, so
## `Damage.deal` no longer has to scale each hit. Derived from the shipped scene's
## own base damage, so a balance pass on the enemy keeps the assertion honest.
func test_a_spawned_enemy_has_the_damage_multiplier_baked_into_its_damage_stat() -> void:
    var ctx := _build_tree()
    var spawner: EnemySpawner = ctx["spawner"]
    var enemies: Node = ctx["enemies"]
    spawner.use_group_spawning = false
    spawner.spawn_table = [_entry(LANCER_SCENE)]
    spawner.current_stage = 1

    var base_damage := _scene_damage(LANCER_SCENE)
    spawner.spawn_enemy()

    var spawned := enemies.get_child(0) as Enemy
    assert_float(spawned.stats.get_stat("damage")).is_equal_approx(
        base_damage * EnemySpawner.damage_dealt_multiplier(), 0.0001)


## Stage scaling and the dealt multiplier both touch the damage stat; the two
## apply once each, so a stage-2 enemy is the stage step times the dealt dial,
## not the dial twice.
func test_the_dealt_multiplier_is_applied_once_alongside_stage_scaling() -> void:
    var ctx := _build_tree()
    var spawner: EnemySpawner = ctx["spawner"]
    var enemies: Node = ctx["enemies"]
    spawner.use_group_spawning = false
    spawner.spawn_table = [_entry(LANCER_SCENE)]

    var base_damage := _scene_damage(LANCER_SCENE)
    spawner.current_stage = 2
    spawner.spawn_enemy()

    var spawned := enemies.get_child(0) as Enemy
    assert_float(spawned.stats.get_stat("damage")).is_equal_approx(
        base_damage * EnemySpawner.damage_multiplier(2) * EnemySpawner.damage_dealt_multiplier(), 0.0001)


## A missing block keeps the old behaviour of "no scaling" instead of crashing.
func test_health_bonus_is_zero_without_a_config_block() -> void:
    var spawner: EnemySpawner = _build_tree()["spawner"]
    var saved := _with_scaling([], 0.5)

    assert_float(EnemySpawner.health_bonus(4)).is_equal(0.0)

    _restore_scaling(saved)


func _role_rows() -> Array[EnemySpawnEntry]:
    var rows: Array[EnemySpawnEntry] = []
    for path in [ENEMY_SCENE, "res://src/Systems/enemies/EnemySwarmer.tscn",
            BULWARK_SCENE, LANCER_SCENE, "res://src/Systems/enemies/EnemyGunner.tscn",
            "res://src/Systems/enemies/EnemyBlink.tscn"]:
        rows.append(_entry(path))
    return rows


## Each role fills its own slots, so a rolled roster never holds only commons:
## it has a horde row and a special row, within each role's own cap.
func test_a_stage_roster_has_both_roles_within_each_cap() -> void:
    var spawner: EnemySpawner = _build_tree()["spawner"]
    spawner.spawn_table = _role_rows()
    for stage in [1, 2]:
        spawner.current_stage = stage
        for _i in 20:
            spawner.start_wave()
            var roster := spawner._stage_roster()
            var hordes := spawner._rows_with_role(roster, EnemySpawner.ROLE_HORDE)
            var specials := spawner._rows_with_role(roster, EnemySpawner.ROLE_SPECIAL)
            assert_int(hordes.size()).is_between(1, spawner.max_types_for_role(EnemySpawner.ROLE_HORDE))
            assert_int(specials.size()).is_between(1, spawner.max_types_for_role(EnemySpawner.ROLE_SPECIAL))


## The alive cap counts the `special_enemies` group, so a full arena of specials
## draws only horde rows until some die.
func test_specials_stop_being_drawn_at_the_alive_cap() -> void:
    var spawner: EnemySpawner = _build_tree()["spawner"]
    spawner.spawn_table = _role_rows()
    var roles := GameConfig.section("enemies.roles")
    var saved := roles.duplicate()
    roles["special_share"] = 1.0
    spawner.current_stage = 1

    var seen_special := false
    for _i in 20:
        seen_special = seen_special or spawner._role(spawner.pick_spawn_entry()) == EnemySpawner.ROLE_SPECIAL
    assert_bool(seen_special).override_failure_message("a share of 1.0 never drew a special").is_true()

    for _i in spawner.max_specials_alive():
        var dummy: Node = auto_free(Node.new())
        add_child(dummy)
        dummy.add_to_group(EnemySpawner.SPECIAL_GROUP)
    for _i in 50:
        assert_str(spawner._role(spawner.pick_spawn_entry())).is_equal(EnemySpawner.ROLE_HORDE)

    roles.clear()
    roles.merge(saved)


func test_with_no_special_rows_the_spawner_falls_back_to_horde_rows() -> void:
    var spawner: EnemySpawner = _build_tree()["spawner"]
    spawner.spawn_table = [_entry(ENEMY_SCENE)]
    var roles := GameConfig.section("enemies.roles")
    var saved := roles.duplicate()
    roles["special_share"] = 1.0
    for _i in 20:
        assert_that(spawner.pick_enemy_scene()).is_equal(load(ENEMY_SCENE))
    roles.clear()
    roles.merge(saved)


func test_a_spawned_special_joins_the_special_group() -> void:
    var ctx := _build_tree()
    var spawner: EnemySpawner = ctx["spawner"]
    spawner.use_group_spawning = false
    spawner.spawn_table = [_entry(LANCER_SCENE)]
    spawner.spawn_enemy()
    assert_bool((ctx["enemies"].get_child(0) as Node).is_in_group(EnemySpawner.SPECIAL_GROUP)).is_true()
