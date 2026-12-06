# ItemFactory

Purpose
- Procedural generator for item resources used to populate drop pools or shop lists.

Key scripts / scenes
- `src/Systems/Items/item_factory.gd` (class_name `ItemFactory`)

Data flow
- Inputs: reads available stats from `Stats` instance plus the union of `provided_stat` names advertised by every Modifier scene (`_candidate_stat_names()`), and loads PackedScenes from `src/Systems/Items/modifiers` and buff/debuff scenes — so generated stat items / debuffs can target dynamic stats like `credit_limit` even before any owning modifier is attached.
- Processing: random roll decides between stat/effect/buff/debuff generators; creates `Item` resources with modifiers and optionally pre-configured PackedScenes.
- Outputs: returns an `Item` instance (or `null` if no sources available); maintains `drop_pool` cache. `get_random_weapon(holder)` lazily loads `BaseWeapon` resources from `res://src/Resources/weapons` and returns one weighted by what `holder` carries (used by the shop; see "Shop weapon offers" in `docs/systems/weapons.md`).

Dependencies
- `Stats` node reference (onready `$Stats`), PackedScenes under `src/Systems/Items/modifiers` and `src/Systems/Items/Buffs`.

Entry points
- `get_item_from_pool_or_generate()` (`:117`) — what the shop and enemy drops call. Re-offers a `drop_pool` item with probability `repeat_item_chance_scale * N / (N + 1)`, otherwise generates a new one.
- Three knobs come from `game_config.json` — `negative_modifier_chance`, `repeat_item_chance_scale`, `modifier_weights`. See `docs/systems/game_config.md`.
- `get_item_by_type(type, index)` (`:154`) — deterministic, used by the debug/configure panel.

## Generation roll

`generate_random_item()` (`:165`) picks a category, then the category generator picks a stat and a value:

| Category | Generator | What it rolls | Curse scale (`:330`) |
|---|---|---|---|
| Stat item (55%) | `_generate_stat_item` `:188` | 1 random stat, 1 flat value | ×1.0 |
| Effect item (30%) | `_generate_effect_item` `:214` | 1 random BENEFIT modifier scene | ×2.0 negated stat |
| Buff item (7.5%) | `_generate_buff_item` `:263` | 1 stat, injected into `buff.tscn` | ×1.0 |
| Debuff item (7.5%) | `_generate_debuff_item` `:288` | 1 stat from `DEBUFF_STATS` (`damage`, `attack_speed`, `movement_speed` only), **negated**, into `DebuffSource.tscn` | ×2.0 |

The shares come from `items.generation.type_weights` in `game_config.json` (picked by `_pick_item_type`), not from literals in the script.

The candidate stat pool (`:104-115`) is every key in `Stats.DEFAULT_STATS` plus every `provided_stat` a modifier advertises (`credit_limit`). **Uniform pick, no weighting** — the factory has no idea which stats are worth more than others.

`flat_regen_per_second` and `percent_regen_per_second` are candidates but are never **rolled**: `LISTENER_ONLY_STATS` filters them out of `_gratable_stat_names()`, which is what the stat / buff / debuff generators and `_roll_negative_stat` pick from. The two regen rates only do something while their modifier scene listens, so a bare `{"flat_regen_per_second": 1}` would change nothing. They reach the player as the modifier item instead (`FlatRegenModifier`, ...), which publishes its value into the stat — see `docs/systems/stats.md`.

Modifiers may randomize themselves at generation time via `randomize_for_generation(context)` (`:432`). Two do: `HealOnEventModifier` picks one of five trigger/heal pairs, `StatOnKillModifier` picks a target stat and a 5-10%-of-base amount. Treat any new modifier that implements this hook as a **weapon-grade** design (`balance.md` §6.2) — it is choosing its own power.

## The value roll, and why it is the core balance bug

```gdscript
# item_factory.gd:456-464
func _generate_stat_modifiers(_chosen_stat, base_value) -> Dictionary:
    if base_value == 0:
        modifier_value["flat"] = 1
    else:
        modifier_value["flat"] = base_value * rng.randf_range(0.05, 0.1)
```

**One formula for all 14 stats.** "5-10% of base" reads like a percentage budget and is not one.

**The `base_value == 0` branch is the worst of them.** Nine stats in the pool have a base of 0 (`energy_shield`, `critical_chance_increase`, `critical_multiplier_increase`, `armor`, `ranged_damage`, `melee_damage`, `area_damage`, `projectile_pierce`, `life_leach` are 0.0 in `DEFAULT_STATS`). All but `life_leach` (its `roll` override is 0.05) and the two crit increases (a `min_roll`/`max_roll` range, below) roll a **hard constant `1.0`, with no RNG call and no scaling by the stat's actual scale** — a `1.0` means +1 percentage point on a 0-100 stat and a doubling on a 0-1 multiplier stat.

