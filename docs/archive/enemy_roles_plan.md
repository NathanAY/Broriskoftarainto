# Plan: horde enemies vs special enemies

Status: final proposal, nothing implemented yet. The design questions are answered (see "Decisions" at the bottom).

## The problem, as the code has it today

- **Every roster type walks at the player.** Grunt, Bulwark, Slimeling, Toadstinker, Shieldbearer and Swarmer all run `ChaseMovementBehaviour`. Only the Gunner (stops at 280 px), the Lancer (charge) and the Blink (teleport) do anything else.
- **Specials almost never appear.** `EnemySpawner._stage_roster()` takes the heaviest row (Grunt) and then draws the remaining slots by weight from one pool. With `enemy_rarity` weights of 1.0 / 0.6 / 0.5 for commons and 0.05-0.1 for specials, and `enemy_variety` 2 on stage 1 and 4 later, a stage usually fields only commons. So the arena really is "one horde".
- **Specials are not paced on their own.** Even when a special is on the roster it competes with the horde draw by draw, so nothing guarantees one is on screen.
- **Speeds already match the player.** Enemy `movement_speed` 1.0 m/s = 300 px/s, the same base as the player; characters sit at 0.9-1.25. (The Ranger at 1.25 outruns everything except the Swarmer, which matters once the Swarmer drops to 1.0.)

## 1. Spawner: two roles, both on every stage

Every row in `enemy_rarity` gets a `role`: `"horde"` or `"special"`.

| Role | Rows |
|---|---|
| horde | Enemy (Grunt), EnemySwarmer |
| special | EnemyGunner, EnemyLancer, EnemySlimeling, EnemyToadstinker, EnemyBlink, EnemyShieldbearer, EnemyBulwark, new Egg Layer, new Territorial Giant |

`enemy_variety` is replaced by an `enemy_roles` section in `game_config.json` (documented in `docs/systems/game_config.md`), starting values only:

```json
"enemy_roles": {
    "horde_types_stage_1": 1, "horde_types": 2,
    "special_types_stage_1": 1, "special_types": 2,
    "special_share": 0.3,
    "special_alive_base": 2, "special_alive_per_stage": 1
}
```

Changes in `src/Systems/enemy_spawner.gd`:
- `_stage_roster()` rolls the horde slots from horde rows (heaviest always in, as now) and the special slots from special rows by weight. Every stage therefore has at least one horde type and one special type.
- `pick_spawn_entry()` first picks the role: special with chance `special_share`, but only while fewer than `special_alive_base + special_alive_per_stage * (stage - 1)` specials are alive; otherwise horde. Then it draws a row of that role by weight as today.
- Alive specials are counted with a `special_enemies` group the spawner adds at spawn time (no per-scene flag needed).
- Horde rows keep large groups (`group_max`), specials keep `group_max` 1.

The Bulwark stays a special even though it only walks at you: it is the slow wall the player routes around.

Tests (extend `test/Systems/` spawner suites): a rolled roster always contains one row of each role; specials stop being drawn once the alive cap is reached; with no special rows open the spawner falls back to horde rows.

## 2. Small enemy changes

