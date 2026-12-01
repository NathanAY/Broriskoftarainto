# Weapons

Purpose
- Define weapon resources and runtime behavior (aiming, firing, visuals) applied to holders.

Key scripts / scenes
- `src/Systems/weapon/BaseWeapon.gd` and multiple concrete weapon scripts (`melee_weapon.gd`, `projectile_weapon.gd`, `laser_weapon.gd`, etc.)
- `src/Systems/weapon/weapon_holder.gd` (class_name `WeaponHolder`)
- `src/Systems/weapon/weapon_builtin_effects.gd` (class_name `WeaponBuiltinEffects`) — binds/strips per-weapon built-in modifiers and resolves tooltip lines.

Data flow
- Inputs: weapon `Resource` templates (.tres) added to `WeaponHolder` via `add_weapon`.
- Processing: `WeaponHolder` duplicates resources, calls `apply_to` on weapons, creates sprite nodes and timers for firing logic; weapon scripts manage aiming and firing.
- Outputs: weapons may add stat modifiers, spawn projectiles, emit events via `EventManager`.
- Distances are authored in meters (see `docs/systems/stats.md`, "Units"): `weapon_range` (e.g. `1.0` m on the Fist, `0.66` m on the Death Aura, `1.33` m on the base resource) and a built-in knockback `strength` in m/s. Each converts to pixels only at the point of use.
- `ProjectileWeapon.projectile_speed` (m/s) is the weapon-level muzzle speed, authored in the same meter scale. `0` keeps the projectile scene's own speed in px/s; a positive value overrides it before the `projectile_speed_multiplier` stat is applied. The boss uses it to slow its shotgun pellets to `1.0` m/s so they can be outrun (`src/Resources/weapons/boss/BossShotgun.tres`).

Dealing damage
- Every damage source builds a `DamageContext` and calls `Damage.deal(ctx, event_manager)` — nothing else. A weapon hit sets `ctx.weapon`, which makes it a direct hit that procs on-hit effects; projectiles get it from `source_weapon`. The pipeline, crit, armor and the direct-hit rule are in `docs/systems/damage.md`.
- `AreaWeapon` and `ContactWeapon` also emit `on_attack` after each landed hit, because they have no shot of their own to report.

The `AreaWeapon` aura (`area_weapon.gd`)
- An `AreaWeapon` damages **every `damageable` node within `weapon_range` of its own `sprite_node`, on every timer tick** — an aura centred on the wielder, not a target that was picked and then exploded around. `weapon_range` is the whole of that reach: there is no second, hidden radius. An earlier version halved `weapon_range` into a private `radius`, so the card printed a range twice as large as the circle that dealt damage; the halving is gone and `try_shoot` damages the list `BaseWeapon._on_timeout` hands it instead of re-querying the selector. Paired with `AllTargetsInRangeSelector` (`src/Resources/weapons/aim/all.tres`).
- There is no impact point and no chosen target, which is why the visual is a ring rather than a hit spark. `try_shoot` spawns `src/Scenes/particles/area_damage_burst.tscn` per tick, placed at `sprite_node.global_position` because that sprite is what the selector measures from (and it orbits the holder at `weapon_orbit_radius`, so the aura centre is offset from the character by up to that much). Because `_on_timeout` calls `try_shoot` only when it found a target, the burst appears only when something is actually in range.
- The burst's `radius` (pixels) is set from `get_range_px()` rather than authored, so the drawn circle cannot drift from the number damage is measured against. The effect itself, and the authoring traps common to every VFX here, are in `docs/systems/effects.md`.
- The weapon is `src/Resources/weapons/DeathAura.tres`. It used to be called Knife, which described neither the sprite (`circular_saw.png`) nor the behaviour. It pulses at **half rate** — `base_attack_speed = 0.5`, so its firing timer waits 2s at a character's baseline `attack_speed` — which puts it in the snipe/burst archetype of `docs/systems/balance.md` §4.2 and halves its `WB_raw` against the `BaseWeapon` default of 1.0. The damage is tagged `melee` and is unaffected by `area_size_multiplier` — that stat only scales `src/Scripts/explosion.gd`. Its `weapon_range` is `0.66` m, which is both the number the card prints and the aura's actual reach.

