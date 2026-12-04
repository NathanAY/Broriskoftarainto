# Enemies

## Purpose
- Represent hostile actors (AI-controlled) with health, stats, weapons and movement behaviour.

## Key scripts / scenes
- `src/Scripts/Enemy.gd` (`Enemy` class)
- `src/Systems/enemies/Enemy.tscn`, `src/Systems/enemies/EnemyBoss.tscn` (boss variant), `src/Systems/enemies/EnemyBulwark.tscn`, `src/Systems/enemies/EnemyGunner.tscn`, `src/Systems/enemies/EnemySlimeling.tscn`, `src/Systems/enemies/EnemyLancer.tscn`, `src/Systems/enemies/EnemyToadstinker.tscn`, `src/Systems/enemies/EnemyBlink.tscn`, `src/Systems/enemies/EnemyShieldbearer.tscn` and `src/Systems/enemies/EnemySwarmer.tscn` (roster variants) — see "The roster" below
- Movement behaviours under `Scenes/` or `Systems/` (referenced as `MovementBehaviour`).
- `src/Systems/movement/bahaviour/charge_movement_behaviour.gd` (`ChargeMovementBehaviour`) — the charger: walk in, telegraph, then charge along a locked direction. See "Charging" below.
- `src/Systems/movement/bahaviour/blink_movement_behaviour.gd` (`BlinkMovementBehaviour`) — chases, then teleports to a ring around its target. See "Blinking" below.
- `src/Systems/damage/area_burst_on_enter.gd` (`AreaBurstOnEnter`) — an optional enemy child that damages everything standing in its radius when the enemy dies.
- `src/Systems/damage/front_shield.gd` (`FrontShield`) — an optional enemy child that ignores hits landing on its front arc. See "Front shield" below.
- `src/Systems/enemies/split_on_death.gd` (`SplitOnDeath`) — an optional enemy child that spawns smaller copies of the enemy when it dies. See "Splitting" below.
- Visual managers live as children: `HitFlashManager`, `TextureBurstManager` and `ParticleEffectManager`. All three are shared with the Player and documented together in `docs/systems/effects.md`.

## Data flow
- Inputs: spawn position and modifiers from spawners; target set by spawner or StageManager.
- Processing: `behaviour.process_movement(self, delta)` computes the desired velocity (also flips the `sprite` via `creature_self.sprite.flip_h`); `Enemy._physics_process` then adds a soft separation force (crowd spacing) and calls `move_and_slide()`. Weapons in `WeaponHolder` fire based on their logic.
- Crowding: enemies do NOT hard-collide with each other (`collision_mask` includes only walls). Instead `_separation_force()` repels overlapping neighbours softly, so large groups spread naturally instead of being shoved side to side by physics.
- Outputs: on death, subscribe to event manager `on_death` handlers; play the death animation and free the node when it finishes.
- Leaving the world on death: `Enemy._die` is re-entrancy guarded (`if not _alive: return`) and, because the corpse stays in the tree for the whole ~0.7s death animation, it also
  - leaves the `enemies` and `damageable` groups, so target selectors stop acquiring it (`lowest_hp` used to actively prefer a corpse with health <= 0),
  - disables both colliders: the body `CollisionShape2D` and `Hitbox/CollisionShape2D`. The hitbox is an `Area2D`, so it outlives the body shape going away and the melee sweep's area raycast would otherwise keep resolving the corpse through it.
  - disarms its weapons. A weapon's firing timer lives on the `WeaponHolder` and keeps ticking after `_physics_process` returns early, so without this a ranged enemy fired one last shot out of its own corpse.
  - `Health.apply_damage` then rejects anything that still reaches the corpse, so no hit effect plays on it.

## Damage taken
- `Health.apply_damage(damage_context) -> bool` (`src/Systems/damage/health.gd`) is the single entry point for damage and the only place the dead check lives. It latches `Health.is_dead` on death, so a dying enemy is neither damaged nor heard from again.
- Returning `false` means "the hit did not land": callers must skip their attacker-side events (`after_deal_damage`, `on_hit`, `on_kill`) for a rejected hit, or kill rewards pay out once per corpse. See `docs/systems/event_manager.md`.

