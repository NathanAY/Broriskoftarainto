class_name SpawnPacingTest
extends GdUnitTestSuite


func _build_spawner() -> Dictionary:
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
    var character: CharacterBody2D = auto_free(load("res://src/Systems/Character.tscn").instantiate())
    root.add_child(character)
    character.global_position = Vector2(10000, 0)
    var spawner: EnemySpawner = auto_free(load("res://src/Systems/EnemySpawner.tscn").instantiate())
    spawner.set("character", character)
    phase.add_child(spawner)
    return {"root": root, "enemies": enemies, "spawner": spawner}


func _fill_enemies(enemies: Node, count: int) -> void:
    for i in range(count):
        enemies.add_child(Node.new())


func test_base_interval_is_1s() -> void:
    var ctx: Dictionary = _build_spawner()
    var spawner: EnemySpawner = ctx["spawner"]
    assert_int(spawner.spawn_interval).is_equal(1)


func test_empty_refill_stage_scaled() -> void:
    var ctx: Dictionary = _build_spawner()
    var spawner: EnemySpawner = ctx["spawner"]
    spawner.current_stage = 1
    assert_float(spawner.get_empty_refill_delay()).is_equal_approx(1.0, 0.001)
    spawner.current_stage = 2
    assert_float(spawner.get_empty_refill_delay()).is_equal_approx(0.85, 0.001)
    spawner.current_stage = 3
    assert_float(spawner.get_empty_refill_delay()).is_equal_approx(0.7, 0.001)
    spawner.current_stage = 99
    assert_float(spawner.get_empty_refill_delay()).is_equal_approx(0.3, 0.001)


func test_adjust_rate_never_exceeds_max_wait() -> void:
    var ctx: Dictionary = _build_spawner()
    var spawner: EnemySpawner = ctx["spawner"]
    var enemies: Node = ctx["enemies"]
    spawner.use_group_spawning = false
    # Heavy overpopulation: old code gave 3/0.1 = 30s. Must clamp to 4s.
    _fill_enemies(enemies, 50)
    spawner._adjust_spawn_rate()
    assert_bool(spawner.spawn_timer.wait_time <= 4.001).is_true()
    assert_bool(spawner.spawn_timer.wait_time >= 0.399).is_true()


func test_adjust_rate_speeds_up_when_empty() -> void:
    var ctx: Dictionary = _build_spawner()
    var spawner: EnemySpawner = ctx["spawner"]
    spawner.current_stage = 1
    spawner.use_group_spawning = false
    spawner._adjust_spawn_rate()
    assert_float(spawner.spawn_timer.wait_time).is_equal_approx(1.0, 0.001)


func test_over_alive_cap_skips_spawn() -> void:
    var ctx: Dictionary = _build_spawner()
    var spawner: EnemySpawner = ctx["spawner"]
    var enemies: Node = ctx["enemies"]
    spawner.use_group_spawning = false
    spawner.spawn_active = true
    _fill_enemies(enemies, 100)
    var count_before: int = enemies.get_child_count()
    spawner._on_spawn_timer_timeout()
    assert_int(enemies.get_child_count()).is_equal(count_before)
    assert_float(spawner.spawn_timer.wait_time).is_equal_approx(4.0, 0.001)


func test_start_wave_restarts_stopped_timer() -> void:
    var ctx: Dictionary = _build_spawner()
    var spawner: EnemySpawner = ctx["spawner"]
    spawner.spawn_active = false
    spawner.spawn_timer.stop()
    spawner.start_wave()
    assert_bool(spawner.spawn_active).is_true()
    assert_bool(spawner.spawn_timer.is_stopped()).is_false()
    assert_float(spawner.spawn_timer.wait_time).is_equal_approx(1.0, 0.001)