The SMG (`src/Systems/weapon/smg_weapon.gd`, `src/Resources/weapons/Smg.tres`)
- A `ProjectileWeapon` that trades per-bullet damage for fire rate (`base_attack_speed` 2.5 against the Pistol's 0.9, damage well below it) and pays for it in accuracy: each bullet is rotated a random angle within `±spread_angle` degrees of the aim line, so at range part of a burst misses. The spread shows on the card as a `Spread` row via `tooltip_details()`. Pinned by `test/Systems/weapon/test_smg.gd`.
- Its sprite is the full-resolution `src/Assets/weapons/smg.png` (283x250). `WeaponHolder._create_visual` scales any sprite wider than `AssetSizes.WEAPON_SPRITE` down to that width (never up), the same draw-time fit enemies use, so no weapon art is re-exported smaller. It is picked up automatically by the shop, starter menu and gamepedia, which scan `src/Resources/weapons/`.

`ProjectileWeapon.spawn_projectile(from, dir)` builds a fully configured projectile (stats, pierce, damage, friendly fire) and adds it to the scene without emitting `on_attack`; `shoot_projectile` wraps it with a target and the event. `projectiles_per_attack()` is 1, or `pellet_count` on the Shotgun. `WeaponHolder.ranged_only` and `hold_fire` exist for the Miner (`docs/systems/characters.md`).

Weapon tooltip contract (`BaseWeapon`)
- `ItemTooltip.weapon_card_rows` owns the card's row format; a weapon only reports *what* to show, through two virtual methods on `BaseWeapon`. `tooltip_details()` returns extra `[label, value]` rows for numbers only the subclass knows — `ShotgunWeapon` adds `Pellets` — and `has_tooltip_range()` lets a weapon drop the shared `Range` row: `ContactWeapon` returns `false`, because Thorns damages whatever enters the holder's hitbox and has no reach to report. Adding a weapon type therefore means overriding these on the weapon script, never adding an `if weapon is ...` branch to `ItemTooltip`.

Damage per stage (`BaseWeapon`, `Damage.deal`, `StageManager.go_to_phase`)
- Every direct hit adds its final damage (after armor) to `damage_this_stage`. The card's `Stage Damage` row, always the card's last line, shows it. The number keeps its value through the shop, so the shop shows the stage just fought, and `start_new_stage()` clears it with `reset_stage_damage()` when the next stage begins.
- Secondary damage (explosions, orbs, poison ticks) has no weapon behind it, so it is not counted.

Debug visibility (`weapon_holder.gd`, `weapon_visual.gd`)
- A weapon is a `Resource`, so it can never be a child itself. `WeaponHolder._create_visual` therefore builds the one node per weapon that represents it in the tree: a `WeaponVisual` (a `Sprite2D` subclass) child of the `WeaponHolder`, named after the weapon (`Shotgun`, and `Shotgun2` for a second copy).
- `weapons` stays the single source of truth. There is no weapon -> node lookup table: `BaseWeapon.sprite_node` points at the weapon's own `WeaponVisual`, and the node points back through its exported `weapon` field, so selecting the node in the inspector shows the weapon. `_reposition_weapons` and weapon scripts (spawn position, aim, melee) all read `sprite_node` directly. `remove_weapon` frees it via `BaseWeapon.remove_from`.
- `WeaponHolder.tscn`'s root is a `Node2D`, not a `Node`: a `Node2D` under a plain `Node` does not inherit the canvas transform, so the visuals would sit at the world origin instead of orbiting the holder.
- The visual's `z_index` is 1 because it used to be appended as the last child of the holder; nesting it under the `WeaponHolder` changes the tree order, and the bump keeps the weapon drawn on top of the holder's other visuals.
- In the editor, run the game and use the Scene dock's **Remote** tree - these nodes only exist at runtime.

Dependencies
- `WeaponHolder` depends on the owning node (holder) exposing `Stats` and `EventManager` where applicable.

Built-in modifiers (`BaseWeapon.modifiers`)
- Each weapon `.tres` can declare per-weapon built-in effects in the exported `modifiers` Dictionary, keyed by effect name (`src/Systems/weapon/BaseWeapon.gd`). Keys not in the registry are ignored, so the system is extensible.
- Two kinds of effects:
  - Hit-event effects (`knockback`, `poison`, `explosive_shot`): `WeaponBuiltinEffects.attach_for_weapon` instantiates the existing modifier script (`knockback_modifier.gd`, `poison_modifier.gd`, `projectile_explosion_modifier.gd`), applies the config, sets `bound_weapon` to this weapon instance, and adds it under the holder's `WeaponHolder`. Because each bound modifier only reacts to events whose `weapon` matches its bound weapon, effects never leak across weapons (e.g. the Death Aura's poison never fires on fist hits, and the Shotgun's explosive shot only fires on its own pellets). A built-in modifier script must subscribe via `_subscribe` for that scoping to apply.
  - Spawn-time effects (`pierce`): merged into the projectile's `properties` in `ProjectileWeapon.shoot_projectile` on top of the `projectile_pierce` stat (pistol pierce = stat + 1).
- Config schema: `modifiers = { "knockback": {"strength": 0.83, "duration": 0.2}, "poison": {"chance": 0.5, "duration": 3.0, "tick_interval": 1.0, "max_stacks": 3}, "explosive_shot": {"fraction": 0.2, "radius": 0.21}, "pierce": {"amount": 1} }`. A `knockback` `strength` is in m/s (0.83 m/s on the Fist, 0.4 on the Pistol); an `explosive_shot` `fraction` is the share of the triggering hit's damage the explosion deals (the Shotgun uses 0.2, per `balance.md` §6.2's +20% on-hit-rider budget).
- Lifecycle: `BaseWeapon.apply_to` attaches bound nodes; `WeaponHolder.remove_weapon` → `BaseWeapon.remove_from` detaches them (unsubscribing + freeing) via `WeaponBuiltinEffects.detach`. `WeaponHolder.add_weapon` duplicates each template, giving every holder an independent weapon instance and per-holder isolation.
- Tooltips: `ItemTooltip.tooltip_lines` appends one human-readable line per declared effect (`WeaponBuiltinEffects.builtin_tooltip_lines`), e.g. `pierce: 1`, `knockback: 0.4 m/s`, `poison: 50% chance, 3.0s`, `explosive shot: 20% of hit damage`.