## Damage dealt
- Every enemy's `damage` stat has `enemies.scaling.damage_dealt_multiplier` baked in when the enemy is created (`EnemySpawner.apply_damage_dealt_multiplier()`), not per hit in `Damage.deal()`. Contact weapons, guns and boss attacks all read that stat, so the roster is softened in one place while a weapon shared with the player (`Thorns`, `Pistol`) keeps its full number. `SplitOnDeath` children inherit the parent's already-scaled stat, and `AreaBurstOnEnter` derives its blast from `item_damage` and scales that once in `_ready`. See `docs/systems/damage.md`. Rebalance the roster's bite here, not in each weapon `.tres`.

## An enemy is configured, not just a scene
One export on `Enemy` is what lets one scene stand in for several enemy types. Everything else about an enemy is still its `.tscn`.

- **`contact_weapon`** — the weapon that hurts on touch. It defaults to `Thorns`, so every existing enemy, debug scenario and test fixture keeps working untouched, and it is armed only when it is non-null. An enemy that should not hurt on touch clears it and gets its threat from something else (a ranged weapon, a death burst). Thorns hooks the body's own `Hitbox`, so the weapon and the hitbox travel together.

Everything an enemy does *not* share lives in an optional child node, so `Enemy.gd` stays the code every enemy needs: a splitter carries a `SplitOnDeath` node, a bomber carries an `AreaBurstOnEnter` node, and an enemy that does neither carries neither.

## The roster
An enemy type is a **scene**, not a class. `Enemy.gd` is the script every enemy runs, and everything that makes one type different from another lives in its `.tscn`: the sprite, the stats, the movement behaviour, and the optional child nodes that give it its trick.

| Type | Scene | Threat shape |
|---|---|---|
| Grunt | `src/Systems/enemies/Enemy.tscn` | The baseline. Walks at you and hurts on touch. |
| Bulwark | `src/Systems/enemies/EnemyBulwark.tscn` | A slow wall. Three times the grunt's health at a third of its speed, and it still hurts on touch. |
| Gunner | `src/Systems/enemies/EnemyGunner.tscn` | Shoots from 400 px with its own slower, longer-range `src/Resources/weapons/boss/GunnerPistol.tres`. No contact damage: its threat arrives as projectiles, so it asks you to break line of sight or close the gap. |
| Slimeling | `src/Systems/enemies/EnemySlimeling.tscn` | Dies into three smaller copies of itself. Slower than the horde. Its children keep half its scaled health and its speed and land in a ring around the corpse (`split_on_death` config). |
| Lancer | `src/Systems/enemies/EnemyLancer.tscn` | Walks in, telegraphs, then charges along the direction it locked. Winds up from 350 px with a ground stripe along the charge path. Hurts on touch, so the charge is what connects. |
| Toadstinker | `src/Systems/enemies/EnemyToadstinker.tscn` | Arms no weapon and detonates when it dies. Frailer and a little faster than the grunt: it wants to die next to you, and killing it at range is how you decline. |
| Blink | `src/Systems/enemies/EnemyBlink.tscn` | Chases, then reappears in a ring around you every few seconds. It keeps the contact weapon, so the repositioning is the threat. |
| Shieldbearer | `src/Systems/enemies/EnemyShieldbearer.tscn` | Flat armor on every side, so each hit lands for about half. Tougher and slower than the grunt: chip it down. |
| Swarmer | `src/Systems/enemies/EnemySwarmer.tscn` | Tiny, frailer than the grunt, grunt speed, weak touch, and arrives in packs of twelve. The pack is the threat, not any one body. |
| Egg Layer | `src/Systems/enemies/EnemyEggLayer.tscn` | Never chases or hurts on touch. Wanders away from you (`src/Systems/movement/bahaviour/egg_layer_movement_behaviour.gd`) and drops an egg every few seconds, up to a cap. Kill it or break its eggs. |
| Egg | `src/Systems/enemies/EnemyEgg.tscn` | Not a spawn row. A motionless enemy that holds the wave open and hatches into a hatchling after `egg_layer.hatch_time` (`src/Systems/enemies/hatch_after.gd`, with a swell telegraph for the last second). A killed egg never hatches; a hatching one pays no reward. |
| Hatchling | `src/Systems/enemies/EnemyHatchling.tscn` | Not a spawn row; only eggs produce it. Tough, hits hard, and charges, so it is a dodge threat. Not stage-scaled yet. |
| Territorial Giant | `src/Systems/enemies/EnemyTerritorialGiant.tscn` | Huge and calm until you step inside its ring (`src/Systems/movement/bahaviour/territorial_movement_behaviour.gd`), then it chases at your speed and hits hard. It calms once you stay beyond its leash for a few seconds. When the wave's spawning stops a calm one burrows away with no reward, so avoiding it cannot hold the wave open; an angry one calms first. |
| Boss | `src/Systems/enemies/EnemyBoss.tscn` | The stage's boss, with a weapon loadout of its own. See `docs/systems/spawners.md`. |
| Vault Baron | `src/Systems/enemies/EnemyFinalBoss.tscn` | The final boss: a scripted three-phase fight driven by `BossBrain`. See `docs/systems/final_boss.md`. |

