# Main rules if changing project
- Task -> read the relevant code -> read **Writing tests** below -> write or extend a test that fails without the change -> RUN it -> read the failure -> fix -> RUN again -> done. A pure data change (a `.tres` or `game_config.json` number) needs no new test.
- If you have questions or options for some implementation than ask about it.

# No hardcoded tunables
- Any number that could be rebalanced (chances, weights, minimums, multipliers, caps) goes into `game_config.json`, read via `GameConfig.section(...).get(key, fallback)`, and is documented in `docs/systems/game_config.md`. Never a `const` or literal in a script. Check this before adding any new number.

# Show the effect numbers
- A tooltip, shop card or stat line states the effect in numbers the player can act on (the amount, the rate, the threshold), so they can decide whether an item is worth buying. Words like "more" or "grows" alone are not enough.
- Numbers in UI strings come from `game_config.json` or the resource, filled in when the text is shown. Never type them into the string. Write a `{placeholder}` or a `%` format and fill it in the code that builds the text (see `ItemTooltip.stat_hint` for `stock_investment`).

# Simplicity first
- Minimum code that solves the problem. Nothing speculative
- No abstractions for single-use code
- If a simpler approach exists, say so. Push back when warranted
- If you find 200 lines and it could be 50, rewrite it
- Ask yourself: "Would a senior engineer say this is overcomplicated?" If yes, simplify

# Core systems

## Player & combat
- `src/Scripts/character.gd`: player entity holds `WeaponHolder` and `ItemHolder` children
- `src/Systems/damage/health.gd`: health/stats subsystem (uses modifiers and conditions)
- `src/Systems/damage/damage.gd`: `Damage.deal(ctx, bus)` is the only way to hurt something. It owns crit, armor and listener phases; `Stats` holds only numbers. See `docs/systems/damage.md`

## Items & modifiers
- `src/Systems/Items/item_pickup.gd`: item pickup logic
- `src/Systems/Items/item_factory.gd`: generates item Node instances from `.tres` resources
- `src/Systems/Items/item_holder.gd`: holds items; attaches modifier children to stats node
- Effects live in `src/Systems/Items/modifiers/` (lowercase `modifiers`, lowercase everything else in that path). They are attached via `ItemHolder`, subscribe to events (`on_attack`, `on_hit`, `on_stat_changes`), and manipulate the holder's `Stats`/`Health` nodes

## Run structure
- `src/Scripts/stage_manager.gd`: `Wave -> Boss -> Shop` per stage. `StageManager.current_stage` has **no ceiling** — after every `StageManager.choice_every_stages()`th stage (3, 6, 9... by default) the shop's **Go next** spawns two `StageChoicePortal`s (`src/Systems/StageChoicePortal.tscn`), and the player enters the one for the final boss or another stage. Only the final boss dying wins; the stage-3 boss opens a shop. See `docs/systems/stage_manager.md`
- `src/Systems/boss_spawner.gd`: `spawn_boss()` for the stage's boss, `spawn_final_boss()` for the same scene scaled `final_boss_extra_stages` past it. The weapon ramp stops at `LOADOUT_STAGE_CAP` so a boss scaled far past the run does not grow without bound

## Enemies
- `src/Scripts/Enemy.gd`: the script every enemy runs. An enemy *type* is a **scene**, not a class: `src/Systems/enemies/Enemy.tscn` (grunt), `src/Systems/enemies/EnemyBulwark.tscn` (roster row). The roster and how a row is added are in `docs/systems/enemies.md`
- `src/Systems/enemy_spawner.gd`: spawns from a table of `EnemySpawnEntry` rows; the table itself is filled in `src/Scenes/Game.tscn`

# Testing