| Stat | Base | Roll | What 5-10% actually buys |
|---|---|---|---|
| `health` | 10.0 | 0.5 – 1.0 | +0.4% on a Soldier (120 HP) … +2.5% on a Multitasker (40 HP). Same item, 6× spread. |
| `attack_speed` | 1.0 | 0.05 – 0.10 | +5-10% WB. Also multiplies every on-hit rider (`balance.md` §6.1). |
| `critical_chance_increase` | 0.0 | **0.3 – 0.4** | Set by `items.generation.stat_overrides.critical_chance_increase` (`min_roll` / `max_roll`) in `game_config.json`: +30–40% of the weapon's own crit chance, rolled like damage. |
| `critical_multiplier_increase` | 0.0 | **0.15 – 0.25** | Set by `items.generation.stat_overrides.critical_multiplier_increase` (`min_roll` / `max_roll`) in `game_config.json`: +15–25% of the weapon's own crit multiplier. |
| `armor` | 0.0 | **1.0 (constant)** | +1 armor ≈ +10% EHP at 0 armor (`Damage.armor_multiplier`), and always exactly the same number. |
| `flat_regen_per_second` / `percent_regen_per_second` | not in `DEFAULT_STATS`, and never rolled | — | Filtered out of the rollable pool (see above). The regen items already exist as effect items, and each publishes its per-second rate into the stat. |
| `life_leach` | 0.0 | **0.05 (`roll` override)** | A per-hit chance to heal a flat HP amount, so the roll is a 5% chance. |
| `ranged_damage` / `melee_damage` / `area_damage` | 0.0 | **1.0 (constant)** | Each weapon gets `ratio × 1.0` of the type it scales from (`weapons.md`): +10% WB on a Fist at 100%, nothing on a weapon of another type. Unbounded vs weapon tier. |
| `projectile_pierce` | 0.0 | **1.0 (constant)** | +1 target on a Pistol that already pierces 1 → **+100% WB**. |
| `item_damage` | 5.0 | 0.25 – 0.5 | Nothing, until you also hold Spinning Shurikens or Reflect, then +5-10% (`balance.md` §6.3). |

Three structural problems, all fixable without new systems:

1. **`base_value` is read from the wrong character.** `:192` reads `stats.stats` off the factory's own `$Stats` child (`ItemFactory.tscn` → `Stats.tscn` → `DEFAULT_STATS`), not from `GlobalGameState.current_character`. Generation is blind to the character that will wear the item, so a flat roll cannot be a fair percentage. **Fix**: pass the holder's `Stats` into the generator and roll a **percentage of the holder's current value**, so `+3% max_health` means the same thing on every character. The target table for that percentage is `balance.md` §3.1.
2. **The `base_value == 1` branch (`:460`) is dead code** — identical body to the `else`.
3. **Dead stats were in the pool.** The old `attack_range` (meters, `1.67`) sat in `DEFAULT_STATS` with nothing reading it. It is now `attack_range_multiplier`, which `BaseWeapon.range_with` reads, so it is no longer dead. Its roll range is not tuned yet.

## `drop_pool` and repeat offers

```gdscript
if rng.randf() < repeat_item_chance_scale * pool_size / (pool_size + 1.0):
    return drop_pool.pick_random()
```

The raw pool hit rate `N / (N + 1)` climbs towards 100%, which used to make a run converge on re-offering the same handful of items. `repeat_item_chance_scale` (0.25 in `game_config.json`) multiplies it, so a repeat is at most a 25% outcome and a new item is always the likelier one.

Still true: every generated item is appended, nothing is evicted, and the pool is never reset per stage. The shop fixture `test/tools/shop_ui_preview.gd` sets the scale back to 1.0 so its row is drawn from the pool it pinned.

## Gift and curse (the negative half)

Every generated item is a positive half plus a curse, and the curse is one of two things:
- a **negated stat** (`{stat: {"flat": -x}}` in `Item.modifiers`) - always been the case; or
- a **harmful modifier** (`effect_kind = COST`, e.g. a life drain) appended as a second `Item.effect_scene` entry.

