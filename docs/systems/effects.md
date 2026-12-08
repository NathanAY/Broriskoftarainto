# Effects

Purpose
- Every visual the game spawns to answer "what just happened" — impact sparks, blast fireballs, damage flashes, death shards — and the shared rules for authoring one.

Key scripts / scenes
- Three families, and the split is deliberate rather than historical:
  - **Manager-attached** (`src/Scenes/effects/`, `src/Scenes/particles/particle_effect_manager.gd`) — long-lived nodes that live as children of an *actor*, subscribe to that actor's `EventManager`, and spawn something per event. `HitFlashManager`, `TextureBurstManager`, `ParticleEffectManager`.
  - **One-shot emitters** (`src/Scenes/particles/area_damage_burst.tscn`, `src/Scenes/particles/explosion_burst.tscn`) — stateless scenes spawned *by* the gameplay node that caused the event, parented to it, and self-freeing.
  - **Attached surfaces** (`src/Systems/PortalVortex.tscn`, `src/Scenes/particles/portal_aura.gd`) — long-lived visuals that belong to one world object rather than to an event: the portal vortex (a shader) and the portal aura (particles + drawn rune rings); see their sections below. The per-projectile enemy rim (`src/Systems/weapon/enemy_projectile_outline.gdshader`) is the same idea on a shorter-lived object.
- Nothing in any of them contains combat logic. A manager reacts to an event that already happened; it never decides whether something happened.

Data flow
- Triggering: all three managers subscribe on `EventManager` events (`before_take_damage`, `after_take_damage`, `on_death`), so they are downstream of `Health` and inherit its dead-check for free — a corpse plays no further effects. See `docs/systems/event_manager.md`.
- One-shot emitters are called directly by the node whose behaviour they depict (`area_weapon.gd`, `explosion.gd`), because the thing they show is a property of *that* node's own radius and position.
- Cleanup: managers parent their spawn to the scene and connect `finished` / a lifetime tween to `queue_free`. A one-shot emitter's parent outlives it.

## The three rules that decide whether an effect works

These are the traps. Each one cost a rebuild to find, and none of them is visible from reading a `.tscn`.

### 1. The drawn size must come from the same number the damage was measured against

This is the rule the whole folder exists to enforce. An effect that authors its own size, or reads a second radius, drifts from the gameplay the moment that gameplay is retuned — and the player is the only one who can tell.

- `area_damage_burst.gd` takes `radius` from `BaseWeapon.get_range_px()`, the same conversion the `AllTargetsInRangeSelector` measures against.
- `explosion_burst.gd` takes `radius` from `Explosion.get_radius_px()`, which is also what the `CollisionShape2D` takes — and which already has `area_size_multiplier` folded in. So a Soldier's `+30%` blast looks 30% bigger, not just hits 30% bigger.
- Both set these **before** `add_child`, because `_ready` is what applies them, and they are added to the scene before `global_position` is written: an unparented `Node2D` has no parent transform to compose, so writing `global_position` first would store the world position as a *local* one and land the effect an offset away.

**Do not retarget a `ParticleProcessMaterial` in place.** A `PackedScene`'s sub-resources belong to the scene, not the instance, so writing the shared one leaks one weapon's range into the next explosion's. `area_damage_burst.gd` duplicates each material first; `explosion_burst.gd` avoids the problem entirely by scaling the *node*.

### 2. An emitter only obeys its parent if `local_coords = true`

The default is **`false`**, which simulates particles in world space and makes the emitter ignore its own parent's transform completely. A node whose `scale` is set correctly in `_ready` can therefore draw every particle at the size it was authored at — the scale is real and has no effect.

`explosion_burst.gd` scales itself by `radius / ExplosionBurst.BASE_RADIUS` and relies on this, which is why every layer in that scene sets `local_coords = true`. `test/scenes/effects/test_explosion_burst.gd` asserts it on each layer: an earlier version of that suite checked `burst.scale` alone and passed while the bug was live, because the value it read was correct and the particles ignored it.

### 3. The shipped particle art cannot be tinted, only replaced

`src/Assets/particles/particle_1.png` .. `particle_27.png` are drawn in the project's Borderlands style, whose defining feature is a heavy inked black outline — **53-72% near-black pixels** across the set, measured. A particle emitter tints its texture, and a tint cannot separate ink from fill: multiplying black and white by the same colour yields the same dark colour, so a fire layer built on those textures renders as a **black blob** regardless of its gradient. Additive blending does not rescue it, because additive *adds* the outline rather than discarding it.