func test_watchdog_shortens_long_wait_when_empty() -> void:
    var ctx: Dictionary = _build_spawner()
    var spawner: EnemySpawner = ctx["spawner"]
    var _enemies: Node = ctx["enemies"]
    spawner.current_stage = 1
    spawner.spawn_active = true
    spawner.spawn_timer.wait_time = 4.0
    spawner.spawn_timer.start()
    # Arena empty + 4s pending -> watchdog must shorten to ~1s refill.
    spawner._process(0.016)
    assert_float(spawner.spawn_timer.wait_time).is_equal_approx(1.0, 0.05)


## A multiplier must scale the wave it is applied to, not just be remembered:
## `set_spawn_multiplier()` is called after `Game.tscn` has already booted and
## `start_wave()` has already sized the wave, so the target has to be recomputed.
func test_set_spawn_multiplier_resizes_the_live_wave() -> void:
    var ctx: Dictionary = _build_spawner()
    var spawner: EnemySpawner = ctx["spawner"]
    spawner.start_wave()
    assert_int(spawner.target_enemy_count).is_equal(spawner.base_target_enemy_count)

    spawner.set_spawn_multiplier(4.0)
    assert_int(spawner.target_enemy_count).is_equal(
        roundi(float(spawner.base_target_enemy_count + spawner.current_stage - 1) * 4.0)
    )

    # And back down again, without the first scaling having been baked in.
    spawner.set_spawn_multiplier(1.0)
    assert_int(spawner.target_enemy_count).is_equal(
        spawner.base_target_enemy_count + spawner.current_stage - 1
    )


func test_multiplier_scales_stage_scaling_too() -> void:
    var ctx: Dictionary = _build_spawner()
    var spawner: EnemySpawner = ctx["spawner"]
    spawner.current_stage = 3
    spawner.set_spawn_multiplier(2.0)
    assert_int(spawner.target_enemy_count).is_equal(
        (spawner.base_target_enemy_count + 2) * 2
    )
    # `start_wave()` re-sizes from `current_stage`, so it must not drop the
    # multiplier on the way - which is the order a scenario hits it in.
    spawner.start_wave()
    assert_int(spawner.target_enemy_count).is_equal(
        (spawner.base_target_enemy_count + 2) * 2
    )


## 0.1x must not round the wave to nothing: `StageManager` only ends a phase on
## an empty arena, so a phase that never fields a monster would never end.
func test_low_multiplier_still_fields_one_enemy() -> void:
    var ctx: Dictionary = _build_spawner()
    var spawner: EnemySpawner = ctx["spawner"]
    spawner.set_spawn_multiplier(0.1)
    assert_int(spawner.target_enemy_count).is_equal(1)
    assert_int(spawner.scaled_group_size()).is_equal(1)
    assert_int(spawner.scaled_groups_per_tick()[0]).is_equal(1)


func test_low_multiplier_still_spawns_with_an_empty_arena() -> void:
    var ctx: Dictionary = _build_spawner()
    var spawner: EnemySpawner = ctx["spawner"]
    spawner.set_spawn_multiplier(0.1)
    assert_int(spawner.spawn_budget()).is_greater_equal(1)


func test_high_multiplier_scales_population_and_batch() -> void:
    var ctx: Dictionary = _build_spawner()
    var spawner: EnemySpawner = ctx["spawner"]
    spawner.set_spawn_multiplier(20.0)
    assert_int(spawner.target_enemy_count).is_equal(
        spawner.base_target_enemy_count * 20
    )
    assert_int(spawner.scaled_group_size()).is_equal(spawner.group_size * 20)
    assert_int(spawner.scaled_groups_per_tick()[1]).is_equal(
        spawner.max_groups_per_spawn * 20
    )


## The alive-enemy ceiling has to follow the population, or the cap silently
## truncates a 20x wave back down to whatever `max_alive_enemies` says.
func test_high_multiplier_raises_the_alive_ceiling() -> void:
    var ctx: Dictionary = _build_spawner()
    var spawner: EnemySpawner = ctx["spawner"]
    assert_int(spawner.max_alive_for_multiplier()).is_equal(spawner.max_alive_enemies)

    spawner.set_spawn_multiplier(20.0)
    assert_int(spawner.max_alive_for_multiplier()).is_greater_equal(
        spawner.target_enemy_count
    )
    assert_int(spawner.max_alive_for_multiplier()).is_equal(
        spawner.max_alive_enemies * 20
    )