- `negative_modifier_chance` (from `game_config.json`) decides which, once per item, via `_roll_negative_modifier()`. Which COST or BENEFIT scene is then picked is a weighted draw over `modifier_weights` (`_pick_weighted_scene()`). The two are **alternatives, never both** - an item never gets a double penalty from one roll.
- All four generators (`_generate_stat_item`, `_generate_effect_item`, `_generate_buff_item`, `_generate_debuff_item`) roll it.
- **The positive half may only roll a BENEFIT and the curse only a COST.** `_benefit_effect_scenes()` / `_cost_effect_scenes()` partition `effect_scenes` by `BaseModifier.effect_kind` (built once by `_rebuild_scene_pools()`). Without the split the shop can offer "Grants special effect: Life Drain" as an upside. Adding a harmful modifier to the folder and tagging it `COST` is all it takes to widen the pool.
- A harmful scene is appended **after** the positive one, so `effect_scene[0]` still reads as the gift and `effect_scene_condition` stays aligned.
- **Neutral stats (`Stats.NEUTRAL_STATS`, today `enemy_spawn_rate`) are only ever the gift.** More or fewer enemies helps some build either way, so `_generate_stat_modifiers` flips the rolled value negative `neutral_stat_negative_chance` of the time, and `_roll_negative_stat`, the extra loss line in `_add_stat_line` and `_temporary_stat_names()` (buffs) all skip them.
- **Debuff items are restricted to `DEBUFF_STATS`** (`damage`, `attack_speed`, `movement_speed`). Enemies barely read the other stats. The payload, the curse and the extra rarity lines all draw from that list (`_add_stat_line` checks `ItemTooltip.is_debuff_item`). A debuff's harmful-modifier curse is still a COST scene, not a stat, and is not restricted. `apply_rarity` scales a neutral line by the positive multiplier whatever its sign.
- `_roll_negative_stat(exclude, ...)` never picks the stat the positive half already uses. Picking it again collapses both halves onto one key, and since `Dictionary.merge()` does **not** overwrite by default the curse would silently vanish, yielding a free item.
- A **stat** item's curse scene is its only entry, so its positive stat remains in `modifiers`. The card tones every stat modifier by its own sign on every item type (`ItemTooltip._append_modifier_rows`), because rarity can put gain lines on an effect or buff item too.
- Buff/debuff items render their payload from scene 0 and any appended curse from scene 1 onwards, on both the card and the flat tooltip.
- `ItemPriceAnalyzer.get_price` only checks whether `effect_scene` is non-empty, so a stat item that rolled a curse is priced as a modifier (3) rather than a stat item (1).
- **[PROPOSED]** the curse's *magnitude* is currently re-rolled independently of the gift, so a 0.5-HP gift can carry a 1.0-HP curse. `balance.md` §3.2 specifies it as a fixed 1.0-1.2× of the gift.
- Covered by `test/Systems/Items/test_item_factory_polarity.gd`. The chance is a roll, so its tests pin `rng.seed` and draw a batch: a fixed seed makes "both branches appear" deterministic rather than flaky. `test_item_pickup.gd` pins its seed for the same reason.

## Rarity

Every item from `generate_random_item()` gets a rarity (`Item.rarity`, the same `BaseWeapon.Rarity` enum and border colours weapons use). Items from `get_item_by_type()` and hand-made `.tres` items stay COMMON. All numbers are in the `items.rarity` block of `game_config.json` (see `docs/systems/game_config.md`); `Item.rarity_value(key, rarity)` reads them.