This is a property of the art style, not of the emitters, and it does not affect effects that tint toward the art's own palette — the hit sparks and the Death Aura ring use the outlined textures as intended.

`test/tools/make_soft_particles.gd` generates the ink-free sprites: the four the explosion uses (`particle_glow`, `particle_smoke`, `particle_spark`, `particle_shard`) and the tree sprout's `particle_leaf` as pure luminance falloff on transparency. Regenerate rather than hand-editing:

```
godot --headless --path . -s res://test/tools/make_soft_particles.gd
```

Two details in that generator are load-bearing, not taste:

- **Alpha is not one profile for all four.** The additive sprites carry their shape in brightness and want a flat-alpha interior, or the edge shows as a hard disc. `particle_smoke.png` needs alpha that *decays with luminance*, or the noise in its radius turns an opaque region into a lumpy opaque silhouette — a flat grey ball at the centre of every blast.
- **The generator is seeded and deterministic.** Regenerating produces byte-identical PNGs, so a sprite never shifts under a committed scene.

## The explosion blast (`explosion.gd`, `explosion_burst.tscn`)

- `Explosion` used to draw its own visual: a `_draw()` painting one flat, half-transparent white circle at the blast radius, fading over the damage window. It read as a placeholder rather than as a blast — no shape, no direction, no aftermath. The `_draw()` is gone.
- Six layers, in draw order: `Debris` (gray chunks from `particle_3.png`, normal blend — deliberately inked, unlike the fire layers), `Shockwave` (debris thrown out to the blast edge — the layer that tells the player how far it reached), `Smoke`, `Fireball`, `Sparks`, `Flash`. The four hot layers share a `CanvasItemMaterial` with `blend_mode = 1` (add); `Smoke` blends normally because it is meant to be dark, and it is drawn *under* `Fireball` for that reason — on top, it punches a flat grey hole through the middle of the fire. Note `GPUParticles2D` has no `blend_mode` property of its own; additive is a material.
- **The node outlives its damage window.** `duration` (0.15s) is when the `CollisionShape2D` is switched **off**; `visual_duration` is when the node frees itself, and it exists only because it is the burst's parent. Splitting the two is what stops a blast from hurting things that walk into the smoke afterwards. `visual_duration` is floored by `ExplosionBurst.get_longest_lifetime()`, so retuning a layer's lifetime in the editor cannot leave the tail truncated.
- The shockwave's travel (speed × lifetime) is tuned to `ExplosionBurst.BASE_RADIUS`, so the ring lands on the blast edge once the node is scaled. The burst frees itself after its longest layer, so it can be parented anywhere.
- Also spawned by `AreaBurstOnEnter` (enemy death burst) at its own radius; the Toadstinker sets `detonation_delay = 1.0`, so the blast and damage land a second after it dies. That second is telegraphed by `DetonationFuse` (`src/Scenes/particles/detonation_fuse.gd`), which draws the dead creature's own sprite swelling and heating in `_draw()`. It keeps the default `z_index`: the arena floor sits at 0, so anything below it is drawn under the floor. See `docs/systems/enemies.md`.
- Spawned by `projectile_explosion_modifier.gd`, and `bomb_on_hit_modifier.gd`.

## The `AreaWeapon` aura ring (`area_damage_burst.tscn`)

- An aura has no impact point and no chosen target, so its visual is a ring rather than a hit spark: shards thrown outward that arrive at the aura's edge exactly as they die, plus a short flash where the pulse was born. `area_weapon.gd` spawns it per tick at `sprite_node.global_position`, because that sprite is what the selector measures from (and it orbits the holder, so the aura centre is offset from the character).
- `AreaDamageBurst.START_FRACTION` (0.55) is where along the outward leg the shards start. Below 1 so they travel outward as they fade; at 1 they would sit on the damage edge from the first frame and read as a static ring.
- The rim's damping is forced to 0 at runtime: damping bleeds speed, so shards stopped well inside the radius and the ring looked smaller than the real reach. Hit reach itself is measured to the target's hitbox edge (`TargetSelector.reach_distance`), so `AreaWeapon.visual_radius_px(targets)` draws the ring `range` plus the largest hitbox radius among the targets hit that tick (no fixed margin, so it stays right at any range).
- Speed is derived from radius as well as position — a longer aura has to take longer to cross, or its shards reach the edge at full brightness and keep going, drawing damage past what was hit.

## The poison bubbles (`poison_particles.tscn`)