Weapon slots, combining and rarity
- `WeaponHolder.max_weapons` caps how many weapons a holder carries; `0` is no limit. Only the player's holder sets it (`6`, in `src/Systems/Character.tscn`). Enemies keep `0` because the boss carries up to ten.
- `BaseWeapon.rarity` goes common → uncommon → rare → epic → legendary and multiplies `base_damage` by `RARITY_DAMAGE_MULTIPLIERS` (1 / 1.3 / 1.6 / 1.9 / 2.5). Read the scaled number through `rarity_damage()`; `current_damage` and the weapon card both do. `flat_weapon_damage` is added after the multiplier, so it is not scaled.
- Two weapons combine when they share a `name` and a rarity (`BaseWeapon.can_combine_with`). `WeaponHolder.combine(weapon)` removes the duplicate and raises `weapon` one rarity. Legendary does not combine.
- `add_weapon` returns `false` when the holder is full and nothing combines. When it is full and a duplicate is equipped, it raises that duplicate's rarity instead of equipping. Below the limit it never combines on its own, so the player may hold two copies.
- In the shop (`src/Scenes/menu/shop_menu.gd`) a weapon tile that has a duplicate carries a **Combine** button in place of its name, coloured as the rarity the merge produces. Every equipped weapon tile also has a **Sell +n** button along its top edge: it removes the weapon and pays `ItemPriceAnalyzer.get_sell_price` (50% of the shop price). Pinned by `test/Systems/menu/test_shop_weapons.gd`. Clicking the tile itself does nothing. A weapon offer with no free slot and no duplicate has its Buy button disabled and reads "No free slot".
- `IconCard.set_display` paints a non-common weapon's tile border with `BaseWeapon.RARITY_COLORS` (green, blue, violet, gold). Common keeps the plain border.
- The shop and the character menu both head the list with `WeaponHolder.slots_title()` ("Weapons 2/6") and pad it with one `IconCard.make_empty_slot()` rectangle per `free_slots()`. A holder with no limit gets the plain "Weapons" and no padding.
- Pinned by `test/Systems/weapon/test_weapon_rarity_combine.gd`.

