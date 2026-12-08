# Stats

Purpose
- Central stat storage, modifier application and condition tracking for entities.

Key scripts / scenes
- `src/Systems/stats/stats.gd` (`Stats` class)

Data flow
- Inputs: base stat values (exported), `add_modifier` / `remove_modifier` calls from Items/Weapons, condition updates from managers, and modifiers claiming dynamic stats via `claim_provided_stat` / `release_provided_stat` (see "Provided (dynamic) stats" below).
- Processing: `get_stat()` computes final stat by applying all modifiers (flat then percent multipliers) and honoring conditional modifiers via `_check_condition()`.
- Outputs: emits `on_stat_changes` and `on_condition_change` events via `event_manager` when stats or conditions change.

Stats the damage pipeline reads
- `armor` is a plain number here; the damage pipeline reads it (`docs/systems/damage.md`). No item effect is needed to switch it on. Hidden at 0.

Crit stats
- `critical_chance_increase` and `critical_multiplier_increase` are increases, not crit values. A weapon's own `crit_chance` and `crit_multiplier` (`BaseWeapon`) are raised by `1 + increase` for the holder: a weapon at 15% with +50% `critical_chance_increase` crits 22.5% of its hits.
- They are fractions (0.5 = +50%) and shown as a percent on every row. Both are hidden at 0.
- The increase multiplies the weapon's own value, so a weapon with no base `crit_chance` never crits, whatever the increase. See `docs/systems/damage.md`.
- **UI shows multiplier stats as a percent bonus.** `ItemTooltip.MULTIPLIER_STATS` (damage, attack speed, area radius, area size, projectile speed) are stored around 1.0 but displayed as `value - 1` in percent (1.15 -> `15%`, 0.5 -> `-50%`) in the stat lists and character cards; a flat modifier on one reads `+15%`. Storage and maths are unchanged. Fraction stats (`ItemTooltip.PERCENT_STATS`: life leach, coin gain, interest rate, shop discount, resale value, enemy spawn rate, both crit increases) show as value x 100, and `POINT_PERCENT_STATS` (percent regen) already holds points so it just gets a `%`. `movement_speed` stays a plain number because it is meters per second.
- Every stat is hidden from the stat panels (`display_stat_names()`) while its value is 0 (`area_size_multiplier`, `projectile_speed_multiplier` and `attack_range_multiplier` rest at 1.0, which shows as 0%, so they hide at 1.0; `Stats.HIDDEN_AT_ONE_STATS`), so `armor` and `energy_shield` (both in `DEFAULT_STATS` at 0) only get a row once something gives them a value.

Neutral stats
- `enemy_spawn_rate` (in `DEFAULT_STATS` at 0, hidden until something sets it) scales how many enemies spawn: +0.1 = 10% more, while a negative value divides hyperbolically (-1.0 = half as many). More enemies is gold for a fighter and danger for an economy build, so it is neither a gain nor a loss. `Stats.NEUTRAL_STATS` lists such stats: their card rows always take the neutral tone, their stat-list rows never turn red, whatever the sign, and generated items roll them only as the gain, with either sign (see "Gift and curse" in `docs/systems/item_factory.md`). The spawner side is in `docs/systems/spawners.md`.

Economy stats
- `stock_investment`, `coin_gain`, `interest_rate`, `shop_discount`, `resale_value` are in `DEFAULT_STATS` at 0 but only the wallet reads them. They are hidden while 0 like every other stat. See `docs/systems/economy.md`.

Luck
- `luck` (in `DEFAULT_STATS` at 0, hidden until something sets it) is a fraction shown as a percent: `0.5` reads `+50%`. `ItemFactory.roll_rarity` reads it through `_current_luck()` for every generated offer, so it applies to the shop and to drops alike. It counts as extra stage depth for rarity, so `+50%` = one stage deeper at the default `stage_weight_growth` of `0.5`. There is no cap; see "Rarity" in `docs/systems/item_factory.md` for the formula and why common can never get more likely. It is excluded from buffs/debuffs because it is read only when an offer is generated, and the tooltip prints the rare-or-better odds it currently buys, derived from the live stat. A generated luck item rolls `items.generation.stat_overrides.luck` (`10%`..`20%`).