- A looping `GPUParticles2D` of small green motes rising off a poisoned actor. It is a status visual, not an event visual, so it is neither a manager nor a one-shot: `src/Systems/Items/Buffs/poison_effect.gd` adds one to the entity that owns the poisoned `Health` node, feeds it the stack count, and tells it to fade when the poison expires. Nothing is wired in any actor scene, so every enemy and character gets it; it can also be dropped under any `Node2D` by hand and driven with `set_stacks()`.
- **Density follows stacks through `amount_ratio`, not `amount`.** Writing `amount` restarts the emitter and wipes the live particles, so the effect would pop on every new stack. `PoisonParticles.FULL_STACKS` is where the density tops out — a fixed number rather than the modifier's `max_stacks`, which can be in the hundreds and would leave one stack invisible.
- The emission area is sized from the body sprite at `Node2D/Sprite2D` (rule 1), through a duplicated material (same shared-sub-resource trap as above). `local_coords` is left `false` on purpose here: the bubbles trail behind a moving actor instead of riding along with it.
- Visual check: `.\run_scene_shot.bat res://test/tools/poison_preview.tscn res://poison_shot.png 120` — four bodies at 1, 3, 6 and 10 stacks.

## Actor-attached managers

| Manager | Subscribes to | Spawns | Notes |
| --- | --- | --- | --- |
| `HitFlashManager` | `before_take_damage` | a sprite `modulate` tween | Colour keyed to damage type/tags: poison=green, melee=red, explosion=yellow, ranged=white. |
| `ParticleEffectManager` | `after_take_damage` | `hit_particles.tscn` (full circle) + `directional_hit_particles.tscn` (35° cone) | Amount scales with `fraction_of_max_health`, capped at `MAX_PARTICLES`; 30% goes omni, 70% is aimed away from `ctx.source`, so a huge hit still reads as a splash, biased toward the hit direction. |
| `TextureBurstManager` | `on_death` | `TextureBurst.tscn` | Breaks the death frame like cracked glass: 9-13 random radial cracks from a jittered impact point, joined by ragged rings (`TextureBurst.crack_pieces()`), clipped to the frame. That gives ~35 textured `Polygon2D` pieces, small splinters near the impact and big slabs at the edge; splinters fly faster. UVs are absolute pixels, so flips and atlas frames just work. Strength from the killing blow, speed from overkill; the base outward speed is high enough that a tiny hit (sandbox enemies have 100k health) still visibly spreads. Damping grows with `sqrt(speed_multiplier)`: speed is uncapped, so without it a 1-health enemy one-shot by a fist (~40x boost) threw every piece thousands of pixels off-screen before it faded. |

Each reads `get_parent().get_node_or_null("EventManager")`, so all three are only as reliable as that child existing on the owner.

## Visual checks

Tests assert structure, not looks — no suite can tell you a blast reads as fire rather than as a black blob. Render one:

```
.\run_scene_shot.bat res://test/tools/explosion_preview.tscn res://explosion_shot.png 12
```

The `frames` argument is the third parameter and matters: the shot tool's built-in settle lands on the target's *first* frame, which for a sub-second particle burst is the least representative moment available. `test/tools/explosion_preview.tscn` spawns a fresh row of blasts every few frames at three radii, so any frame count leaves blasts at a spread of ages on screen at once.

## The enemy projectile rim (`enemy_projectile_outline.gdshader`)