- **Roll** — `roll_rarity(stage)`: weighted by `weights`, and tier `i`'s weight grows by `stage_weight_growth * (stage - 1) * i`, so later stages roll rarer items. The stage is read from the current scene's `StageManager` like the shop's reroll price, 1 outside a game.
- **Luck** — the player's `luck` stat is added *into the same bracket* as stage growth: tier `i` weighs `weights[i] * (1 + (stage_weight_growth * (stage - 1) + luck) * i)`. The formula lives once, in `Item.rarity_weight(tier, boost)`, and `ItemFactory.rarity_boost(stage, luck)` builds the boost, so the roll and the tooltip's printed odds cannot drift. Because it is the same dial as stage growth, `+50%` luck (with the default `stage_weight_growth` of `0.5`) rolls exactly the odds of one stage deeper — that equivalence is pinned by `test_luck_equals_one_stage_of_growth`. Common (tier 0) has no multiplier, so luck only ever moves share towards the rarer tiers; it can make common *less* likely but never more. A negative `luck` (a curse) divides rather than multiplies (`1 / (1 - boost * i)`), the same curve `enemy_spawn_rate` uses for losses, so each point cuts less and a rare can always still roll — multiplying through would zero every tier past common at -100%.
- **Where luck applies** — every generated offer, not just the shop: `roll_rarity` reads `GlobalGameState.current_character` through `_current_luck()`, so tree drops (`tree_spawner.gd`) and sacrifice-altar items (`spawner_modifier.gd`) roll with the player's luck too. `get_item_from_pool_or_generate()` may return an *already rolled* pool item, so luck only affects newly generated offers, never a repeat. Outside a run (no current character) luck reads 0. `roll_rarity_with_luck(stage, luck)` exists for callers and tests that supply it directly.
- **Buff/debuff restriction** — luck is excluded from `_temporary_stat_names()`. It is read only at the moment an offer is generated, and a buff lives for seconds, so a luck buff would expire before the next roll.
- **Scale** — `apply_rarity(item, rarity)` multiplies each positive `flat` in `Item.modifiers` by `positive_multipliers` and each negative one by the smaller `negative_multipliers`. A buff/debuff payload (scene 0) is the item's gain even when negative, so it scales by the positive multiplier and is re-packed. Effect scenes' own numbers (poison, homing, ...) and harmful COST scenes are **not** scaled.
- **Extra lines** — up to `rarity` attempts (common 0, legendary 4) at `extra_positive_chance` each add a gain stat line, and one attempt at `extra_negative_chance` adds a loss line. Both pick a stat the item does not modify yet and roll it with `_generate_stat_modifiers`, times the rarity's multiplier.
- **Row budget** — gains and the loss share one `max_extra_lines` cap (shipped 0/1/2/2/3), so a legendary adds at most 3 extra rows and a stat or effect item tops out at 2 base + 3 = 5 rows. Gains are rolled first, the loss line last, and only while the budget is not full; `_add_stat_line` returns false on a dry pool so a failed roll does not spend a row.
- **Shop weapons** — `get_random_weapon(holder)` returns a **duplicate** of a cached weapon with `roll_rarity(stage)` stamped on it (same weights as items), so the cache stays common. With a holder the draw is weighted toward what it carries, and a held weapon can take a combinable copy's rarity instead; see "Shop weapon offers" in `docs/systems/weapons.md`. Its damage multiplier is `BaseWeapon.RARITY_DAMAGE_MULTIPLIERS`.
- **Price** — `ItemPriceAnalyzer` multiplies the type price by the positive multiplier; a weapon by `RARITY_DAMAGE_MULTIPLIERS[rarity]`.
- **Look** — above common, the icon tile (`IconCard`) and the shop card (`ShopItemCard`) take `BaseWeapon.RARITY_COLORS` as their border, and the shop card also colours the name. Hover and lock still win the shop card's border, so the name keeps showing the rarity.
- **Balance** — a rare item breaks `balance.md`'s +15%-per-item rule by design; the rule predates rarity.
- Covered by `test/Systems/Items/test_item_rarity.gd`.

## Known limitations / TODOs
- The value roll is the big one, and it is described above rather than here: one formula for 14 stats, six of which get a constant. See "The value roll".
- `drop_pool` never evicts or resets. See above.
- `_load_scenes_from_dir` uses DirAccess and assumes folder layout; missing/misnamed folders will produce warnings.
- Anything you drop in `src/Systems/Items/modifiers/` is offerable, including a base class that was only ever meant to be `extends`-ed. The abstract `regen_modifier.gd` base used to ship as a scene in that folder and sold as a do-nothing card, because its `_health_delta_per_tick` returns 0.0; that scene is deleted, and `test/Systems/Items/test_offerable_modifier_scenes.gd` sweeps the folder so the next one fails.
- Random generation has some dead/experimental code paths (e.g., `return _generate_debuff_item()` placed before other roll checks) — indicates deliberate temporary behavior or debugging.
- Generation-time randomization lives in the modifiers, not the factory: a modifier scene that supports it implements `randomize_for_generation(context) -> bool` (context: `{"rng": RandomNumberGenerator, "stats": Dictionary, "stat_overrides": Dictionary}`) and owns its own rolls — e.g., `HealOnEventModifier` picks from its `possible_trigger_event` table, `StatOnKillModifier` rolls a random `target_stat` from `Stats` and takes its `add_amount` from `ItemFactory.roll_stat_flat()` with the context's `stat_overrides`, the same rule a stat item uses. `ItemFactory._configure_dynamic_modifier` only builds the context, calls the hook when present, and repacks on mutation; scenes without the hook pass through untouched. Modifiers may also expose `get_generation_suffix()` so generated item names stay distinguishable (e.g., `Stat On Kill Modifier (movement_speed)`).
- The build-time display cache (`_store_effect_display`) is an Array aligned **by index** with `item.effect_scene`. Keying by scene path would not work, because repacked randomized modifiers have an empty `resource_path`.

## Assumptions
- The `Stats` reference exists and exposes `stats` keys used for generating stat modifiers.
- Every figure in "The value roll" is measured against `Stats.DEFAULT_STATS` as it stands. If a base stat changes, that table is wrong until it is re-derived. `docs/systems/balance_audit.md` carries the same figures as numbered audit rows, and the target budgets live in `docs/systems/balance.md` §3.1.