## One tick may overshoot the target by the batch an ordinary spawner would have
## added - that is the shipped behaviour at 1.0 - but not by its whole budget.
## At 20x the batch is thousands of enemies and the ceiling is only checked
## *before* a tick, so without the deficit cap a single tick dumps the arena.
func test_budget_never_overshoots_by_more_than_the_unscaled_batch() -> void:
    var ctx: Dictionary = _build_spawner()
    var spawner: EnemySpawner = ctx["spawner"]
    var enemies: Node = ctx["enemies"]
    spawner.set_spawn_multiplier(20.0)
    spawner.start_wave()
    var unscaled_batch: int = spawner.group_size * spawner.max_groups_per_spawn

    # Arena empty, so the deficit is at its largest.
    assert_int(spawner.spawn_budget()).is_equal(
        spawner.target_enemy_count + unscaled_batch
    )

    # Arena already at the target: only the ordinary overshoot is left.
    _fill_enemies(enemies, spawner.target_enemy_count)
    assert_int(spawner.spawn_budget()).is_equal(unscaled_batch)

    # Past the target the deficit is clamped, so a full arena never gets a fresh
    # full budget handed out on top of what is already alive.
    _fill_enemies(enemies, spawner.target_enemy_count + 10)
    assert_int(spawner.spawn_budget()).is_equal(unscaled_batch)


## At 1.0 the budget is exactly the shipped batch, or the whole scaling above is
## free to change how a normal run spawns.
func test_budget_at_1x_is_the_shipped_batch() -> void:
    var ctx: Dictionary = _build_spawner()
    var spawner: EnemySpawner = ctx["spawner"]
    var enemies: Node = ctx["enemies"]
    var shipped_batch: int = spawner.group_size * spawner.max_groups_per_spawn
    for alive in [0, 1, 5, 50]:
        for child in enemies.get_children():
            child.queue_free()
        _fill_enemies(enemies, alive)
        assert_int(spawner.spawn_budget()).override_failure_message(
            "budget at 1x with %d alive" % alive
        ).is_equal(shipped_batch)


func _row(scene_name: String) -> EnemySpawnEntry:
    var entry := EnemySpawnEntry.new()
    entry.scene = load("res://src/Systems/enemies/%s.tscn" % scene_name)
    return entry


## A special enemy comes out smaller than a common one, whatever the arena holds.
func test_special_enemies_spawn_in_smaller_groups_than_commons() -> void:
    var ctx: Dictionary = _build_spawner()
    var spawner: EnemySpawner = ctx["spawner"]
    spawner.target_enemy_count = 30 # a deficit large enough to never be the limit
    var common := spawner.group_size_for(_row("Enemy"))
    for special in ["EnemyBulwark", "EnemyLancer", "EnemyGunner", "EnemyBlink"]:
        assert_int(spawner.group_size_for(_row(special))).override_failure_message(
            "%s group should be smaller than a grunt group" % special
        ).is_less(common)


## The group follows the room left in the arena, so a build that clears fast gets
## full hordes and a crowded arena gets single spawns.
func test_group_size_follows_the_room_left_in_the_arena() -> void:
    var ctx: Dictionary = _build_spawner()
    var spawner: EnemySpawner = ctx["spawner"]
    var enemies: Node = ctx["enemies"]
    var common := _row("Enemy")
    spawner.target_enemy_count = 20
    var full_group := spawner.group_size_for(common)
    assert_int(full_group).is_greater(1)

    # Room for exactly two: the group may not push past the target.
    _fill_enemies(enemies, 18)
    assert_int(spawner.group_size_for(common)).is_equal(mini(2, full_group))

    # At or over the target a group shrinks to one, never to zero.
    _fill_enemies(enemies, 10)
    assert_int(spawner.group_size_for(common)).is_equal(1)