Known limitations / TODOs
- Weapons are resource-duplicated at runtime which is fine but requires careful `duplicate(true)` behavior for deep-copy correctness.
- No explicit pooling for projectiles shown; potential performance work if many projectiles spawn.

## Range is measured to the target's hitbox edge
Every target selector in `src/Systems/weapon/target/` (closest, all-in-range, lowest/highest HP, random) decides "in range" with `TargetSelector.reach_distance()`: the distance to the edge of the target's circular `Hitbox` (falling back to its `CollisionShape2D`, then to its centre), not to its centre. A big creature such as the Toadstinker is therefore targeted as soon as its body is in reach, and "closest" orders by the gap to the edge. Every enemy gains its own hitbox radius of reach this way, so rebalance `weapon_range` if a weapon starts to feel long. Pinned by `test/Systems/weapon/test_target_selector_edge_distance.gd`.

## Melee swing: rectangle segments
`src/Systems/weapon/melee_weapon_node.gd` (the fist) does not damage by overlap. When the swing starts it hits what the fist itself covers (the rectangle from its centre to its tip). Its forward flight is then split into `SEGMENTS` (4) stretches of `weapon_range / SEGMENTS`; each time the fist **arrives** at the end of a stretch it hits the rectangle that stretch just covered, as wide as the fist, starting where the previous rectangle ended. Rectangles are measured to the fist's tip (half its collider length ahead of its centre), so the last one ends exactly where the fist's front stops: nothing past the visible reach is ever hit, and a far target is not hit until the fist has got there. A target is hit at most once per swing, and the wielder never. Each target a swing connects with plays one random `BaseWeapon.hit_sound` (the `weapon/hit/sandback_punch/hit_impact_*.wav` clips), on top of the swing's `attack_sound`. A projectile plays its source weapon's `hit_sound` for each hit it lands (Pistol, SMG, Shotgun), in `projectile.gd::do_damage`. Every landed hit goes through `BaseWeapon.play_hit_sound()`, which plays nothing for a weapon with an empty list. A projectile hit that crits also plays one random `BaseWeapon.hit_sound_crit` clip (the `weapon/crit/ricochet_*.wav` set on Pistol, Smg, Shotgun and BossShotgun), via `play_hit_sound_crit()`, after `Damage.deal` reports `is_crit`. A projectile scene can also carry its own `Projectile.hit_sounds` (one random clip per hit, no weapon needed): `src/Systems/weapon/LightningProjectile.tscn`, spawned by modifiers, uses the `src/Assets/sounds/lightning/` set. Pinned by `test/Systems/weapon/test_lightning_projectile_sound.gd`. Thorns (`contact_weapon.gd`) plays its `hit_sound` per contact hit. Death Aura (`area_weapon.gd`) plays its `attack_sound` once per pulse and its `hit_sound` per enemy hit. The fist's `Area2D` supplies only the fist's size; monitoring is off. Two earlier versions got this wrong: one stretched that area by the swing speed (everything along the path was hit the instant the swing started), and one placed each rectangle a stretch *ahead* of the fist (enemies behind the one it was hitting took damage). Pinned by `test/Systems/weapon/test_melee_segment_hits.gd`.