## Running tests
Run every command from the repository root (`F:\programs\Godot projects\BRT\Broriskoftarainto`): `--path .`, `.gdunit.log` and the `test\` lookup all resolve against the current directory.
- `.\run_tests_gdunit.bat`: the full suite on 3 Godot processes (~36s; `$env:TEST_SHARDS` changes the count). Its suite order differs from a single process, which is what catches state leaking between suites, so run it before committing.
- `.\run_tests_gdunit.bat --serial`: the full suite in one process (~79s). One plain `.gdunit.log` whose `LOG:` lines point straight at the failure, so use it to debug.
- `.\run_tests_gdunit_custom.bat <name>`: one suite or folder, fuzzy-matched case-insensitively against paths under `test/` (`.gd`, folders and slash direction optional): `pierce_stat`, `Systems/Items/test_pierce_stat.gd` and `Systems\Items` all work, and a partial word runs every suite it matches.
- All runners use a fixed frame step (`--fixed-fps 60`), so a frame or timer wait costs no real time. `docs/systems/testing_speed.md` says why it is 60.
- All runners pass `-c`, which turns off gdUnit's fail-fast. Its command-line default skips the rest of a suite after the first failing test, so a second failure in the same suite stayed hidden until the first was fixed. Keep the flag.
- **Agents: use the PowerShell tool, not Bash** (Bash wrapping `powershell -Command` hung). PowerShell runs `.bat` files directly: `.\run_tests_gdunit_custom.bat <name> | Select-String "FAILED|ALL TESTS"; "EXIT=$LASTEXITCODE"`.

### Exit codes and the stall watchdog
`$LASTEXITCODE`: 0 pass, 101 pass with orphan warnings, 124 timeout, 125 stall, otherwise Godot's code.
- **125 = stall.** A script error inside a test drops Godot into its `debug>` prompt, which re-breaks forever because stdin is closed. The runners kill the process as soon as the log tail is one block repeated three times, so it shows up within seconds.
- On 125 the **first** `Debugger Break, Reason:` line in the log is the real error, and the `*Frame 0 - res://...` line under it is the test line to fix. It is nearly always a read on a node freed mid-test (`'previously freed'`); `WeaponTestSupport.health_left()` reads one safely.

## Writing tests
A test earns its place by failing when behaviour breaks and staying green through a rebalance.

**When to add one**
- A behaviour change gets a test that fails without the change: write it, run it, read the failure, fix, run again. A pure data change (a `.tres` or `game_config.json` number) gets none.
- Extend an existing suite before creating a file. When several tests would differ only in their input, write one test that loops over the inputs, not one file each.
- When a new test covers an old one, delete the old one in the same change.

**What to assert**
- Behaviour, not existence. A test whose only assertion is `is_not_null()`, or that checks a constant equals the same literal, is not a test.
- **Never pin a balance number.** `base_damage`, `base_attack_speed`, `weapon_range`, poison numbers, item budgets and `game_config.json` values are data, edited on every balance pass. That includes numbers inside expected UI strings ("Chains to 3 extra targets"). Instead:
  - Let the test own its inputs: duplicate the resource and set the values the assertion uses (`_weapon_with()` in `test/ui/test_character_ui_tooltip.gd`), or build the item with `ItemBuilder`.
  - Or derive the expectation from the value under test: `assert_float(timer.wait_time).is_equal_approx(1.0 / (weapon.base_attack_speed * holder_speed))`, plus a proportionality check (double the rate, expect half the wait) so a hardcoded plausible value still fails.
  - Counts, ordering and structure (`weapons.size() == 1`, "both enemies were hit in one tick") are mechanics; assert those as literals. If a number really is invariant, say why in a comment.
- A target must not be killable by a lucky roll: use `WeaponTestSupport.give_enemy_health()`.

**Tests must pass in any order** (the parallel runner reorders them)
- Leave global state as you found it: `Engine.time_scale`, `get_tree().paused`, autoload fields. A tree-owned tween outlives its test, so a suite that kills the final boss kills the tree's tweens in `after_test`.
- `SoundManager.play()` only queues while one of its players is free, and players free up in real audio time: call `SoundTestSupport.release_all_players()` before asserting on the queue.
- Crits, spread and more use the shared `randf()`, whose state depends on every suite before. A test that samples randomness seeds its own generator (`factory.rng.seed`).