## Later stages field bigger groups, specials included, so a high target is met
## with larger groups and not only with more of the same small ones.
func test_groups_grow_with_the_stage() -> void:
    var ctx: Dictionary = _build_spawner()
    var spawner: EnemySpawner = ctx["spawner"]
    spawner.target_enemy_count = 200 # room is never the limit
    for scene_name in ["Enemy", "EnemyBulwark"]:
        var row := _row(scene_name)
        spawner.current_stage = 1
        var early := spawner.group_size_for(row)
        spawner.current_stage = 20
        var late := spawner.group_size_for(row)
        assert_int(late).override_failure_message("%s group at stage 20" % scene_name).is_greater(early)
    # The batch budget must follow, or it truncates the larger groups.
    spawner.current_stage = 1
    var budget_early := spawner.spawn_budget()
    spawner.current_stage = 20
    assert_int(spawner.spawn_budget()).is_greater(budget_early)


## Growth is a percentage of each type's own cap, not a flat +1: a type that is
## twice as big at the start is twice as big later.
func test_group_growth_is_proportional_to_the_base_size() -> void:
    var ctx: Dictionary = _build_spawner()
    var spawner: EnemySpawner = ctx["spawner"]
    spawner.target_enemy_count = 1000
    spawner.current_stage = 1
    var grunt_early := spawner.group_size_for(_row("Enemy"))
    var bulwark_early := spawner.group_size_for(_row("EnemyBulwark"))
    spawner.current_stage = 30
    var factor := spawner.group_stage_factor()
    assert_float(factor).is_greater(1.0)
    assert_int(spawner.group_size_for(_row("Enemy"))).is_equal(roundi(grunt_early * factor))
    assert_int(spawner.group_size_for(_row("EnemyBulwark"))).is_equal(roundi(bulwark_early * factor))


## Ticks come faster on later stages, in proportion to the configured speed-up.
func test_spawn_interval_shortens_with_the_stage() -> void:
    var ctx: Dictionary = _build_spawner()
    var spawner: EnemySpawner = ctx["spawner"]
    spawner.current_stage = 1
    var early := spawner.scaled_spawn_interval()
    var early_min := spawner.scaled_min_spawn_wait()
    spawner.current_stage = 20
    assert_float(spawner.scaled_spawn_interval()).is_less(early)
    assert_float(spawner.scaled_min_spawn_wait()).is_less(early_min)
    assert_float(spawner.scaled_spawn_interval() / early).is_equal_approx(
        spawner.scaled_min_spawn_wait() / early_min, 0.001)


## A pack enemy is the exception: the pack is the threat, so crowding must not cut it.
func test_pack_rows_ignore_crowding() -> void:
    var ctx: Dictionary = _build_spawner()
    var spawner: EnemySpawner = ctx["spawner"]
    var enemies: Node = ctx["enemies"]
    var swarmer := _row("EnemySwarmer")
    swarmer.pack_size = 8
    spawner.target_enemy_count = 5
    _fill_enemies(enemies, 30)
    assert_int(spawner.group_size_for(swarmer)).is_equal(8)


func test_cadence_speeds_up_with_the_multiplier() -> void:
    var ctx: Dictionary = _build_spawner()
    var spawner: EnemySpawner = ctx["spawner"]
    assert_float(spawner.scaled_spawn_interval()).is_equal_approx(1.0, 0.001)

    spawner.set_spawn_multiplier(20.0)
    assert_float(spawner.scaled_spawn_interval()).is_equal_approx(0.05, 0.001)
    assert_float(spawner.scaled_min_spawn_wait()).is_equal_approx(0.02, 0.001)
    assert_float(spawner.scaled_max_spawn_wait()).is_equal_approx(0.2, 0.001)

    # The other end has to be *slower*, otherwise every value under 1x would
    # behave the same: one enemy per second is not 0.1x of anything.
    spawner.set_spawn_multiplier(0.1)
    assert_float(spawner.scaled_spawn_interval()).is_equal_approx(10.0, 0.001)
    assert_float(spawner.scaled_min_spawn_wait()).is_equal_approx(4.0, 0.001)
    assert_float(spawner.scaled_max_spawn_wait()).is_equal_approx(40.0, 0.001)