Provided (dynamic) stats
- A behavior modifier can OWN a stat on the holder via `BaseModifier.provided_stat`. The stat is dynamic: it only exists while at least one such modifier is attached.
- `claim_provided_stat(stat_name, default_value)` installs the base value on first claim and bumps a reference count; `release_provided_stat(stat_name)` decrements and erases the stat key at zero. Both emit `on_stat_changes`.
- The modifier READS the stat (never writes it), so stat items/buffs/debuffs compose with its base and can drive the value negative.

Stats a modifier PUBLISHES
- Not owning a stat does not mean never writing one. A modifier that grants a per-stack amount nobody declares - the regen modifiers' per-second rate, the bounce modifier's count - pushes it into the shared stat through `BaseModifier._publish_stat_value()`, which adds an ordinary modifier and takes it off again in `detach()`. This is what makes the amount visible: the stat panels list the stat, so an amount kept inside the modifier is one the player cannot see.
- Because it is an ordinary modifier, a stat item / buff / debuff on the same stat composes with it and can drive it negative - which is how a life drain lands in the same row as the regen it cancels. The row is therefore the character's **net** rate.
- The two regen rates and `projectile_bounce` work this way and are not in `DEFAULT_STATS`. `flat_regen_per_second` is HP/s and `percent_regen_per_second` is percentage points of max HP per second (stored as 0-100 points, not a fraction). `ProjectileBounceModifier` publishes `max_bounces × active stacks`, so the panel shows the total bounces the attached behaviors fire. They appear in a stat list only while non-zero, and `ItemFactory.LISTENER_ONLY_STATS` keeps generated items from handing out a regen rate without the modifier that reads it.
- The two regen icons are **not** in `src/Assets/stats/`. `Stats.get_stat_icon()` searches that folder first and falls through to `src/Assets/modifiers/`, where these are named after the stat key — see "Asset classes" in `docs/visual_style.md`. The reason for the second folder is that `get_stat_icon()` is handed only a stat name, so it cannot reach the `flatregenmodifier.png` naming the modifier scenes use. `projectile_bounce`'s icon lives in `src/Assets/stats/` like an ordinary stat's.

Icons
- Every stat has its icon at `src/Assets/stats/<stat_key>.png`, or in `src/Assets/modifiers/` for a stat whose art was filed there (the two regen rates — see above). A stat with no file falls back to `_default.png`.
- To add an icon for a new stat, follow "Icon sheets" in `docs/visual_style.md`: generate a sheet with its prompt, add a `CELLS` row to `test/tools/extract_item_icons.gd`, run the tool, and enable mipmaps on the import.
- Spare icons already on the sheets in `docs/plans/images/icons/` may cover the new stat before you generate anything; the tool's `CELLS` list names the ones already cut.

Units
- **Designer-facing distances are authored in meters; pixels exist only at the boundary.** `Stats.PIXELS_PER_METER` is `300.0`, and `meters_to_px()` / `px_to_meters()` are the only conversions. Prefer the helpers over multiplying by `PIXELS_PER_METER` inline: a call site then reads as meters and the world scale lives in one place. Pixels are for the physics server, a `Vector2` offset and a target selector's search radius - nowhere else.
- Meter-valued fields today: `movement_speed` (m/s, base `1.0`), `BaseWeapon.weapon_range` (`1.33` m on the base resource), a weapon's built-in knockback `strength` (m/s), and the explosion / bounce / homing / orbit radii. Each is converted by its own accessor or handler - `get_movement_speed_px()`, `BaseWeapon.get_range_px()`, `Explosion.get_radius_px()`, `KnockbackController.start_knockback()`, the bounce / homing / shuriken behavior nodes - so nothing downstream needs the scale.
- `movement_speed` base default is `1.0` m/s, i.e. 300 px/s; `get_movement_speed_px()` is what physics consumes. Movement speed was the original meter stat and the model the rest followed.
- The UI prints the authored meters with the unit (`range: 1.33 m`, `knocks back enemies at 1.0 m/s`). Keep the suffix when a tooltip surfaces one of these values; convert at the boundary, never in the tooltip.

Dependencies
- Expects `event_manager` reference (exported or found on parent). Condition managers are added via `add_condition_manager`.

Known limitations / TODOs
- Modifiers are simple dictionaries; no ids or references to track duplicates beyond exact Dictionary matches.
- Condition manager lifecycle (removal) is TODO.
