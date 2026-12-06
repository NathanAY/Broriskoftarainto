# Damage

Purpose
- One pipeline every hit goes through, and the rules every hit obeys: crit, armor, listener order, and which hits count as a direct hit.
- Items and weapons hit the same way: an item modifier's own hit (shuriken, needle, reflect) is a direct hit, so it fires `on_hit` and life leach just like a weapon's.
- The principle: **`Stats` holds numbers, the damage pipeline does the math, items add stats or unique behaviour.** Crit and armor are core steps, not item effects: crit reads the weapon (or the item effect) behind a hit and its holder's crit increases, armor reads the target's stats. An item that only grants armor or a crit increase is a stat item.

Key scripts
- `src/Systems/damage/damage.gd` (`Damage`) — `deal()`, the crit roll, the armor formula, the `PHASE_*` constants.
- `src/Systems/damage/damage_context.gd` (`DamageContext`) — one hit as it travels the pipeline.
- `src/Systems/damage/health.gd` (`Health`) — `apply_damage()`, the defender half.
- `src/Scripts/LocalEventManager.gd` (`EventManager`) — `subscribe(event, listener, phase)`.

## Dealing damage
Build a `DamageContext` and call `Damage.deal(ctx, attacker_bus)`. That is the whole contract for a new damage source; never emit the damage events yourself.

```
var ctx := DamageContext.new()
ctx.source = self                 # what physically hit
ctx.target = body                 # must own a Health child
ctx.weapon = weapon               # set only for a direct weapon hit
ctx.base_amount = damage
ctx.final_amount = damage
ctx.tags.append("projectile")
Damage.deal(ctx, event_manager)   # returns true when the hit landed
```

`deal()` runs, in this fixed order:
1. `before_deal_damage` on the attacker's bus — attacker bonuses (e.g. `PlusDamageToHealthyTargetModifier`).
2. **Crit roll** — the source behind the hit rolls, where `stats` is the attacker's `Stats`. A weapon hit (`ctx.weapon`) uses `crit_chance_with(stats)` and `crit_multiplier_with(stats)`. An item effect's own hit (`ctx.item_effect`, e.g. shurikens and reflect) uses `item_crit_chance_with(stats)` and `item_crit_multiplier_with(stats)`, which read its `crit_chance` / `crit_multiplier` from its `game_config.json` section. A crit multiplies `final_amount`, sets `is_crit` and emits `on_crit`. Skipped when `ctx.can_crit` is false or neither a weapon nor an item effect is set. **Chance above 100% stacks**, the rule life leach follows: the whole part is guaranteed crits and the remainder is the chance of one more, with each stack adding another whole multiplier *linearly* (`ctx.crit_stacks`). 150% crits once always and twice half the time; 250% twice always and three times half the time. A 3× weapon double-critting hits for 6× (3 + 3), not 9× (3²).
3. `Health.apply_damage()` on the target: **armor** (`final_amount *= 10 / (10 + armor)`, negative armor amplifies) → `before_take_damage` → subtract → `on_death` if lethal → `after_take_damage`. Returns false (and nothing below runs) when the target is already dead.
4. `after_deal_damage` — every landed hit; damage numbers read it. A hit whose health and shield damage both total 0 floats no number.
5. `on_hit` — **direct hits only** (`ctx.weapon` or `ctx.item_effect` set), then life leach.
6. `on_kill` — when this hit killed the target.

`ctx.attacker` is filled in from the bus's owner, so the crit roll reads the right `Stats`. With a null bus (no attacker) the pipeline runs steps 3-6 only.

Dead targets: `Health` latches `is_dead` on the killing blow and rejects every later hit, because a dying entity stays in the tree for its whole death animation (~0.7s for an `Enemy`). Without that, a corpse would keep flashing, bursting and paying `on_kill` rewards. Do not guard damage with the owner's private state or groups; `Health` is the backstop.

## Enemy damage scaling is a stat, applied at spawn
There is no enemy step in `deal()`. The roster-wide `enemies.scaling.damage_dealt_multiplier` (`0.5` = enemies deal half) is **baked into an enemy's `damage` stat once, when the enemy is created**, so every number it deals — contact, a gun, a boss coin or attack — already carries the softening. Because it lives on the enemy's own stat, a weapon the roster shares with the player (`Thorns`, `Pistol`) is untouched for the player.

`EnemySpawner.apply_damage_dealt_multiplier(enemy)` is that bake, and every creation path calls it exactly once:
- `EnemySpawner._apply_stage_scaling` and `BossSpawner._apply_scaling` fold it into the stage scaling they already do.
- `HatchAfter`, `EggLayerMovementBehaviour`, `BossBrain._spawn_adds` and the sandbox call it directly (they create an enemy with no stage scaling).
- `SplitOnDeath` children copy the parent's already-scaled `damage` stat, so they must **not** call it again.
- `AreaBurstOnEnter` (the Toadstinker death blast) reads its owner's `item_damage` stat times `enemies.death_burst.damage_fraction`, then scales that once in `_ready` when its owner is an `Enemy`.