| Enemy | Change | Where |
|---|---|---|
| Gunner | Holds distance at ~400 px instead of 280 (the viewport is 1552x861 with no zoom, so 430 px is the half-height; farther would shoot from off-screen). It needs its own weapon resource, a copy of `Pistol.tres` with a longer `weapon_range` and a slow, visible `projectile_speed`. Today it uses the **player's** `Pistol.tres` (range 1.33 m = 400 px), so raising that range would buff the player too. | `src/Systems/enemies/EnemyGunner.tscn` (`stop_distance`), new weapon `.tres` |
| Lancer | `stop_distance` 180 -> ~350 and `charge_duration` 0.45 -> ~0.6, so the charge (0.9 x 2.8 x 300 px/s) still travels past where the player stood. Recommended: a ground stripe drawn along the aim during `WINDUP`, because there is no windup animation today and a long-range charge with no telegraph cannot be dodged. | `src/Systems/enemies/EnemyLancer.tscn`, `src/Systems/movement/bahaviour/charge_movement_behaviour.gd` |
| Shieldbearer | Remove its `FrontShield` node and give it a flat `armor` stat in its `Stats` dictionary instead, so every hit from every side is reduced by `Damage.armor_multiplier` (10 armor = half damage; start around 8-10). No script change: armor is already a core step of `Health.apply_damage()`. `FrontShield` itself stays as it is, because the final boss still uses it. Its `description` and the Gamepedia text change from "get behind it" to "tough, chip it down". | `src/Systems/enemies/EnemyShieldbearer.tscn` |
| Slimeling | Speed 1.0 -> ~0.7 (special, slower than the horde). Children get **half the parent's max health**, read from the parent's `Stats` after stage and elite scaling (today they get `0.6 x` the *scene's* 6 HP and skip all scaling, which is why they die to anything late in the run). Children land in a ring of ~120 px around the corpse instead of `0.6 x body_radius` (~25 px), clamped to the arena. Children keep the parent's speed instead of `x split_scale`; `split_scale` stays as the visual size only. New tunables `child_health_fraction` and `spread_radius` go in a `split_on_death` config section. | `src/Systems/enemies/split_on_death.gd`, `src/Systems/enemies/EnemySlimeling.tscn` |
| Swarmer | Speed 1.4 -> 1.0, `damage` 1.0 -> ~0.6, `pack_size` 8 -> ~12, role horde. Health 1 -> 8 (still below the grunt's 10). Note: twelve 8 HP bodies are about ten times the old pack's total health, so watch the pack size in playtest; 10 may be the better start. | `src/Systems/enemies/EnemySwarmer.tscn`, `src/Scenes/Game.tscn` spawn row |
| Toadstinker | `base_health` 10 -> 15 in `enemy_rarity` (that value overrides the scene's health). Pure data change. | `game_config.json` |

Tests: Slimeling children's health equals `child_health_fraction x` the parent's scaled max health and they land within `spread_radius`; a Shieldbearer takes less than the raw hit from the front *and* from behind (the armor applies to both, and the old front-only block is gone), derived from its own `armor` stat; the Gunner's weapon range is at least its `stop_distance` (derived, not pinned); the Lancer windup starts at its `stop_distance`. Stat numbers in `.tscn` / config need no test.

Docs: update the roster table in `docs/systems/enemies.md` and `docs/systems/balance.md` (the balance table is already stale: it lists the Toadstinker at 5 HP).

## 3. New special: Egg Layer

**Behaviour.** Never chases. New movement behaviour (EggLayerMovementBehaviour): wanders between random arena points that are at least `keep_away` from the player, turns away if the player comes closer, and every `egg_interval` seconds stops briefly and drops an egg. At most `max_eggs` of its own eggs alive. Fragile, no contact damage (or weak), so a strong build that hunts it kills it easily; a build that ignores it gets a dangerous enemy every few seconds.

**Egg.** An enemy scene (EnemyEgg) with no movement and no contact weapon, so it already counts in `Nodes/Enemies` (holds the wave open), takes damage and drops loot like any enemy. A new optional child node (HatchAfter) counts down `hatch_time`, plays a swelling/cracking telegraph for the last second (the `DetonationFuse` idea), then spawns the hatchling at the egg's position and frees the egg. Killed eggs never hatch.

**Hatchling.** A new enemy with new art (prompt below): a dangerous melee enemy with high health and damage, using `ChargeMovementBehaviour` so it is a dodge threat rather than another walker. New scene (EnemyHatchling). It is not a spawn-table row: only eggs produce it. Gamepedia `description` set like every roster type.

**Config** (`egg_layer` section): `egg_interval`, `max_eggs`, `keep_away`, `hatch_time`, `egg_health`.

**Tests:** the egg hatches into the hatchling after `hatch_time`; a killed egg never hatches; the layer never drops a new egg past `max_eggs`; the layer moves away when the player is within `keep_away`.

## 4. New special: Territorial Giant

**Behaviour.** Big, very tough, hits hard. New movement behaviour (TerritorialMovementBehaviour) with two states:
- **Calm:** slow wander, no aggression. A faint ground ring shows `aggro_radius`, so the player can read the danger zone.
- **Angry:** entered when the player is inside `aggro_radius` (or hits it, optional). Chases at about player speed. Returns to calm once the player is beyond `leash_radius` (larger than `aggro_radius`) for `calm_down_time` seconds.

Because speeds match, the leash is what makes it avoidable: a player who steps in by mistake can still get out by committing to running.

**Wave end: it burrows away.** `StageManager` ends a wave only when the timer is up **and** `Nodes/Enemies` is empty, so an enemy the player is meant to avoid would hold the wave open forever. When the spawner stops (`spawn_active` false at the wave timer), every calm Giant plays a short burrow (sink + dust, `burrow_time`) and frees itself **without** death rewards (no `on_death`, no coins). An angry Giant first calms down, then burrows, so it does not vanish mid-fight. Killing it before then pays its normal reward, so hunting it stays a choice for strong builds.

**Config** (`territorial_giant` section): `aggro_radius`, `leash_radius`, `calm_down_time`, `angry_speed_scale`, `calm_speed_scale`, `burrow_time`.

**Tests:** calm until the player enters `aggro_radius`; angry chases; calms after the player stays beyond `leash_radius` for `calm_down_time`; when spawning stops a calm Giant leaves `Nodes/Enemies` within `burrow_time` and pays no kill reward, so the wave can end.

## 5. What the result should feel like

- Strong build: the horde melts on its own, but every stage has 2+ specials alive at once: gunner shots and lancer charges to sidestep, eggs to break before they hatch, a giant's ring to walk around.
- Weak build: the horde is weaker per body (Swarmer, grunt), so running is less of a death spiral, and the arena asks for decisions (kill the egg layer first, skirt the giant) rather than constant flight.

## Order of work

1. Spawner roles and pacing (section 1). This alone changes the feel most.
2. Small changes (section 2), Toadstinker and Swarmer stats first since they are data.
3. Egg Layer + egg + hatchling, with placeholder art.
4. Territorial Giant, with placeholder art.
5. Art pass with the prompts below, then `test/tools/enemy_gallery_preview.gd` `ROSTER` and a render.

Each step is one commit with its tests; `.\run_tests_gdunit.bat` before each commit.

## Sprite prompts

Every prompt is the enemy sprite sheet template from `docs/visual_style.md` with only the count, grid, size and theme filled in. Keep them that short: describing the creatures makes every cell look the same (see "Less detail, more variety" there). If a batch comes back with legs or facing the camera, add back one short ban and regenerate. Pick favourites, then cut them with `test/tools/extract_enemy_sprites.gd` (add the cells to its table) or by hand.

**Egg Layer, 9 variants**

```
2D top-down game enemy sprite sheet, nine different monsters in a 3 by 3 grid, each one alone in its own cell with plenty of space between them. Theme: sneaky egg-laying monster mothers. Every monster has no legs, no arms and no limbs, only a body, and each is drawn side-on facing right, seen from above. Bold thick black ink outline around every shape, flat colour fills with one darker shading tone, muted colours with one strong colour per monster, chunky exaggerated shapes, cartoon comic book style of Borderlands 2. Solid opaque bodies. Plain pure white background, consistent scale and line weight across all monsters. No text, no letters, no labels, no frames, no gradients, no drop shadow, no realistic rendering, no background scene, no front view. Every monster is a completely different creature, be creative and surprising.
```

**Eggs, 9 variants**

Eggs have no front, so the facing and limb rules are swapped for "whole and closed".

```
2D top-down game sprite sheet, nine different monster eggs in a 3 by 3 grid, each one alone in its own cell with plenty of space between them. Theme: something dangerous is about to hatch. Every egg is whole and closed, seen from above. Bold thick black ink outline around every shape, flat colour fills with one darker shading tone, muted colours with one strong colour per egg, chunky exaggerated shapes, cartoon comic book style of Borderlands 2. Solid opaque shells. Plain pure white background, consistent scale and line weight across all eggs. No text, no letters, no labels, no frames, no gradients, no drop shadow, no realistic rendering, no background scene, no creature visible. Every egg is completely different, be creative and surprising.
```

**Hatchling, 4 variants** (tested, gave a varied set)

```
2D top-down game enemy sprite sheet, four different small monsters in a 2 by 2 grid, each one alone in its own cell with plenty of space between them. Theme: vicious freshly hatched monsters. Every monster has no legs, no arms and no limbs, only a body, and each is drawn side-on facing right, seen from above. Bold thick black ink outline around every shape, flat colour fills with one darker shading tone, muted colours with one strong colour per monster, chunky exaggerated shapes, cartoon comic book style of Borderlands 2. Solid opaque bodies. Plain pure white background, consistent scale and line weight across all monsters. No text, no letters, no labels, no frames, no gradients, no drop shadow, no realistic rendering, no background scene, no front view. Every monster is a completely different creature, be creative and surprising.
```

**Territorial Giant, 9 variants** (tested, gave a varied set)

```
2D top-down game enemy sprite sheet, nine different big monsters in a 3 by 3 grid, each one alone in its own cell with plenty of space between them. Theme: huge calm territorial beasts that are terrifying when disturbed. Every monster has no legs, no arms and no limbs, only a massive heavy body, and each is drawn side-on facing right, seen from above. Bold thick black ink outline around every shape, flat colour fills with one darker shading tone, muted colours with one strong colour per monster, chunky exaggerated shapes, cartoon comic book style of Borderlands 2. Solid opaque bodies. Plain pure white background, consistent scale and line weight across all monsters. No text, no letters, no labels, no frames, no gradients, no drop shadow, no realistic rendering, no background scene, no front view. Every monster is a completely different creature, be creative and surprising.
```

The Swarmer still borrows `src/Assets/enemies/spitter.png`; the hatchling prompt with the theme `tiny weak pack critters` would cover it too.

## Decisions

1. **Territorial Giant at wave end:** burrows away and despawns without a reward (section 4).
2. **Shieldbearer:** flat `armor` stat from every side; its front shield is removed (section 2).
3. **Swarmer health:** 8 (section 2).
4. **Bulwark:** stays a special (section 1).
5. **Hatchling:** a new enemy with new art (section 3, prompt above).