Adding a type is therefore: copy `src/Systems/enemies/Enemy.tscn`, point the sprite at new art, change the stats, set its `description` (the Gamepedia's text for it), and add a row to the spawn table in `src/Scenes/Game.tscn`. No script changes, because the behaviour is duck-typed against the enemy.

The Gunner is the row that proves an enemy can be a *ranged* threat: it is the basic enemy with `contact_weapon` cleared, the shared `Pistol.tres` placed in its `WeaponHolder`, and `ChaseDistanceMovementBehaviour` walking it in to a firing distance instead of onto the player. Its pistol targets whatever is in the `damageable` group that its holder is not grouped with, which is the player: the `enemies` group is what keeps an enemy from shooting its own kind.

The numbers are `.tscn` data, so they are rebalanced without touching a script. That is also why `test/Systems/test_enemy_variant_loadouts.gd` compares one enemy against another instead of against a literal.

### The stats are the whole dictionary
`Stats.stats` is exported as a dictionary, and a scene that overrides it **replaces** the default dictionary rather than merging into it. A variant that sets only the three stats it cares about therefore loses `movement_speed` and `damage` along with everything else, and the enemy never moves. Every enemy scene writes the full dictionary out and changes the entries it wants.

### The collider has to match the art
The body collider is a circle around the drawn creature, so it scales with the sprite. A bigger sprite wearing the old collider is a wall the player walks straight through; a collider far larger than the art is a wall the player cannot touch. The roster's enemies share the 100x100 canvas the asset table specifies, so they share the basic enemy's collider.

### The art is trimmed to the creature
Each roster PNG is cropped to its visible pixels (alpha > 16), so the texture edge is the creature's edge. `Enemy.art_width` is the width the **creature** is drawn at, not the width of a canvas around it, and `Enemy._fit_sprite()` scales the texture so its width equals `art_width`. `Enemy.gd` is a `@tool` script, so the fit also runs in the editor: the scene shows the enemy at its in-game size and the blue collider lines up with the art. Setting `art_width` in the inspector re-fits it live. The fit is written on the `Node2D` container, not on the sprite, because the shared `idle` and `move` animations animate `Sprite2D:scale` and would overwrite it; `Enemy.drawn_width()` folds both scales together. The collider test compares the collider to that drawn width.

The art was padded before, so one creature's size was not comparable to another's. Trimming makes the sprite's visible size match its scene's `art_width` and lets the shadows below use the creature's own bounds.

### The shadow
Every roster enemy has a ground **`Shadow`** (a radial-gradient `Sprite2D` squashed into an oval) as a child of the rig `Node2D/Sprite2D`, so the idle/move scale animation grows it with the body. `show_behind_parent` keeps it under the sprite. Because the shadow sits under the fitted rig, its values are in texture pixels of the trimmed PNG, and they are derived from that texture's size `W × H`:

- `scale` x = `W / 64`, so the shadow is exactly the sprite's width.
- `scale` y = `0.32 ×` scale x, a flat oval.
- `position` y = `H / 2 − 0.0576 × H`, so the centre sits slightly above the sprite's bottom edge.
- The gradient's second stop is at `1` (not `0.956`), so the oval's fade reaches the edge of the shadow.

These values come from the EnemyGunner's hand-tuned shadow (`scale` (16, 5.12), `position` y 348.16 on a 1024x787 texture). `test/Systems/test_enemy_shadow.gd` checks every `Enemy*.tscn`.

The roster's art was generated as one six-creature sheet and cut up afterwards. `test/tools/extract_enemy_sprites.gd` does the cutting: it flood-fills the white backdrop in from the sheet's border, splits what is left into connected components and writes each one out as a 100x100 PNG. The grid in a generated sheet is never clean, so slicing it into equal rectangles cuts creatures in half.

The Gunner, the Slimeling and the Lancer were delivered as single images instead of being cut from the sheet, so their cells are not listed in the extractor's `CELLS` table. Running `extract_enemy_sprites.gd` would write padded 100x100 cut-outs over the trimmed art, so do not run it on the roster files without re-trimming them afterwards.

## Splitting
`SplitOnDeath` is an optional child on an enemy scene. It subscribes to the owner's `on_death` and spawns smaller copies of the enemy when it dies.

- **`split_scene`** — the scene the children are built from. Empty means the owner's *own* scene, which is the usual case: a scene cannot point at itself, Godot refuses the cyclic reference, so the fallback is the only way a splitter can split into copies of itself.
- **`split_count`** — how many children the split produces.
- **`split_scale`** — multiplies the children's damage and shrinks their collider and sprite. Health is `split_on_death.child_health_fraction` of the parent's current health stat (so stage and elite scaling carry over), speed is the parent's, and children land `spread_radius` px away, clamped to the arena.

A spawned child is told not to split again (`suppressed`), or the phase would never end: a phase ends when the enemy container is empty.

Two ordering rules the split path depends on:

- The children's stats are scaled **before** they enter the tree, because `Health._ready()` reads the health stat once and never looks again.
- The collider shape is a **shared sub-resource** of the scene, so it is duplicated before its radius is changed. Shrinking it in place would shrink every instance of that enemy scene.

The children are added with `call_deferred`, into the same container the spawner uses (`Nodes/Enemies`), because the death event fires from inside `Health.apply_damage` and touching the tree from a physics callback is a flushing error. `StageManager` ends a phase on `Nodes/Enemies.get_child_count() == 0`, so the children hold the phase open until they are dead too.

The shipped splitter is the Slimeling: three children at `split_scale` 0.6, with no `split_scene`, so every mini is another Slimeling. The sheet's jelly cell is not used because it is translucent, and a see-through enemy reads as a hole in the arena (`docs/visual_style.md`).

## Death burst
`AreaBurstOnEnter` is an optional child on an enemy scene. It subscribes to the owner's `on_death` and, when the enemy dies, damages everything in the `damageable` group inside its radius, then detaches itself. Its damage is the owner's `item_damage` stat times `enemies.death_burst.damage_fraction` (`3` today), read and enemy-softened once in `_ready`, so it tracks whatever `item_damage` the scene carries instead of a fixed number.

`detonation_delay` (seconds, default 0) postpones the blast and its visual (`ExplosionBurst`, sized to `blast_radius`); the burst reparents to the corpse's parent so it outlives the death animation. While it waits it draws a `DetonationFuse` (`src/Scenes/particles/detonation_fuse.gd`) as its own child: the creature's own sprite swelling, squashing on a quickening beat, shaking and heating to orange. The burst hides the corpse's `Node2D` container so its death spin does not play under that, and the fuse is freed with the burst when the blast goes off. The Toadstinker uses 1.0, and carries no `TextureBurstManager`: the swelling body is its death effect, not shards.

It is a group scan rather than a physics overlap: the enemy that died has just left the `damageable` group, so the corpse is not a target and everything else standing in the radius is. That includes other enemies.

## Charging
`ChargeMovementBehaviour` is a movement behaviour, so it is a node on the enemy scene like any other. It runs four states on a timer:

| State | What it does |
|---|---|
| `APPROACH` | Walks towards the target until it is within `stop_distance` |
| `WINDUP` | Stands still and faces the player |
| `CHARGE` | Drives along the direction locked at the end of the windup |
| `RECOVER` | Stands still, then goes back to `APPROACH` |

Two things about it are the mechanic rather than the tuning:

- **The direction is locked when the windup ends** and is not re-aimed during the charge. A charge that tracks the player is just a fast walk, and the player would have no way to dodge it.
- **The charge speed is a temporary `Stats` boost, not a velocity.** `Enemy._physics_process` clamps the velocity to `stats.get_movement_speed_px()` after the behaviour has run, so a behaviour that set `velocity = direction * 400` would be clamped straight back to walk speed. The boost is a `Stats` modifier, so it comes off again at the start of `RECOVER` — and on death, which the behaviour watches for on the enemy's own event bus.

## Blinking
`BlinkMovementBehaviour` is a movement behaviour node, like the charger. It chases normally, and every `blink_interval` it teleports to a random point in a ring around its target:

- **`blink_interval`** — seconds between blinks.
- **`blink_radius`** / **`min_blink_distance`** — the ring the creature reappears in, in pixels.
- **`fade_time`** — the reappearance fade.

The blink clears the velocity, so the creature does not carry its old heading into the new spot. The fade runs on the `Node2D` container rather than the sprite, because `HitFlashManager` tweens the sprite's own modulate and would wipe a fade placed there.

The shipped Blink uses the shared default sprite while its own art is pending; the behaviour is what the row adds.

## Front shield
`FrontShield` is an optional child on an enemy scene (only the final boss uses it now; the Shieldbearer has armor instead). It subscribes to the owner's `before_take_damage` and zeroes `final_amount` when `DamageContext.source` sits inside a frontal arc of the sprite's facing.

- **`half_arc_degrees`** — half the width of the protected arc, measured from the facing direction. The final boss uses it.
- The facing is the sprite's `flip_h`, which every movement behaviour already writes. A source with no position, or the owner itself, is not blocked.
- It is a targeting puzzle rather than a damage wall: every other roster type asks you to move, and this one asks you to move *around*.

## Packs and elites
Both are spawner rows rather than enemy scripts, so they apply to any scene:

- **`pack_size`** on `EnemySpawnEntry` — one draw spawns this many copies of the row's scene. The Swarmer row uses 12. A pack overrides the spawner's ordinary group size for that draw, and the spawn budget still caps it.
- **`elite_min_stage`** and the multipliers on `EnemySpawnEntry` — from that stage on, the row spawns the same scene with multiplied health and damage and a tint on its `Node2D` container. Every shipped row turns elite at stage 3. The tint lives on `Node2D` so the hit flash cannot reset it.

## Common vs special
The arena is a horde (Grunt, Swarmer) plus specials. The `enemies.rarity` block of `game_config.json` is the single source of spawn weights: commons weigh a lot, specials (Bulwark, Lancer, Toadstinker, Blink, Gunner, Shieldbearer) weigh little and carry a `base_health` that overrides their scene health. Keys and meaning are in `docs/systems/game_config.md`.

Each stage fields a few types per role: `enemies.roles` in `game_config.json` sets how many horde and special types, how often a draw is a special (`special_share`) and how many specials may be alive at once. Horde rows: Grunt, Swarmer. Everything else is a special and keeps `group_max` 1. The spawner rolls the roster in `start_wave()`.

## Dependencies
- `Stats` (child), `Health`, `WeaponHolder`, `ItemHolder`, `EventManager`, MovementBehaviour.

## Known limitations / TODOs
- The Swarmer still uses the shared default enemy sprite until its own art arrives: `src/Systems/enemies/EnemySwarmer.tscn` points at `src/Assets/enemies/spitter.png`. Replace the texture on the scene when the art ships. The Lancer now has its own `src/Assets/enemies/lancer.png`, the Blink its own `src/Assets/enemies/blink.png`, the Toadstinker its own `src/Assets/enemies/toadstinker.png` (full-resolution 1024px art, generated per `docs/visual_style.md`) and the Shieldbearer its own `src/Assets/enemies/shieldbearer.png`. The Toadstinker sets its own `art_width` (about 90px, a little under the roster canvas) and scales its colliders to match.
- The Swarmer is drawn small on purpose: its scene sets `art_width = 55` (the old 0.55 scale of the shared canvas) and keeps a smaller collider, so the collider test reads the drawn width rather than the texture width.
- Death handling uses animation_finished connect with a short anonymous callback — works but can be fragile if animations change. `_die` is re-entrancy guarded, so a duplicate `on_death` cannot restart the animation, but the callback still depends on the animation being named `death`.
- `StageManager` and `EnemySpawner` end a phase on `Nodes/Enemies.get_child_count() == 0`, so a corpse still holds the phase open for the remainder of its death animation.
- The charger's telegraph plays the shared `idle` animation. There is no windup clip, and `src/animations/enemy_animations.res` is shared with the player, so a charger needs its own animation library before it can telegraph with one.
- Behavior implementation details are delegated to movement behaviour nodes; those should be inspected if modifying AI.