- Player and every ranged enemy (the Gunner, the stage boss) fire the same `src/Systems/weapon/Projectile.tscn`, so the sprite alone does not say whose shot it is. `ProjectileWeapon.spawn_projectile` calls `Projectile.set_enemy_outline()` when the shooter is in the `enemies` group, which assigns this `canvas_item` shader to the sprite's material.
- It is an **alpha-edge rim**: a texel is painted `outline_color` (red) when its own alpha is below `edge_threshold` but a neighbour `outline_width` texels away is above it. `outline_width` is in source-texture pixels because the projectile is drawn at the scene's ~0.2 root scale, which puts 8 texels at roughly 1.5-2 screen pixels of rim. The shot art is a solid ring inside a soft glow, so the 0.4 threshold sits on the ring's visible edge rather than out at the faint end of the glow.
- **The material is shared, not a `Projectile.tscn` sub-resource.** Every enemy shot points at one lazily-built `ShaderMaterial` cached on `Projectile`. The uniforms never vary per projectile, so rebuilding it per shot would only allocate, and one material lets the 2D renderer batch the shots into a single draw. It is deliberately built in code rather than authored as a sub-resource: a sub-resource is shared by **every** instance of the scene, the player's shots included (the same trap as rule 1 above).
- The final boss's coins do not get it. `BossBullets.fire` builds its own `Projectile`, sets the coin texture and never calls `set_enemy_outline`, so the unique coin art stays clean.
- Pinned by `test/Systems/weapon/test_enemy_projectile_outline.gd` (the enemy shot gets the material, the player's does not) and the coin case in `test/Systems/boss/test_final_boss.gd`.

## The portal vortex (`portal_vortex.gdshader`, `PortalVortex.tscn`)

The portal is one ring sprite with a **transparent hole** in the middle, and the gate surface inside that hole is one of the project's two shaders (the other is the enemy projectile rim above).

- **Why a shader rather than particles.** The effect is coherent rotation: a spiral turning as one surface. A `GPUParticles2D` can only produce many independently moving points, which reads as sparks or fireflies rather than a vortex, and it cannot fill the hole evenly. The shader gets the circular mask for free as well.
- **Why a child drawn first, and why `COLOR *=`.** `StageChoicePortal` writes `modulate = tint` in `_ready` — red for the final boss, pale blue for one more stage — and a child CanvasItem inherits that multiply. The shader's last line is `COLOR *= vec4(rgb, mask)`, which is what makes the vortex take the portal's colour instead of staying neutral. The vortex is the **first** child so the ring `Sprite2D` draws over it: the quad is square and wider than the gate, and the stone is what crops it.
- **The gate surface is sized from the sprite, not authored a second time.** The ring art is authored at 500x500 and the scene scales the `Sprite2D` by 0.192, so the quad copies both the sprite's texture size and its scale in `_ready` (`portal_vortex.gd`). The `QuadMesh` is duplicated first: a scene instance shares its sub-resources, so two stage portals would otherwise write the same mesh. Same trap as the shared `ParticleProcessMaterial` under rule 1 above.
- **The mask radius is tied to the art, and the hole is not centred.** `hole_radius` is 0.34 UV. The shipped hole reaches 0.292 from the canvas centre at its farthest axis — it sits 6.5px above the middle of the 500px source, which is why a mask sized to the hole's own radius left a one-pixel line at the top of the ring. 0.34 tucks it ~0.048 under the stone there and stays inside the ring's silhouette (the stone band is ~86px thick), so the disc's own edge never emerges. `test/Systems/test_portal_vortex.gd` measures the PNG along four axes and fails if the mask stops covering the hole plus a tuck, or starts poking out from behind the stone.
- **Both portals share the art and the shader.** `ShopPortal.tscn` and `StageChoicePortal.tscn` each instance `PortalVortex.tscn`; only the stage portals carry a tint.
- **`src/Assets/portal.png` is not pre-downscaled, and it is one of the textures with mipmaps** (the boss coin and enemy sprites are the others). A 96px bake looked soft because the sprite is then upscaled by the `Area2D` (2x since the portals grew by a third); the 500px source scaled in-scene keeps the crafted detail. It is minified every frame (more when the camera zooms out), so mipmaps + `texture_filter = Linear with Mipmaps` on the `Sprite2D` are what stop it aliasing.

Visual check — the vortex animates, so pass extra frames:

```
.\run_scene_shot.bat res://test/tools/portal_preview.tscn res://portal_shot.png 30
```

`test/tools/portal_preview.tscn` shows the final-boss (red), extra-stage (blue) and shop (gold aura) portals side by side on arena-floor tan. Its backdrop sits at `z_index = -10`: the portals are at -1, so a backdrop at the default 0 hides them and the shot comes out blank.

## The portal aura and entry animation (`portal_aura.gd`, `portal.gd`)

Both portal scenes are drawn at `scale = 2` (they were 1.5 — a third bigger) and carry an `Aura` node after the ring sprite, so its motes draw over the stone.

- **`PortalAura` (`src/Scenes/particles/portal_aura.gd`) is the looping cousin of `SpawnPortal`.** Glow motes (`particle_glow.png`, additive, rule 3) are born on a ring outside the stone and pulled into the hole while orbiting, plus a rim glow and two counter-rotating dashed rune rings drawn in `_draw()`. The particle material is built in code per instance, so there is no shared sub-resource to duplicate.
- **Sized from the sprite (rule 1)** — `radius` is the sibling `Sprite2D`'s texture width × its scale / 2, the same rect the vortex copies. `local_coords = true` (rule 2) so the motes follow the portal's 2x scale.
- **Colour is `color` × the portal's `modulate`.** The stage portals leave `color` white and get their red / blue from `StageChoicePortal.tint`; `ShopPortal.tscn` sets a gold `color`, the spawn portal's hue brightened to read on the tan floor.
- **The pull is doubled over the pure-kinematics value.** `0.5 * accel * lifetime²` would land a mote at `SWIRL_INNER`, but orbit velocity adds tangential speed that fights the pull, and at the kinematic value the motes never left the outside of the stone.

**Entry animation.** `Portal` (`src/Systems/portal.gd`) is the shared base of `ShopPortal` and `StageChoicePortal`. Pressing Enter runs `default_action()`, which does *not* act at once:

1. Disables its own interaction (a second Enter is ignored via `is_entering`), disables the player's `Movement` node, and calls `aura.surge()` — the motes and rune rings speed up to 3x.
2. `_on_entry_started()` — the shop portal flies every pickup in here (see `docs/systems/ui_shop_portal.md`).
3. The player slides to the centre (`PULL_DURATION`), then shrinks, fades and spins two full turns down into the hole (`SINK_DURATION`). Two full turns, so the body ends at its start angle and needs no snap back.
4. `PortalAura.flash()` — a shockwave ring, a fading core and a spark burst — spawned under the portal's *parent*, because the shop portal frees itself in the next step. It is `PROCESS_MODE_ALWAYS`, since the shop pauses the tree on the same frame.
5. `_on_entered()` — the portal's real action (open the shop / emit `chosen`).
6. The player pops back out on a tween owned by the **character**, not the portal: it survives the portal being freed, and for the shop it is paused with the tree, so the pop plays as the shop closes. Movement is re-enabled at its end.

The interaction menu is a child of the portal and would grow with it, so `Portal._ready()` counter-scales it to `MENU_SCALE` (the 1.5x it had before). `interaction_radius` grew in proportion (133).

Pinned by `test/Systems/test_portal_entry.gd`.

## The tree sprout (`tree_sprout.gd`)

- **What it shows.** For `trees.sprout_time` a green glow spreads over the ground (ellipses, squashed by `GROUND_SQUASH` for the floor's angle), gold-veined roots creep out, gold sparks rise and leaves spiral in. At the end it emits `sprouted`, bursts (leaves thrown up and falling under gravity, a gold shower, a shockwave ring, a flash) and frees itself after `BURST_TIME`.
- **Script only, no `.tscn`.** Every emitter and its material are built in `_ready()` per instance, so the shared-sub-resource trap cannot happen. All emitters set `local_coords = true` (rule 2).
- **Leaves use `particle_leaf.png`**, generated by `test/tools/make_soft_particles.gd` (rule 3): luminance only, tinted by a random pick between `leaf_dark` and `leaf_light`. Leaves blend normally so the green holds on the tan floor; the gold sparks are additive.
- **Sized from the tree (rule 1).** `TreeSpawner` passes half of `EnemyTree.tscn`'s `art_width` as `radius`.
- **`TreeSprout.grow_in(tree)`** pops the tree up out of the ground with a back-ease overshoot. It writes the `Enemy`'s visual container (scale plus a y offset that keeps the art's bottom edge planted) and ends exactly on the fitted scale; `test/Systems/test_tree_spawner.gd` pins that.
- **`TreeSprout.despawn(tree)`** is the same effect run backwards: the tree sinks into the ground over `GROW_TIME` while the leaf and gold bursts fire at once and the ground glow and roots close. It stops a `grow_in` still in flight first. Before sinking it removes the tree from `damageable` and latches `Health.is_dead`, so a hit during the sink cannot fire `on_death` and pay loot. `TreeSpawner.clear_trees()` calls it when the stage's boss is killed.
- **Visual check:** `.\run_scene_shot.bat res://test/tools/tree_sprout_preview.tscn res://scene_shot.png 80` shows a row of sprouts at different ages, oldest on the right.

## Known limitations / TODOs
- No pooling. `Explosion` holds a five-layer burst for ~0.9s and `AreaDamageBurst` runs per weapon tick, so every spawn is a fresh node plus its materials. Fine at current rates; this is the first thing to pool if effects ever stack up.
- The explosion's sprites break from the project's art style on purpose (rule 3). A Borderlands-inked explosion needs a shader or a re-think of the art direction, not a different gradient. The portal vortex and the enemy projectile rim are the project's only shaders so far, so that route is now open.
- `HitFlashManager` and `ParticleEffectManager` scale their effect off damage taken; the only camera feedback is the player camera's screen shake (`src/Scripts/camera_2d.gd`: a small kick on the player's `on_attack`, a bigger one on `after_take_damage`, scaled by the options slider, see `docs/systems/options.md`). There is no hit-stop and no impact variety — every hit on a given weapon looks the same.
- `particle_effect_manager.gd` uses `@onready` to reach its parent's `EventManager`, so it reads as `null` while detached. It is only ever used as a scene child, so this has not been fixed.