**Layout and names**
- Shared helpers live in `test/support/` and are never named `test_*.gd` (the runners treat that prefix as a suite). After adding a `class_name`, open the editor or run `godot --headless --path . --import`, or the runner reports the name as undeclared.
- Name a test after the behaviour it pins (`test_sacrifice_trades_items_for_the_reward_and_raises_the_cost`), not after a number or the scene. No leftover `# GdUnit generated TestSuite` header.
- Comments say *why* the test is written this way. Bug history belongs in the commit message, and a comment that restates data ("0.66 m = 198 px") goes stale like a pinned assertion.

**gdUnit specifics**
- `await runner.simulate_frames(...)` is required, even though Godot flags it with a `redundant_await` warning: gdUnit declares the method as a plain abstract function, but the implementation awaits each frame. Keep the `await` and put `@warning_ignore("redundant_await")` above it, which is gdUnit's documented advice. Removing the `await` makes the test assert before a single frame ran.
- Never name a test local `before` or `after`: those are `GdUnitTestSuite` methods. Use `count_before`, `rect_before`.

## Keep `.gdunit.log` clean
Each run overwrites `.gdunit.log` (the parallel runner joins its shards' logs into it), so it is the complete warning list for the last run. **A green run can still be noisy**: read the log after any run that touched a script. One hand-written `.tscn` with a missing `uid` once produced 58 of 108 warnings, because Godot re-warns on every load.

Expected on a clean `main` (the counts vary with suite order, so only the kinds are listed):
- **Errors from negative tests**, which assert that validation rejects bad input: `[EventContracts]` violations, `CharacterUI` / `BuffUI` "No character assigned", `Debug scenario index out of range`.
- **Warnings from guard paths**: `ShopMenu: No item_factory assigned!`, `SandboxMenu: no enemies node or character`, `Stats node not found under holder`, `BaseModifier.attach:` messages, `DebugScenarioSetup:` messages, `Not enough items to sacrifice!`, and `SaveManager: ... is not a valid save` from the save suite.
- **Shutdown noise**: `ObjectDB instances leaked at exit`, RID leaks, and `RenderingServer::get_singleton()` is null.

Anything else in the log was introduced by a change and should be fixed.

## GDScript warning traps (tests and game code alike)
- **A bare `int` assigned to an enum-typed property.** `ItemCardRow.tone` is typed `Tone`, so a helper declared `-> int` warns at every call site. Type the helper's return as the enum; where an `int` sentinel is unavoidable, narrow it once in a helper, see `_forced_tone()` in `src/ui/item_tooltip.gd`.
- **Parameters and locals that shadow an inherited or class member.** Rename the parameter, do not suppress: `cover_fit()` takes `slack_margin` rather than `margin`, `make_texture_icon()` takes `plate_size` rather than `size`.
- **A name redeclared in a nested block** ("declared below in the parent block"). Give the inner one its own name.
- **Unused locals, and private class vars written from elsewhere.** Delete unused locals. A member written from another class carries no leading underscore (`BaseWeapon.bound_effect_nodes`), or GDScript reports it unused.
- **Integer division and narrowing.** Write `int(x / 2.0)` when truncation is the intent, and never pass a float expression to an `int` parameter: `simulate_frames(150)`, not `simulate_frames(60 * 2.5)`.
- **Assigning `size` on a `Control` whose opposite anchors are unequal.** Godot overrides it after `_ready()` and warns. Use `set_deferred("size", ...)`.
- **A `.tscn` or `.tres` written by hand.** A missing `uid="..."` repeats the invalid-UID warning on every load. Re-save the file from the editor.
- **Do not reach for a child or the parent through `@onready`.** It reads `null` while the node is detached, and a plain initializer runs before a scene's children are attached. Use a getter (`get_parent()`, `get_node_or_null()` are valid the moment the node is parented). `Character`'s refs and both holders' `hold_owner` / `stats` / `event_manager` are getters for this reason, and `test/Systems/weapon/test_weapon_equip_detached_character.gd` pins it. Do not turn them back into cached fields.

`@warning_ignore("...")` is a last resort and each use wants a comment saying why (the `redundant_await` above is the documented exception). It is never the fix for a shadowed name or a mistyped enum.
`@warning_ignore("...")` is a last resort and each use wants a comment saying why. It is never the fix for a shadowed name or a mistyped enum.

## Visual checks (rendering a scene to a PNG)
Tests assert structure, not looks. After changing a UI, render it:
```
.\run_scene_shot.bat res://path/to/Scene.tscn [res://out.png]
```
- Writes `res://scene_shot.png` by default, prints the path, and quits. Measured at ~1.5s end to end, because run, capture and quit all happen inside that one call.
- **Prefer this over MCP for a plain render.** Every tool call is a separate round trip that costs model time before the request is even sent, so `run_project` + `get_runtime_screenshot` + `stop_project` is 3 calls and several times slower for the same PNG.
- The window flashes up briefly — a headless viewport has no framebuffer to read back.
- The target scene must render standalone (no gameplay set up behind it). `res://test/tools/character_ui_preview.tscn` and `res://test/tools/shop_ui_preview.tscn` exist for the character menu and the shop, which both need a character in `GlobalGameState.current_character`.

### MCP screenshots (live game, when you need to interact first)
`get_editor_screenshot` (2D/3D viewport), `run_project` and `get_runtime_screenshot` Use them when the check needs a running game rather than a one-shot render: firing `simulate_input_action`, inspecting nodes mid-run, or screenshotting after several actions. `stop_project` exits cleanly, leaving only the editor process.

# Project documentation.
- This is top-down brotato style rogulike game project on godot 4.6
- If docs outdatet than updated them
- If docs too complicated/long than refine it

## The most important docs located by those path:
- `docs/ai_overview.md` — the reading order, and an index of every other doc
- `docs/architecture.md` — which scene/script owns what, and how systems talk

## Doc conventions
- **Paths are repo-root-relative.** `src/Systems/stats/stats.gd`, not the path with the `src/` prefix dropped. This is enforced, not stylistic.
- **`test/test_doc_links.gd` enforces it.** It asserts every project path a doc backticks resolves, every bare filename a doc cites still exists somewhere, and that `docs/ai_overview.md` indexes every doc that exists. Run it with `.\run_tests_gdunit_custom.bat doc_links`. If you rename a file the docs cite, that test is what tells you.
- Two spans are skipped as patterns rather than literals: anything containing `%`, `*`, `<` or `>` (e.g. `src/Assets/stats/%s.png`). Everything else in backticks is treated as a real reference.
- `docs/archive/` is deliberately **not** checked — those are frozen logs of shipped work.

## Balance rules
- `docs/systems/balance.md` says how much power a weapon, item or modifier is allowed to give. **Read it before designing a new weapon, item, modifier or character** — it has per-stat budget tables, the weapon tier table, and copy-paste checklists for weapons and modifiers.
- Hard rule: **one item may add at most +15%** to a character's offense or survivability. Bigger than that is a weapon, not an item.
- That file is prescriptive and the game does not currently obey it. **`docs/systems/balance_audit.md` holds the 22 measured violations, the fix order, and the assumptions those numbers rest on. Do not start "fixing" them unless the task asks for it.**
- The two files are split on purpose. `balance.md` changes only when a design decision changes; the audit changes every time someone edits a `.tres`. When you fix an audit row, delete the row rather than editing the measurement.

## Major systems docs
The per-system docs live in `docs/systems/` and are indexed, with one-line descriptions, in `docs/ai_overview.md`. Do not maintain a second copy of that list here — the link test only checks the index in `ai_overview.md`, so a list that drifts in two places is exactly the problem the index replaced.

**Adding or changing a VFX? Read `docs/systems/effects.md` first.** It owns `src/Scenes/effects/` and `src/Scenes/particles/` and records three traps that each cost a rebuild to find and are invisible from reading a `.tscn`: a drawn size must come from the same number the damage was measured against; `local_coords` defaults to `false`, so an emitter silently ignores its parent's scale; and the inked particle art cannot be tinted (53-72% near-black), so fire needs generated sprites from `test/tools/make_soft_particles.gd`.

## Dev tooling (`test/tools/`, not shipped)
- `test/tools/scene_shot.tscn` + `test/tools/scene_shot.gd` — instantiates a scene named by `OS.get_cmdline_user_args()`, screenshots it, quits. Driven by `run_scene_shot.bat`.
- **The optional 3rd argument is extra frames before the shot**, for a target that animates — see the `explosion_preview` line below for the full command. Without it the tool's own 3-frame settle lands on the target's *first* frame, which is useless for a particle burst.
- `test/tools/explosion_preview.tscn` + `.gd` — the explosion visual on its own, at three blast radii, spawning a fresh row every few frames so any shot holds blasts at a spread of ages. Pass a frame count to look further into the effect:
  ```
  .\run_scene_shot.bat res://test/tools/explosion_preview.tscn res://explosion_shot.png 12
  ```
- `test/tools/poison_preview.tscn` + `.gd` — the poison bubbles on four bodies at 1, 3, 6 and 10 stacks. It stages, so pass frames: `.\run_scene_shot.bat res://test/tools/poison_preview.tscn res://poison_shot.png 120`.
- `test/tools/tree_sprout_preview.tscn` + `.gd` — the tree spawn effect, a row of sprouts at different ages with trees popping up: `.\run_scene_shot.bat res://test/tools/tree_sprout_preview.tscn res://scene_shot.png 80`.
- `test/tools/make_soft_particles.gd` — regenerates the five ink-free particle sprites (`particle_glow`, `particle_smoke`, `particle_spark`, `particle_shard`, `particle_leaf`) into `src/Assets/particles/`. Run it rather than hand-editing those PNGs: `godot --headless --path . -s res://test/tools/make_soft_particles.gd`. The shipped `particle_1.png`..`particle_27.png` **cannot** be used for fire — they are 53-72% near-black ink outline, and a particle tint multiplies the ink along with the fill, so they render as black blobs. See the explosion section of `docs/systems/weapons.md`.
- `test/tools/cut_wav_sounds.gd` — splits a recording of several one-shot sounds into one WAV per sound at the quiet gaps (16-bit PCM): `godot --headless --path . -s res://test/tools/cut_wav_sounds.gd -- <in.wav> <out_dir> <prefix> [threshold] [min_gap_s]`. Without an out dir it only lists the segments. The explosion clips in `src/Assets/sounds/explosion/` came from it (`0.002 0.3`).
- `test/tools/character_ui_preview.tscn`, `test/tools/shop_ui_preview.tscn` — the character menu and the shop with a stub character wearing sample items/weapons, so they render standalone for a visual check.
- `test/tools/ui_theme_gallery.tscn` — every type variation in `src/ui/theme/game_theme.tres` plus the default controls, built from the theme at run time. See `docs/systems/ui_theme.md`.
- `test/tools/enemy_gallery_preview.tscn` + `.gd` — the enemy roster in a row on a plain backdrop, so the whole set can be judged in one shot: `.\run_scene_shot.bat res://test/tools/enemy_gallery_preview.tscn res://enemies.png`. Add a roster row to the `ROSTER` list when its enemy ships.
- `test/tools/extract_enemy_sprites.gd` — cuts the roster's art out of the enemy sprite sheet into `src/Assets/enemies/` as 100x100 PNGs with the white backdrop keyed out. Run it rather than slicing the sheet by hand: `godot --headless --path . -s res://test/tools/extract_enemy_sprites.gd`. The sheet's grid is never clean, so the tool flood-fills the backdrop in from the border and splits what is left into connected components instead of slicing equal rectangles.
- `test/tools/extract_tree_sprites.gd` — cuts the 16 fruit trees out of the 2x2 sheets in `docs/plans/images/trees/` into `src/Assets/trees/`: `godot --headless --path . -s res://test/tools/extract_tree_sprites.gd`. See `docs/systems/trees.md`.
- `test/tools/extract_character_parts.gd` — cuts a character's body, eyes and mouth (Tycoon, Miner) out of the sheets in `docs/plans/images/sprites/` onto the 150x150 character canvas, refilling the eye/teeth whites the background remover deleted. Name the character so the others are not rewritten: `godot --headless --path . -s res://test/tools/extract_character_parts.gd -- miner`.
- `test/tools/extract_vault_baron.gd` — cuts the final boss (both phase textures, on one shared crop) and its props sheet out of `docs/plans/images/boss/` into `src/Assets/enemies/` and `src/Assets/boss/`: `godot --headless --path . -s res://test/tools/extract_vault_baron.gd`. See `docs/systems/final_boss.md`.
- `test/tools/final_boss_preview.tscn` + `.gd` — the final boss frozen mid-attack (coin spiral, safe-drop shadows, burrow mound, and a phase-3 boss mid-beam inside a Margin Call ring): `.\run_scene_shot.bat res://test/tools/final_boss_preview.tscn res://boss_shot.png 5`.
- `test/tools/sandbox_panel_preview.tscn` — the debug sandbox panel on its own. Its real route is the pause menu, which a one-shot render cannot reach. See `docs/systems/debug_scenarios.md`.
- `test/tools/configure_enemy_panel_preview.tscn` — the weapons & items panel pointed at an enemy, for the same reason.

- The shop fixture pins its offers: it builds its own `ItemFactory` (which needs a `Stats` child), seeds `drop_pool` with a fixed `rng.seed`, and calls `load_items([])` to jump from phase 1 (icon tiles) to phase 2 (the card row whose `InfoLabel` carries the tone-coloured stat body). Phase 1 shows icons only, so it cannot show card colours. The offer pool is small and weighted (`_offer_items()`) because `get_item_from_pool_or_generate()` picks *with* replacement, so a big pool would leave the items you care about off the 4-card row. The character menu only renders icon tiles, so card-body checks must go through the shop fixture.
- `SAMPLE_ITEMS` in the character fixture is the place to add an item you want to see rendered. Neither preview is named `test_*.gd`, so the gdUnit runner skips them.

## Debug menus shipped in `src/`
The pause menu carries three dev panels, all added as buttons in `pause_menu.gd::_ready` rather than in `PauseMenu.tscn`:
- **Configure** — `ConfigureMenu.tscn`, edits the player.
- **Configure enemy** — the same panel pointed at the enemy nearest the player. Resolved at press time, not held, because the arena changes under a panel that is left open.
- **Sandbox** — added only by `ScenarioSetup`, in sandbox scenarios only.

`configure_panel.gd` edits whichever entity it was pointed at (`target_entity`, defaulting to the player), so every read goes through `_get_target()` and never through `_get_player()` directly. Two things that panel had to get right, both pinned by `test/ui/test_configure_panel_target.gd`:
- **A freed target reads as null, not as the player.** In Godot 4 a freed object compares equal to `null`, so `target_entity != null` cannot tell "never pointed at anything" from "pointed at an enemy that has since died" — hence the separate `_was_pointed_at` flag. Falling back to the player there would swap the panel onto the player's gear under a title still naming an enemy.
- **The `GlobalGameState` start-of-run fallbacks are player-only.** They describe the *next* run, so applying them while configuring an enemy would silently change the player's loadout instead.

## Debug scenarios (`test/scenarios/`, not shipped)
The main menu's **Debug scenarios** button opens a picker that jumps into a run already mid/endgame; **New game** is still the default route. A scenario is one `.tscn` that instances `src/Scenes/Game.tscn` and adds a single `ScenarioSetup` node, so the scene file *is* the configuration — add a scenario by adding a dict to `SCENARIOS` in `test/scenarios/debug_scenario_menu.gd` plus a `.tscn` next to it. `docs/systems/debug_scenarios.md` has the details, including why the stage-3 scenario sets `StageManager.current_stage` and both spawners' counters by hand instead of calling `start_new_stage()`.
