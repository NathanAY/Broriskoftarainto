# Spawners

## Purpose
- Manage spawning of regular enemies and bosses, plus apply phase-based scaling and attach death-reward handlers (<code>src/Systems/SpawnerModifier.tscn</code>, misnamed — see glossary).

## Key scripts / scenes
- `src/Systems/enemy_spawner.gd` (`EnemySpawner`)
- `src/Systems/boss_spawner.gd` (`BossSpawner`)
- `src/Systems/enemies/enemy_spawn_entry.gd` (`EnemySpawnEntry`) — one row of the spawn table: a scene and the stage it unlocks on (its weight is in `game_config.json`).
- `src/Systems/SpawnerModifier.tscn` (+ `src/Scripts/spawner_modifier.gd`) — death rewards (money via `Wallet`, drops, death mark — see `docs/systems/economy.md`). Drops: 5% altar, else 5% item pickup, else `HEAL_DROP_CHANCE` (8%) a `src/Systems/Items/HealPickup.tscn` (`heal_pickup.gd`: walking over it heals `heal_fraction` of max health plus `heal_flat`). The mark is `src/Systems/damage/DeathMark.tscn`: `DeathMark.setup()` picks a decal from the sheets in `src/Assets/death_marks/` (every png there is read; each cell's colour is measured, not listed), taking a coloured one half the time when the enemy sprite's average colour is red, green or purple (`DeathMark.tint_of()`, no per-scene setting). The pixel scans sample a 20x20 grid per area (not every pixel) on `WorkerThreadPool` workers; the texture readback (`get_image()`) stays on the main thread, one sheet per frame, because it is a rendering-server call and deadlocks if a worker does it while the main thread waits. Both are started when an enemy is created (`DeathMark.warm_up()` / `request_tint()` in `Enemy._ready`), so nothing is computed on the frame an enemy dies. `BossSpawner` hooks the boss's `on_death` itself, because the boss skips `SpawnerModifier`; both call `DeathMark.leave_corpse()`. Its size is a fixed fraction of the enemy's `art_width`, and it tilts at most 15 degrees

## Data flow
- Inputs: `character` reference, spawn timers, `spawn_active` flags, optional death-reward handler children.
- Processing: `EnemySpawner` spawns enemies around the character and attaches death-reward handlers and phase scaling; wave size, group size and cadence all read `effective_spawn_multiplier()` (the debug `spawn_multiplier` times `EnemySpawner.spawn_rate_factor()` of the character's `enemy_spawn_rate`: linear above 0, hyperbolic `1 / (1 + |rate|)` below, floored at `enemy_spawn_rate.min_multiplier`); `BossSpawner` spawns a single boss instance and scales by stage.
- Outputs: instantiated enemy/boss nodes added to runtime `Nodes/Enemies` container.

## The spawn table
The regular spawner used to spawn one hardcoded scene — `src/Systems/enemies/Enemy.tscn` — for every wave of every run. It now spawns from a table:

- **`spawn_table`** — an array of `EnemySpawnEntry` rows. A row names the enemy scene, and the stage it unlocks on (`min_stage`). How likely it is to come up is its `weight` in the `enemies.rarity` block of `game_config.json`, keyed by the scene file name; a scene the block does not list weighs `1`, and a weight of `0` never comes up.
- **`pack_size`** — how many bodies one draw of a row spawns. A pack enemy arrives as a group; an ordinary row is a pack of one. The Swarmer row uses 8.
- **`elite_min_stage`** — from that stage on the row spawns the same scene as an elite: `elite_health_multiplier` and `elite_damage_multiplier` scale its base stats and `elite_tint` multiplies its `Node2D` container. `0` means the row never turns elite. Every shipped row uses 3.
- **`fallback_enemy_scene`** — what is spawned when the table is empty, or when every row is still locked behind its stage. It defaults to `src/Systems/enemies/Enemy.tscn`, so a scene that forgot to fill the table still spawns.
- **`pick_spawn_entry()`** — the draw. Rows whose `min_stage` the current stage has not reached are closed; the open rows are drawn by weight. `pick_enemy_scene()` is the scene-only wrapper for callers that do not need the pack or elite fields.

A row is a `Resource` rather than one of two parallel exported arrays, because the inspector cannot check that two arrays are the same length, and hand-synchronised parallel arrays rot the first time someone adds a row.

A group is drawn from **one row**, so a pack arrives together. That also means an ordinary row's group is a small group of the same type rather than a mixed handful; the variety comes from the next tick's draw.

The table itself lives in the **gameplay scene**, not in `src/Systems/EnemySpawner.tscn`: `src/Scenes/Game.tscn` fills the `EnemySpawner` node's `spawn_table` with one row per enemy type. The spawner scene stays a generic spawner, and a scene that instantiates it without a table still spawns the fallback enemy. The current rows are the grunt, the Bulwark, the Gunner, the Slimeling, the Lancer, the Toadstinker, the Blink, the Shieldbearer and the Swarmer; see `docs/systems/enemies.md` for what each one is.

## Group size
`group_size_for(entry)` sizes each group: a pack row spawns its whole pack, any other row spawns `target_enemy_count - alive` enemies (room left under the wave target), clamped to `[1, group_max]` of its type in `enemies.rarity`. A build that clears quickly leaves a large gap and gets full hordes; a crowded arena gets single spawns, and the existing cadence (`_adjust_spawn_rate()`, up to 4s) stretches the interval. Specials start at `group_max` 1, so they come alone early; `enemies.groups` multiplies every cap by `group_stage_factor()` (a percentage of its own size per `stages_per_step` stages, so a Grunt grows by more members than a Bulwark), and `interval_speedup_per_stage` shortens the tick interval, so a high stage with a high target gets larger groups more often. Pending teleport-ins count as alive, so a second group in the same tick sees the room the first one used.

## Stage scaling
`_apply_stage_scaling()` multiplies an enemy's health by `1 + health_bonus(stage)`, a percentage of its own health that follows a sawtooth from the `enemies.scaling` block of `game_config.json` (`docs/systems/game_config.md`). Damage is multiplied by `EnemySpawner.damage_multiplier(stage)` = `(1 + damage_growth_per_stage)^(stage − 1)`, geometric (`enemies.scaling` in `game_config.json`): +20% per stage compounding, so stage 2 is ×1.2 and stage 3 is ×1.44.

## Spawn pacing (see glossary: Wave, Phase, Stage, Spawn pacing)
- Base `spawn_interval = 1s`; each Wave entry calls `start_wave()` so the first tick lands ~1s (no stale stopped/long timer).
- Dynamic rate: speeds up when below `target_enemy_count`, slows down when above (protects weak builds + perf). Ticks clamped to `[0.4s, 4.0s]`.
- Empty arena: refill delay `max(0.3, 1.0 - 0.15*(Stage-1))` + `_process` watchdog shortens any long pending wait.
- Alive cap `max_alive_enemies = 100`: ticks above cap are skipped (wait = max).

## Teleport-in telegraph
Enemies do not pop in. `_spawn_from_entry()` first plays `src/Scenes/particles/spawn_portal.tscn` (`SpawnPortal`, script `src/Scenes/particles/spawn_portal.gd`: a shrinking ring plus a `GPUParticles2D` swarm pulled inward; start one with `SpawnPortal.play()`) on the chosen spot and adds the enemy `spawn_telegraph_time` seconds later (default 1.0, `0` = instant). The effect is added beside `Nodes/Enemies`, not in it, so it is never counted as an enemy.
- Because the enemy only exists after the delay, `_spawn_from_entry()` is a coroutine; callers must not read the enemy straight after calling `spawn_enemy()` / `spawn_enemy_group()`. Tests that do set `spawn_telegraph_time = 0`.
- Spots still waiting are in `_pending_spawns`: `_alive_count()` (used by pacing, the alive cap and the budget) includes them and `_is_too_close_to_any()` treats them as taken, so the delay causes neither overshoot nor overlapping spawns.
- Preview: `.\run_scene_shot.bat res://test/tools/spawn_portal_preview.tscn res://portal.png 20`.
- `BossSpawner` has its own `spawn_telegraph_time` (default 1.0) and a larger ring (`SpawnPortal.BOSS_RADIUS`). While it plays, `BossSpawner.is_spawning()` is true and `StageManager._process_boss_phase()` waits on it: the arena is empty then, which would otherwise read as "boss dead" and end the phase at once. A second `spawn_boss()` during the delay is ignored.

## Dependencies
- `StageManager` to control `spawn_active` flags; `Enemy` scenes expect `Stats`, `WeaponHolder`, `ItemHolder` children.

## Boss scaling
- `spawn_boss()` spawns the stage's boss; `spawn_final_boss()` spawns `final_boss_scene` (the Vault Baron, `docs/systems/final_boss.md`) scaled `final_boss_extra_stages` (2) stages past `current_stage`, with no weapon loadout — its attacks replace it. `StageManager` calls the second only from its `PHASE_FINAL_BOSS` phase. Both go through one private `_spawn_boss(stage)`, so the guard against a double spawn and the arena clamp cannot drift between them.
- `_apply_scaling(stage)` takes the stage to scale as an argument rather than reading `current_stage`, because the final boss is scaled as a *later* stage than the run is on.
- Health is `base + health_growth_per_stage × stage`: a stage boss uses the scene's base (10) and the `BossSpawner.health_growth_per_stage` export (250), while the final boss reads its own `base_health` and `health_growth_per_stage` from the `final_boss` config. Damage is multiplied by `EnemySpawner.damage_multiplier(stage)`, the same geometric curve enemies use. The weapon ramp (2 boss shotguns per stage, 2 Pistols at iteration 2, a `SpreadShot` at iteration 3) stops at `LOADOUT_STAGE_CAP` (4), so a boss scaled far past a normal run carries a budgeted loadout instead of a pair of shotguns per stage. The shipped ramp is untouched through stage 4; only stages past it are affected.

## Known limitations / TODOs
- The spawn table is filled in by `src/Scenes/Game.tscn` only, so a scene that instances `src/Systems/EnemySpawner.tscn` directly gets the fallback enemy rather than the roster.