func test_multiplier_is_clamped_to_the_documented_range() -> void:
    var ctx: Dictionary = _build_spawner()
    var spawner: EnemySpawner = ctx["spawner"]
    spawner.set_spawn_multiplier(0.0)
    assert_float(spawner.spawn_multiplier).is_equal_approx(
        EnemySpawner.MIN_SPAWN_MULTIPLIER, 0.001
    )
    spawner.set_spawn_multiplier(1000.0)
    assert_float(spawner.spawn_multiplier).is_equal_approx(
        EnemySpawner.MAX_SPAWN_MULTIPLIER, 0.001
    )


## The player's `enemy_spawn_rate` stat scales a wave exactly like the debug
## multiplier at the stat's factor, so a build at +50% sees the same wave as a
## 1.5x debug run. Compared against a twin spawner rather than a literal, so a
## change to the base wave size cannot break it.
func test_enemy_spawn_rate_stat_scales_the_wave_like_the_multiplier() -> void:
    for pair in [[0.5, 1.5], [-0.5, 1.0 / 1.5]]:
        var ctx: Dictionary = _build_spawner()
        var spawner: EnemySpawner = ctx["spawner"]
        spawner.base_target_enemy_count = 40
        spawner.character.stats.add_modifier({"enemy_spawn_rate": {"flat": pair[0]}})
        spawner.start_wave()

        var twin: EnemySpawner = _build_spawner()["spawner"]
        twin.base_target_enemy_count = 40
        twin.set_spawn_multiplier(pair[1])

        assert_int(spawner.target_enemy_count).is_equal(twin.target_enemy_count)
        assert_int(spawner.scaled_group_size()).is_equal(twin.scaled_group_size())
        assert_float(spawner.scaled_spawn_interval()).is_equal_approx(twin.scaled_spawn_interval(), 0.0001)
    # The twin check alone would pass if both ignored the rate.
    var more: EnemySpawner = _build_spawner()["spawner"]
    more.base_target_enemy_count = 40
    more.character.stats.add_modifier({"enemy_spawn_rate": {"flat": 0.5}})
    more.start_wave()
    assert_int(more.target_enemy_count).is_equal(60)


## A positive rate adds linearly, a negative one divides hyperbolically
## (1 / (1 + |rate|)), so each extra point of reduction buys less: -100% halves
## the wave, -300% quarters it, and no rate ever empties it. These are the
## curve's definition, not balance numbers.
func test_negative_enemy_spawn_rate_has_diminishing_returns() -> void:
    var spawner: EnemySpawner = _build_spawner()["spawner"]
    var expected := {0.0: 1.0, 1.0: 2.0, -0.5: 1.0 / 1.5, -1.0: 0.5, -2.0: 1.0 / 3.0, -3.0: 0.25, -10.0: 1.0 / 11.0}
    var applied := {}
    for rate in expected:
        if applied.has("mod"):
            spawner.character.stats.remove_modifier(applied["mod"])
        applied["mod"] = {"enemy_spawn_rate": {"flat": rate}}
        spawner.character.stats.add_modifier(applied["mod"])
        assert_float(spawner.effective_spawn_multiplier()).is_equal_approx(expected[rate], 0.0001)


## However far items push the rate down, the wave keeps the configured floor.
func test_enemy_spawn_rate_never_drops_below_the_configured_floor() -> void:
    var floor_factor := float(GameConfig.section("enemies.spawn_rate").get("min_multiplier", -1.0))
    assert_float(floor_factor).is_greater(0.0)
    var spawner: EnemySpawner = _build_spawner()["spawner"]
    # Far enough that 1 / (1 + |rate|) lands under any sensible floor.
    spawner.character.stats.add_modifier({"enemy_spawn_rate": {"flat": -1000.0}})
    assert_float(spawner.effective_spawn_multiplier()).is_equal_approx(floor_factor, 0.0001)