Because the multiplier is a plain stat at creation, a spawning path that forgets it leaks full-strength damage. Add a call in any new enemy-creation site.

## Direct hits and secondary damage
- A **direct hit** is one a weapon landed (projectiles fired by a weapon via `Projectile.source_weapon`, melee swings, aura and contact weapons) or one an item modifier landed with its own damage (`ctx.item_effect`: Spinning Shurikens, Needle Explosion, reflect). Both emit `on_hit`, so both proc on-hit effects (poison, knockback, chain, explosive shot, bombs, more shurikens).
- **Item chains.** A modifier never reacts to a hit it dealt itself, nor to one a chain of its own hits caused. `BaseModifier._subscribe` wraps every listener in `_guard_event`, which drops an event whose `ctx.item_effect` is the modifier or whose `ctx.causes` holds it. So Spinning Shurikens can make Needle Explosion's needles, and those needles can make Spinning Shurikens' shurikens, but no item re-triggers itself, even through a loop of items. Each spawned hit carries its causes forward: `Damage.causes_of(ctx)` returns the hit's `causes` plus its `item_effect`, and the projectile or shuriken that the hit spawns stores that list as its `causes`.
- A direct hit also credits its final damage to `ctx.weapon` (`BaseWeapon.record_damage`) for the weapon's per-stage total. See `docs/systems/weapons.md`.
- **Secondary damage** has neither a weapon nor an item effect: explosions, death bursts, poison ticks, and projectiles spawned by modifiers without an item (chain, homing rocket). It still deals damage, shows numbers and reports `on_kill`, but never procs on-hit effects. Only an item effect's own damage (shurikens, reflect, needles, `ctx.item_effect` set) can crit; the rest (explosions, death bursts, chain) cannot.
- **Damage over time never crits.** `poison_effect.gd` sets `can_crit = false`.
- **Life leach** is a core step too: after `on_hit`, for every direct hit (weapon or item), `Damage.deal` gives the attacker a `life_leach` chance (a fraction, `0.05` = 5%) to heal a flat `life_leach.heal` HP (`game_config.json`, 1 by default), whatever the damage. Above 100% the whole part is guaranteed procs and the remainder is the chance of one more (120% = 1 HP always, 2 HP 20% of the time). A negative stat never procs. A life leach item is a plain stat item.
- Life drain (`regen_modifier.gd`) has no attacker and calls `Health.apply_damage()` directly, so armor still applies to it but nothing is emitted on an attacker's bus.

## Listener phases
Several listeners change `final_amount` on the same event, so their order matters. Listeners pass a phase to `subscribe()`; lower runs first, equal phases keep subscription order:

| Phase | Use | Listeners |
|---|---|---|
| `PHASE_MODIFY` (0, default) | grow or shrink the hit | plus-damage-to-healthy |
| `PHASE_MITIGATE` (100) | block or reduce it | `boss_brain.gd` (phase transitions, phase-3 multiplier) |
| `PHASE_ABSORB` (200) | soak what is left | `energy_shield_modifier.gd` |
| `PHASE_OBSERVE` (1000) | read the settled number | hit flash, heal numbers, reflect, homing rocket |

Armor is not a listener: it runs inside `Health.apply_damage()` before every `before_take_damage` listener, so the energy shield soaks the armor-reduced hit.

## DamageContext fields
- `attacker` — entity whose `Stats` / `EventManager` the hit uses. `source` — the projectile, shuriken, explosion or holder that hit; position-based listeners (knockback) read it. `target` — the entity hit.
- `weapon` — the weapon behind a direct hit, or null. Weapon-bound modifiers (`BaseModifier.bound_weapon`) filter on it through `BaseModifier.event_weapon()`.
- `item_effect` — the item modifier whose own damage this is, or null. `causes` — the item modifiers whose hits led to this one; see "Item chains" above.
- `base_amount`, `final_amount`, `can_crit`, `is_crit`, `crit_stacks`, `energy_shield_absorbed`, `damage_type`, `tags`.
- `fraction_of_max_health` — set by `Health` after the hit lands; hit particles and death bursts scale by it.
- Damage events carry only `{"damage_context": ctx}`. Read the target, source and weapon from the context, not from extra payload keys.

## Death report
When the player dies, `Character._die` builds a `DeathReport` (`src/Systems/damage/death_report.gd`) from the killing blow's `DamageContext` and emits it with `character_died(report)`; `StageManager` hands it to `RunEndScreen.show_death_report()`. It must be built inside the `on_death` event: it copies the killer's sprite texture, the weapon name and `final_amount` (after armor), because the projectile or enemy is gone by the time the screen is read. A hit with no weapon (explosion, boss bullet) falls back to its first tag as the weapon name.

Tests
- `test/Systems/damage/test_death_report.gd` — the report's fields, the weaponless fallback, a freed attacker, the `character_died` payload, and the run-end screen row.
- `test/Systems/damage/test_damage_pipeline.gd` — event order, direct vs secondary hits, crit from the weapon and its increases, armor from the stat alone, listener phases, and a real player's weapon critting from its own chance.
- `test/Systems/damage/test_dead_target_damage.gd` — a corpse rejects every later hit.
