# Test run speed

## Purpose
How the GdUnit4 runners are made fast, and what a test has to respect to stay
correct under them. Measured 2026-11-28, full suite, 1078 cases:

| Run | Wall time |
|---|---|
| Real-time frames (before) | ~119s |
| `run_tests_gdunit.bat --serial` (fixed frame step, one process) | ~79s |
| `run_tests_gdunit.bat` (3 processes, the default) | ~36s |
| same with `$env:TEST_SHARDS = 4` | ~31s |
| same with `$env:TEST_SHARDS = 2` | ~48s |

## Key scripts
- `run_tests_gdunit.bat`: no argument → the parallel run below; `--serial` → the full suite in one process; a target → that target in one process.
- `test/tools/run_tests_parallel.ps1`: the parallel run. It takes the speed flags from the `.bat`, so run it through the `.bat`.
- `run_tests_gdunit.bat`, `run_tests_gdunit_custom.bat`, `run_tests_gdunit_custom_headless.bat`: each sets `GODOT_SPEED_ARGS`.

## Dependencies
The GdUnit4 command-line tool: `-a` (repeatable) to add suites, `-rd` / `-rc` for
the report dir and how many reports it keeps.

## Data flow
**Fixed frame step.** A gdUnit `simulate_frames(N)` waits for N *real* rendered
frames, and `create_timer()` / `await_millis()` wait real seconds. Under vsync
that is ~60 frames per second of waiting. The runners pass
`--fixed-fps 60 --disable-vsync --max-fps 0`: every frame advances exactly
1/60 s of game time and renders as fast as the machine can.
- **60, not higher.** The fixed fps is game time per frame, not a speed limit:
  frames already run uncapped. A higher value gives each frame *less* game time,
  so the same `simulate_frames(240)` covers less of a weapon cycle. At 240 and
  480 the weapon damage tests fail, and they are no faster. 60 is the rate the
  suites really ran at under vsync, and their frame budgets were tuned to it.
- Override for an experiment with `$env:GODOT_SPEED_ARGS = "..."`.

**Parallel runner.** Suites are dealt to N Godot processes, longest first onto
the least-loaded shard, using suite times from the runner's own last reports
(`reports/shard<N>/`). Each shard gets:
- its own `APPDATA`, so `user://` is private to it (`.godot/gdunit_shards/<N>/`).
  GdUnit deletes `user://tmp` after *every* suite, while mocks, spies and
  parameterized tests keep generated scripts there; shared, one process would
  delete another's files mid-suite. (The save suites each write their own
  scratch file under `saves/`, so they cannot collide.)
- its own log `.gdunit_shard<N>.log` and report dir. Afterwards the logs are
  joined into `.gdunit.log`, so that is still the full warning list.
- the same stall/timeout watchdog and exit codes as the single runners.

Each extra shard pays less (2 → 48s, 3 → 36s, 4 → 31s): the processes share
the CPU and GPU, so a shard runs ~30% slower than its suites would alone, and
each process pays ~7s of Godot startup and suite scanning.

## Known limitations / traps
Fast frames and a different suite order surfaced state leaks that real-time,
fixed-order runs had hidden. A suite is only correct if it passes **in any
order**. The parallel runner's order differs from the sequential one, so run it
before committing.
- **A tree-owned tween outlives its test.** `BossBrain._death_sequence` tweens
  `Engine.time_scale` back to 1.0 after ~1.5s of unscaled time. Left alive, it
  fired in a later suite and wiped that suite's `scene_runner` time factor, so a
  fist never swung. A suite that kills the final boss kills the tree's tweens in
  `after_test` (see `test/Systems/boss/test_final_boss.gd`).
- **`SoundManager` pool.** `play()` only queues while a player is free, and a
  player frees itself when its clip ends, in *real audio* time. A test that
  asserts on the queue calls `SoundTestSupport.release_all_players()` first.
- **Shared random generator.** Crits, shotgun spread and more use the global
  `randf()`, whose state depends on every suite before. A test target must not
  be killable by a lucky roll: `WeaponTestSupport.ENEMY_HEALTH` is 1000.
- **A freed node can't go through a typed parameter.** `health_left()` takes an
  untyped argument; a `Health`-typed one raised before `is_instance_valid` ran.
- A new `class_name` in a test helper is unknown to the runner until Godot
  rescans: open the editor, or run
  `godot --headless --path . --import`, otherwise the suite fails with
  `Identifier "X" not declared`.
