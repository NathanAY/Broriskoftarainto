# Game config (`game_config.json`)

One file at the repo root for numbers you want to tune by hand without opening a script. Edit it, restart the game, done. It is parsed once per run by `src/Scripts/game_config.gd`; `GameConfig.section("items.generation")` takes a dotted path to a block.

JSON has no comments, so the meaning of each key lives here.

## Layout

| Group | Blocks inside |
|---|---|
| `items` | `generation`, `rarity` |
| `economy` | the wallet and shop numbers (one flat block) |
| `shop` | `weapon_offers` (weapon offer chance and weighting), kept top level |
| `enemies` | `scaling`, `spawn_rate`, `groups`, `roles`, `rarity`, `split_on_death`, `chase_distance`, `egg_layer`, `territorial_giant` |
| `modifiers` | one block per tuned modifier: `economy` (keyed by scene name), `spinning_shurikens`, `reflect_projectiles`, `stat_on_kill`, `projectile_bounce`, `needle_explosion`, `corpse_burst`, `miner_mine` |
| `sounds` | `explosion`, `toadstinker_burst`, `run_event` |
| `world` | `arena`, `trees` |
| `weapons` | weapon firing timing, kept top level |
| `weapon_classes` | set-bonus thresholds and each class's tiers, kept top level |
| `stage_choice`, `final_boss` | stage flow and the final boss, kept top level |

A new modifier's numbers go under `modifiers.<snake_name>`; its drop weight stays in `items.generation.modifier_weights`. The headings below use the full dotted path.

## `items.generation`

Read by `src/Systems/Items/item_factory.gd` when a factory is created.

| Key | Meaning |
|---|---|
| `negative_modifier_chance` | 0-1. How often a generated item's downside is a harmful **modifier** (a life drain) instead of a negated stat. `0` switches harmful modifiers off. |
| `neutral_stat_negative_chance` | 0-1. Chance a rolled gain on a neutral stat (`enemy_spawn_rate`) points down (fewer enemies) instead of up. Neutral stats are never rolled as a loss. |
| `repeat_item_chance_scale` | 0-1. Scales how often the shop / a drop re-offers an item generated earlier this run. The raw chance is `N / (N + 1)` for a pool of `N` items; this multiplies it. `1` is the old behaviour (almost always a repeat), `0.25` caps repeats at 25%, `0` is a new item every time. |
| `stat_overrides` | Per-stat tweaks, keyed by stat name (any stat in `stats.gd` or a modifier's `provided_stat`). Each entry may set `roll`, `min_roll` and/or `pick_weight`, see below. |
| `type_weights` | Relative chance of each generated item kind (`stat`, `effect`, `buff`, `debuff`). Default shares: stat 55%, effect 30%, buff 7.5%, debuff 7.5%. Weights are relative, not required to sum to 1. |
| `modifier_weights` | Drop weight per modifier, keyed by the scene's file name in `src/Systems/Items/modifiers/` without `.tscn`. A modifier that is not listed weighs `1`. `0` means never. |

`stat_overrides` entries (all optional; the script holds no default for any stat):
- `roll`: the flat amount a rolled line gives for a stat whose base value is 0 (the economy stats). Default `1`. A stat with a non-zero base rolls 5-10% of it instead.
- `max_roll`: when set, a base-0 stat rolls a random amount from `min_roll` (or 0) up to `max_roll` instead of `roll`. `shop_discount` uses `8%`..`40%`, so its payback band is checked at the average.
- `min_roll`: smallest flat amount a rolled line for that stat can give (the roll is raised to it; a loss is negated afterwards).
- `pick_weight`: relative chance the stat is picked when a stat item or an extra stat line is rolled. Unlisted stats weigh `1`; `0` means never.

Example: `"stat_overrides": {"health": {"min_roll": 3.0, "pick_weight": 3}}`. Add another stat by adding another key. `enemy_spawn_rate` rolls `5%`..`15%` before its sign is picked. `life_leach` uses `"roll": 0.05` (a 5% chance per hit); the `life_leach` section's `heal` is the HP a proc restores. `critical_chance_increase` and `critical_multiplier_increase` use `"min_roll"` / `"max_roll"` ranges (`0.3`..`0.4` and `0.15`..`0.25`): the share of the weapon's own crit chance and crit multiplier one item adds. `luck` uses `"min_roll"` / `"max_roll"` (`0.1`..`0.2`): the rarity-depth a luck item adds, where `0.5` is one stage deeper. The ranges are chosen against the damage roll; see `docs/systems/balance.md` §3.1. `ItemFactory.roll_stat_flat()` is the one implementation of these rules; a modifier that randomizes a stat at generation time (`StatOnKillModifier`) calls it too, so its amount and a stat item's line always use the same config.

How the weights behave:
- **They are relative within one pool.** Benefits compete with benefits (the effect item's upside) and costs with costs (the downside). Halving `PoisonModifier` makes poison items rarer and every other benefit slightly more common.
- **Only two costs exist** (`FlatLifeDrainModifier`, `PercentLifeDrainModifier`), so lowering one alone just moves the roll onto the other. To make drains rarer overall, lower `negative_modifier_chance` as well. The chance of one specific cost on an item is `negative_modifier_chance * its weight / sum of cost weights`.
- If every weight in a pool is `0` the pick falls back to uniform rather than failing.

## `buff`

Read by `src/Systems/Items/Buffs/buff.gd` as the default for `max_stacks`.

| Key | Meaning |
|---|---|
| `max_stacks` | Most stacks a buff holds at once. At the cap the oldest stack expires to make room for a new one. A buff `.tres` that sets its own `max_stacks` overrides this. |

## `items.rarity`

Read through `Item.rarity_value()` by `ItemFactory` (rolling and applying rarity) and `ItemPriceAnalyzer` (price). Every list has 5 entries: common, uncommon, rare, epic, legendary. `docs/systems/item_factory.md` ("Rarity") has the mechanics.

| Key | Meaning |
|---|---|
| `weights` | Relative roll weight per rarity on stage 1. |
| `stage_weight_growth` | Each stage past the first multiplies tier `i`'s weight by `1 + growth * (stage - 1) * i`. `0` keeps the odds fixed. |
| `positive_multipliers` | Gains on the item (and its buff/debuff payload) are multiplied by this. Also multiplies the shop price. |
| `negative_multipliers` | Losses on the item are multiplied by this. Keep it below the positive one. |
| `extra_positive_chance` | Chance per attempt of an extra gain line; a rarity gets as many attempts as its index (common 0, legendary 4). |
| `extra_negative_chance` | Chance of one extra loss line, rolled only if the row budget below is not already full. |
| `max_extra_lines` | Most extra stat rows (gain + loss together) a rarity may add, so a high tier cannot grow an unreadable card. Shipped 0/1/2/2/3; a stat or effect item then holds `2 base + max_extra_lines` rows. |

## `economy`

Read through `Wallet.config()` by `src/Systems/Items/wallet.gd`, `src/Systems/Items/item_price_analyzer.gd`, `src/Scenes/menu/shop_menu.gd`, `src/Scripts/spawner_modifier.gd` and `src/Systems/boss_spawner.gd`. `docs/systems/economy.md` has the mechanics.

| Key | Meaning |
|---|---|
| `coins_per_kill` | Coins paid for every enemy death (not the boss). |
| `sell_ratio` | 0-1. Share of an item's current shop price paid when it is sold. |
| `reroll_base_cost` | Price of the first reroll on stage 1. |
| `reroll_stage_step` | Added to the reroll base for every stage past the first. |
| `reroll_step` | Added for every reroll already made in this shop visit. |
| `min_item_price` | Base shop price. Each offer's type price is this times its `type_price_multipliers` entry. |
| `type_price_multipliers` | Multiplier on `min_item_price` per offer type: `stat`, `buff` (buffs and debuffs), `effect`, `weapon`. Shipped: stat 1, buff 2.5, effect 1.5, weapon 3. Missing type = 1. |
| `item_price_growth_per_stage` | Every price is multiplied by `1 + growth × (stage − 1)`. `0` keeps prices flat. |
| `boss_coins_base` | Coins the stage-1 boss pays on death. The final boss pays nothing. |
| `boss_coins_per_stage` | Added to the boss bounty for every stage past the first. |
| `stock_investment_growth` | At payday, stock grows by `stock_investment × stock_investment_growth`. No ceiling, so it compounds. The shop tooltip reads this value. |
| `coin_gain_cap` | Highest `coin_gain` that counts. |
| `interest_rate_cap` | Highest `interest_rate` that counts. |
| `interest_cap` | Most coins interest can pay in one payday. |
| `resale_value_cap` | Highest `resale_value` that counts; added to `sell_ratio`. |

The per-item amount of each economy stat is its `roll` in `items.generation.stat_overrides`.

## `shop.weapon_offers`

Read by `ItemFactory` (`src/Systems/Items/item_factory.gd`) when a factory is created, and by `src/Scenes/menu/shop_menu.gd` for the offer chance. `docs/systems/weapons.md` ("Shop weapon offers") has the mechanic.

| Key | Meaning |
|---|---|
| `chance` | 0-1. Chance one shop slot is a weapon offer; otherwise the slot is a generated item. |
| `per_copy_weight` | Weight a held copy of the offered weapon adds to its draw weight. |
| `per_class_weight` | Weight a held weapon sharing a class with the offered weapon adds. A held weapon counts once, however many tags it shares. |
| `match_rarity_chance` | 0-1. Chance a held weapon's offer takes the rarity of a held copy that can still combine, instead of a plain rarity roll. |

An offer's weight is `1 + per_copy_weight × copies held + per_class_weight × held weapons sharing a class`. A weapon the holder cannot accept (the Miner's melee rule) weighs 0. With no holder every weapon weighs 1 and the rarity is a plain roll.

## `enemies.scaling`

Read by `EnemySpawner.health_bonus(stage)`. An enemy's health is multiplied by `1 + bonus` after rarity and elite scaling, so the bonus is a percentage of its own health. The pattern repeats every `pattern.size()` stages (hard and easy stages alternate, a sawtooth), and the step is added once per finished cycle so each cycle's peak is higher.

Damage is read by `EnemySpawner.damage_multiplier(stage)`, which enemies and bosses both use. It is geometric: each stage past the first multiplies the damage stat by `1 + damage_growth_per_stage`.

How hard that damage actually lands is set by `damage_dealt_multiplier`, read by `EnemySpawner.damage_dealt_multiplier()` and baked into an enemy's `damage` stat once, when it is created (`EnemySpawner.apply_damage_dealt_multiplier()`), instead of per hit. It is the roster-wide dial: contact weapons, enemy guns and every boss attack and coin already carry it in their stat, so the roster is softened in one place instead of each weapon `.tres` carrying a softened copy. Because it is the enemy's own stat, a weapon the roster shares with the player (`Thorns`, `Pistol`) is untouched for the player. The spawner and boss spawner fold it into stage scaling; the hatchling, egg, boss-add and sandbox paths call the helper directly, and a split child inherits its parent's already-scaled stat.

| Key | Meaning |
|---|---|
| `health_bonus_pattern` | Bonus per stage within a cycle, as a fraction (`0.2` = +20%). Index 0 is stage 1. An empty list means no health scaling. |
| `health_bonus_cycle_step` | Added to every entry for each cycle already finished. `0` makes the pattern repeat unchanged. |
| `damage_growth_per_stage` | Damage step per stage, as a fraction (`0.2` = +20% per stage, compounding). Stage 2 = ×1.2, stage 3 = ×1.44. `0` means no damage scaling. |
| `damage_dealt_multiplier` | Fraction of its number an enemy's hit lands (`0.5` = enemies deal half). `1` leaves the roster unchanged. Baked into the enemy's `damage` stat at creation (see `EnemySpawner.apply_damage_dealt_multiplier()`), so it needs no per-hit step and a delayed death blast (which bakes its own damage once) lands the same as an instant one. |

With `[0, 0.2, 0.4, 0.2]` and step `0.2`, stages 1-9 get +0, 20, 40, 20, 20, 40, 60, 40, 40%.

## `enemies.spawn_rate`

Read by `EnemySpawner.effective_spawn_multiplier()` and the stat's tooltip. The player's `enemy_spawn_rate` stat (+0.1 = 10% more enemies) scales wave size, group size and cadence like the debug `spawn_multiplier`: a positive rate adds linearly (`1 + rate`), a negative one divides hyperbolically (`1 / (1 + |rate|)`: -50% = 66.7%, -100% = 50%, -300% = 25%), so reductions have diminishing returns. `EnemySpawner.spawn_rate_factor()` holds the curve.

| Key | Meaning |
|---|---|
| `min_multiplier` | Lowest share of a normal wave the stat can bring the spawns down to (`0.05` = 5%), however negative it gets. |

## `enemies.groups`

Read by `EnemySpawner.group_stage_factor()` and `stage_speedup()`. Makes later stages spawn bigger groups, more often.

| Key | Meaning |
|---|---|
| `stages_per_step` | A growth step happens every this many stages past the first (stage 6, 11, 16 with 5). `0` turns the growth off. |
| `group_growth_per_step` | Share of its own size each type's `group_max` (and the default `group_size`) gains per step, so growth is proportional: with `1.0` a Bulwark goes 1 → 2 and a Grunt 3 → 6 at stage 6, then 3 and 9 at stage 11. Results are rounded. |
| `interval_speedup_per_stage` | Spawn ticks (base interval and fastest tick) run `1 + this * (stage - 1)` times faster. 0.05 is about 1.95x at stage 20. The slowest tick is untouched, so a crowded arena still backs off. |

## `enemies.split_on_death`

Read by `src/Systems/enemies/split_on_death.gd`.

| Key | Meaning |
|---|---|
| `child_health_fraction` | Share of the parent's current (stage- and elite-scaled) health each child gets. |
| `spread_radius` | Pixels from the corpse at which children land, clamped to the arena. |

## `enemies.death_burst`

Read by `src/Systems/damage/area_burst_on_enter.gd`, the enemy death blast (`Toadstinker`).

| Key | Meaning |
|---|---|
| `damage_fraction` | Share of the owner's `item_damage` stat the blast deals (`3` = `3 × item_damage`), the same key item bursts use. Snapshotted in `_ready` and then softened by `enemies.scaling.damage_dealt_multiplier` like every enemy hit. |

## `enemies.roles`

Read by `EnemySpawner`. Every `enemies.rarity` row has a `role` (`horde` or `special`). The spawner rolls a roster per stage with separate slots for each role, so every stage fields at least one horde type and one special type.

| Key | Meaning |
|---|---|
| `horde_types_stage_1`, `horde_types` | Distinct horde types on stage 1 / later stages (heaviest row always in). |
| `special_types_stage_1`, `special_types` | Distinct special types on stage 1 / later stages (drawn by weight). |
| `special_share` | Chance a draw picks a special, while the alive cap allows it. |
| `special_alive_base`, `special_alive_per_stage` | Specials alive at once: `base + per_stage * (stage - 1)`. Counted through the `special_enemies` group. |

## `enemies.rarity`

Read by `src/Systems/enemy_spawner.gd`. One block per enemy type, keyed by its scene file name in `src/Systems/enemies/` without `.tscn`. Give every enemy in the spawn table a `weight`: common ones high, specials low, so the arena stays mostly grunts with the odd tough specialist. `base_health` is optional and only set for specials.

| Key | Meaning |
|---|---|
| `role` | `horde` or `special` (default `horde`). See `enemies.roles`. |
| `weight` | Spawn weight of that enemy's row in `src/Scenes/Game.tscn`, relative to the other open rows. The only place weights live: a scene not listed weighs `1`, and `0` never spawns it. |
| `group_max` | Most enemies of this type one spawned group may hold (`EnemySpawner.group_size_for()`). Commons use 3, specials 1 so they arrive alone. A scene not listed uses the spawner's `group_size`. Ignored for a row with `pack_size` above 1. |
| `base_health` | Replaces the `health` stat in the enemy's `Stats` node at spawn, before elite and stage scaling. Omit it to keep the scene's own health. |

## `modifiers.economy`

One block per economy modifier, keyed by its scene name in `src/Systems/Items/modifiers/`, read by `BaseModifier._economy_config()`. `docs/systems/economy.md` describes each modifier. "Extra stack" means every copy after the first.

| Block | Keys |
|---|---|
| `GildedEdgeModifier` | `per_unit` (damage per coin held). No `cap`: uncapped. |
| `MarketRallyModifier` | `per_unit` (attack speed per point of stock). No `cap`: uncapped. |
| `InsurancePolicyModifier` | `premium_base` (coins on stage 1), `premium_per_stage`, `survive_health` (HP left after a saved hit) |
| `BountyMarkModifier` | `interval` (seconds between marks), `coins_base`, `coins_per_stage`, `bonus_per_extra_stack` |
| `FireSaleModifier` | `stock_per_coin` (stock per coin of sale price), `bonus_per_extra_stack` |
| `TaxCollectorModifier` | `tax_rate` (share of money taken), `tax_rate_per_extra_stack` |
| `CreditLineModifier` | `credit_limit` (coins of debt allowed), `debt_interest` (share a debt grows by each shop), `debt_damage_penalty` (damage lost while in debt; the `credit_limit` stat tooltip reads this value) |

## `modifiers.miner_mine`

Read by `src/Systems/Items/modifiers/miner_mine_modifier.gd`, the Miner's mines (see `docs/systems/characters.md`).

| Key | Meaning |
|---|---|
| `lay_interval` | Seconds between mines; also the stretch of fire one mine packs. |
| `damage_multiplier` | Damage of a mine shot relative to the weapon's own (1.5 = +50%). |
| `trigger_radius` | Meters from the mine's centre an enemy body sets it off; also its drawn size. |
| `max_mines` | Mines left on the ground at once; laying past it removes the oldest. |
| `lay_sound_db` | Volume offset (dB) of the mine-laying click. |

## `modifiers.corpse_burst`

Read by `src/Systems/Items/modifiers/corpse_burst_modifier.gd`. Catalog row in `docs/systems/modifiers.md`.

| Key | Meaning |
|---|---|
| `radius` | Blast radius in meters at `area_size_multiplier` 1. |
| `damage_fraction` | The burst deals `item_damage × damage_fraction × damage`. |
| `bonus_per_stack` | Extra share of that damage per stack beyond the first (0.5 = +50%). |
| `crit_chance` | Base chance the burst crits. The holder's `critical_chance_increase` raises it. |
| `crit_multiplier` | Damage multiplier of a burst crit. The holder's `critical_multiplier_increase` raises it. |

## `sounds.explosion`

Read by `src/Scenes/particles/explosion_burst.gd`: every blast (`Explosion`, the Toadstinker's `AreaBurstOnEnter`) plays its sound there. The clips are in `src/Assets/sounds/explosion/`.

| Key | Meaning |
|---|---|
| `sound_db` | Volume offset (dB) of the blast sound. |
| `sound_pitch_rand` | Random pitch offset (±) so repeated blasts do not sound identical. |

## `sounds.toadstinker_burst`

The blast sound of the Toadstinker's death burst. `EnemyToadstinker.tscn` names this section through `AreaBurstOnEnter.burst_sound_section`, so it is mixed on its own; item blasts keep `explosion`.

| Key | Meaning |
|---|---|
| `sound_db` | Volume offset (dB) of the Toadstinker's blast sound. |
| `sound_pitch_rand` | Random pitch offset (±) so repeated blasts do not sound identical. |

## `modifiers.spinning_shurikens`

Read by `src/Systems/Items/modifiers/spinning_shurikens_modifier.gd` and `src/Scenes/spinning_shuriken.gd`. See `docs/systems/modifiers.md` (catalog row).

| Key | Meaning |
|---|---|
| `shurikens_per_stack` | Most shurikens alive per stack of the modifier. Two stacks cap at twice this. Each direct hit adds one shuriken until the cap. |
| `duration` | Seconds a shuriken lives. A hit at the cap resets the oldest shuriken's time to this. |
| `damage_fraction` | Share of `item_damage` each shuriken deals per hit (0.5 = 50%). |
| `orbit_radius` | Orbit distance from the holder, in meters. |
| `orbit_speed` | Orbit speed, in degrees per second. |
| `hit_sound_db` | Volume offset (dB) of the swipe clip a shuriken plays when it hits an enemy. |
| `crit_chance` | Base chance a shuriken hit crits (0.1 = 10%). The holder's `critical_chance_increase` raises it. 0 = never crits. |
| `crit_multiplier` | Damage multiplier of a shuriken crit (2.0 = double). The holder's `critical_multiplier_increase` raises it. |

## `modifiers.reflect_projectiles`

Read by `src/Systems/Items/modifiers/reflect_projectiles_modifier.gd` (through `BaseModifier.item_crit_chance_with`). See `docs/systems/modifiers.md` (catalog row).

| Key | Meaning |
|---|---|
| `crit_chance` | Base chance a reflected shot crits (0.1 = 10%). The holder's `critical_chance_increase` raises it. 0 = never crits. |
| `crit_multiplier` | Damage multiplier of a reflected crit (2.0 = double). The holder's `critical_multiplier_increase` raises it. |

## `modifiers.stat_on_kill`

Read by `src/Systems/Items/modifiers/stat_on_kill_modifier.gd`. Catalog row in `docs/systems/modifiers.md`.

| Key | Meaning |
|---|---|
| `proc_chance` | Chance a kill pays out the stat gain (0.05 = 5%). Rolled once per kill; stacks scale the gain, not the chance. |

## `modifiers.projectile_bounce`

Read by `src/Systems/Items/modifiers/projectile_bounce_modifier.gd`. Catalog row in `docs/systems/modifiers.md`.

| Key | Meaning |
|---|---|
| `max_bounces` | Extra enemies a projectile bounces to after its first hit, per stack. A weapon `.tres` or a `weapon_classes` tier that declares `bounce` sets its own `max_bounces`, which overrides this default for that weapon. |

## `modifiers.needle_explosion`

Read by `src/Systems/Items/modifiers/needle_explosion_modifier.gd`. Design in `docs/plans/modifier-ideas.md` §19; catalog row in `docs/systems/modifiers.md`.

| Key | Meaning |
|---|---|
| `cooldown` | Seconds between bursts. Only a hit that lands starts one. |
| `needles_base` | Needles in a burst at 1 stack. |
| `needles_per_stack` | Extra needles per stack beyond the first. |
| `damage_fraction` | Each needle deals `(item_damage + armor × armor_ratio) × damage_fraction × damage`. |
| `armor_ratio` | Share of the holder's armor (never negative) added to a needle's damage. |
| `needle_speed` | Needle speed, in pixels per second. |
| `needle_life_time` | Seconds before an unused needle is removed. Sets its reach: `needle_speed × needle_life_time` px. |
| `needle_radius` | Collision radius of a needle, in pixels. |
| `needle_length` | Drawn length of a needle, in pixels. The sprite is authored larger and scaled to this in code. |
| `needle_texture` | Sprite path, `src/Assets/projectiles/needle.png` (cut from the needle sheet, full resolution, mipmapped). |
| `crit_chance` | Base chance a needle crits (0.15 = 15%). The holder's `critical_chance_increase` raises it. |
| `crit_multiplier` | Damage multiplier of a needle crit. The holder's `critical_multiplier_increase` raises it. |

## `sounds.run_event`

Read by `src/ui/numberspawn/run_event_spawner.gd`, the floating text of the Run history.

| Key | Meaning |
|---|---|
| `sound_db` | Volume offset (dB) of the pop that plays with each message. |
| `sound_pitch_rand` | Random pitch spread, so a payday's stacked messages do not sound identical. |

## `world.arena`

Read by `src/Systems/arena.gd`. The ground art is brown; each theme recolours it (and the wall outline) with a hue-rotate shader. A random theme is picked when the arena loads and a different one at every `StageManager.start_new_stage()`.

| Key | Meaning |
|---|---|
| `decor_chance` | Chance that each 64 px ground cell gets one decor sprite (from `tiles_decor.png`, or the theme's own `decor` sheet). |
| `decor_scale` | Scale of a decor sprite (the sheet cells are 128x128 px, so 0.5 is 64x64, one ground cell). |
| `themes` | List of themes, one picked per stage: `{name, hue_shift, saturation, brightness}` recolours the flat ground and the border (`hue_shift` is degrees, the art starts brown so ~75-100 is green; the others are multipliers). An optional `decor` is the path of an 8x8 sheet of transparent-background sprites, or a list of such paths (each sprite picks a sheet at random), scattered over the ground instead of the default sheet; unlike the default it is not recoloured, so pair it with a ground colour that suits it. Sheets are `src/Assets/tiles/tiles_<biome>_<n>.png` (pandora, moon, jungle, desert, lakebed, tundra); none is global, each is listed only on the ground colours that suit it (e.g. moon on `ash`/`night`/`moon`, tundra on `ice`/`snow`). Add a row for a new look; an empty list leaves the art brown. |

## `weapons`

Read by `BaseWeapon._first_shot_stagger()` in `src/Systems/weapon/BaseWeapon.gd`.

| Key | Meaning |
|---|---|
| `first_shot_stagger` | Share of one firing cycle each weapon past the holder's first slot adds to its **first** shot's wait, so weapons equipped together do not all fire on the same frame. `0.1` spreads a six-weapon loadout over roughly half a cycle. It shifts only the opening shot: `wait_time` is restored immediately after, so the sustained fire rate is unchanged. `0` turns the stagger off; the first slot has no offset regardless. |

## `weapon_classes`

Read by `WeaponClasses` (`src/Systems/weapon/weapon_classes.gd`) from the holder's counts; see `docs/systems/weapons.md`, "Weapon classes and set bonuses". Each class block holds `tiers`, an array with one entry per threshold. Tier 0 applies at `thresholds[0]`, tier 1 at `thresholds[1]`, and a tier's bonuses stack on the tiers below it.

| Key | Meaning |
|---|---|
| `thresholds` | Weapons of a class needed for each tier, in order (`[2, 4, 6]` shipped). A count of 3 is on tier 0; 4 climbs to tier 1. |
| `classes.<Name>.tiers[i]` | The bonus that tier gives. A number key publishes a stat the weapon getters read (see below); `bounce`, `poison`, `knockback`, `crit_explosion`, `armor_shred` and `stun` attach a bound effect. |

Number bonuses: `pierce` (extra targets per projectile), `critical_chance_increase` / `critical_multiplier_increase` (a share of the weapon's own crit, like the holder stat of the same name), `attack_speed_increase` (a share), `area_size_increase` (a share, `AreaWeapon` reach), `life_leech` (chance per hit to heal 1 HP, Brawl hits only), `spread_reduction` (a share of the SMG/Shotgun cone), `double_shot_every` (N = every Nth attack fires a second volley, 0 = off).

Effect bonuses: `bounce` (`max_bounces`, `bounce_range` in meters), `poison` (`chance`, `duration`, `tick_interval`, `max_stacks`, `damage_multiplier`), `knockback` (`strength` in m/s, `duration`), `crit_explosion` (`fraction` of the crit's damage, `radius` in meters), `armor_shred` (`amount`, `duration` in seconds), `stun` (`duration` in seconds). `poison_max_stacks` adds to the poison effect's `max_stacks` for that class rather than publishing a stat.

The policy for how much a full set may give is in `docs/systems/balance.md` §2.2.3.

## `stage_choice`

Read by `StageManager.choice_every_stages()` in `src/Scripts/stage_manager.gd`. See `docs/systems/stage_manager.md`.

| Key | Meaning |
|---|---|
| `every_stages` | The shop's **Go next** asks "final boss or one more stage?" after every stage whose number is a multiple of this. `3` (shipped) = after stages 3, 6, 9... `1` asks after every stage. Clamped to at least 1. |

## `final_boss`

Read by `src/Systems/boss_spawner.gd`, `src/Systems/boss/boss_brain.gd`, `src/Systems/boss/boss_attack.gd` and `src/Systems/boss/boss_bullets.gd`. See `docs/systems/final_boss.md`. Lists marked *per phase* have one entry per phase (1, 2, 3).

| Key | Meaning |
|---|---|
| `base_health` | The final boss's health on stage 0. Read by `BossSpawner._apply_scaling()`; ordinary stage bosses keep the scene's base (10). |
| `health_growth_per_stage` | Health added per stage of scaling for the final boss, on top of `base_health`. The final boss is scaled `current_stage + final_boss_extra_stages` stages, so the shipped `300 + 400 × n` gives 2300 at the usual stage-5 scaling. Ordinary bosses use the `BossSpawner.health_growth_per_stage` export (250) instead. |
| `phase_thresholds` | Health fractions that end phase 1 and phase 2. A hit is cut short at the next one, so no phase is skipped. |
| `intro_time` | Seconds after spawning before the first attack. Kept equal to `name_card_time`, so the first attack comes as the card fades. |
| `name_card_time` | Seconds the boss's name card is on screen (fade in, hold, fade out). |
| `sound_volume_db` | Volume offset for every boss sound. |
| `shake` | Camera kick in px (before the options slider) per moment: `phase` (phase change), `wall` (ram hits a wall), `blast` (safes land), `erupt` (burrow eruption), `death`. |
| `transition_time` | Seconds the boss stands still and takes no damage between phases. |
| `attack_gap` | Seconds of walking between one attack's recovery and the next telegraph. |
| `keep_distance` | *Per phase.* Distance in px the boss walks to between attacks (0 = right onto the player). |
| `speed_mult` | *Per phase.* Movement speed multiplier. |
| `phase3_damage_taken_mult` | Damage multiplier on hits the boss takes in phase 3. |
| `coin_speed`, `coin_size`, `coin_life`, `coin_hit_radius` | Coin speed (px/s), drawn size (px), lifetime (s), and collider radius as a fraction of `coin_size`. |
| `coin_damage` | A coin's damage before the boss's `damage` stat and the attack's `damage_mult`. |
| `attacks.<key>` | One block per attack. Every block has `weight` (pick chance), `phases` (which phases may pick it), `telegraph` and `recover` (seconds). |
| `attacks.coin_spray` | `count` coins per volley over `spread_deg`; `volleys` volleys, `volley_interval` s apart; `damage_mult`. |
| `attacks.dividend_ring` | `count` slots in the ring, `gap` of them left empty towards the player; `speed_mult` on `coin_speed`; `damage_mult`. |
| `shockwave_radius`, `shockwave_force`, `shockwave_duration` | The phase-change push: reach (px), knockback speed (m/s) and how long it lasts (s). No damage. |
| `adds_phases`, `adds_interval`, `adds_pack_size`, `adds_max_alive`, `adds_spawn_distance` | Debt Collectors: which phases spawn them, seconds between packs, swarmers per pack, the alive cap, and spawn distance from the player (px). |
| `enrage_time`, `enrage_recover_mult` | Seconds of fight before the boss enrages, and the multiplier on its recoveries and attack gaps after that. |
| `plate_burst_radius` | Size (px) of the visual pop when the ram plate breaks at phase 3. |
| `death_time_scale`, `death_slowmo_time`, `death_ramp_time` | The kill's slow motion: time scale, real seconds held, real seconds easing back to 1. |
| `death_coins`, `death_coin_lifetime` | The kill's coin fountain: particle count and lifetime (s). |
| `attacks.gold_rush` | The ram script with `charges` 4: each charge runs until a wall (or `max_duration`), then re-aims after `between` s. Same keys as `attacks.ram`. |
| `attacks.golden_beam` | `arc_deg` swept over `sweep_time` (s), beam `length` and `width` (px), `hit_interval` (s, per body), `damage` (times the damage stat). |
| `attacks.margin_call` | `close_time`, `hold_time`, `open_time` (s), `min_radius` (px around the boss), `start_radius` (px, only without an arena), `ring_width` (px), `hit_interval` (s), `damage` (times the damage stat) to anything outside the ring. |
| `attacks.ram`, `attacks.double_ram` | One script: `charges` (1 or 2), `between` (pause between charges, s), `speed_mult` on movement speed while charging, `max_duration` per charge (s), `wall_stagger` (extra recovery after a wall hit on the last charge, s), `line_length` of the telegraph line (px). |
| `attacks.safe_drop` | `count` safes, `fall_time` (s), blast `radius` (px), `scatter` (px around where the player is heading), `drop_height` and `safe_size` (px, visual), `damage` (times the boss's damage stat). |
| `attacks.burrow` | `track_time` and `lock_time` (s), `mound_speed` (px/s), `mound_size` (px), `erupt_radius` (px), `damage` (times the damage stat), and the eruption ring: `ring_count`, `ring_gap`, `ring_speed_mult`, `ring_damage_mult`. |
| `attacks.coin_spiral` | `duration` (s), `arms`, `interval` between shots (s), `turn_deg` per shot, `speed_mult`, `damage_mult`. |

## Adding a new setting

**Do not hardcode tunable numbers.** Any chance, weight, minimum, multiplier, cap or other value someone might rebalance goes into `game_config.json`, not into a `const` or a literal in a script. A `const` is fine only for a true invariant (an array index, an enum, a unit conversion).

Add the key to the JSON, read it where it is used with `GameConfig.section("...").get("key", fallback)`, and document it in this file. Keep a fallback in code so a missing key does not break the game.

`test/Systems/Items/test_item_generation_config.gd` checks that the file parses and that every key under `modifier_weights` names a real modifier scene, so a typo there fails a test instead of silently doing nothing.

## `enemies.chase_distance`

Read by `src/Systems/movement/bahaviour/chase_distance_movement_behaviour.gd` (the Gunner).

| Key | Meaning |
|---|---|
| `resume_distance_factor` | A holding enemy walks again only once the target is past `stop_distance * (1 + factor)`. The gap stops it stuttering when the player circles just outside its stop distance |

## `enemies.egg_layer`

Read by `src/Systems/movement/bahaviour/egg_layer_movement_behaviour.gd` and `src/Systems/enemies/hatch_after.gd`.

| Key | Meaning |
|---|---|
| `egg_interval` | Seconds between eggs. |
| `max_eggs` | Most of one layer's eggs alive at once. |
| `keep_away` | Pixels from the player the layer keeps; closer than this it runs away. |
| `lay_pause` | Seconds it stands still while laying. |
| `egg_health` | Health of each egg. |
| `hatch_time` | Seconds from laid to hatched. |
| `hatch_telegraph` | Last seconds of `hatch_time` the egg swells and shakes. |
| `hatch_swell` | Extra scale share the egg reaches by the hatch. |

## `enemies.territorial_giant`

Read by `src/Systems/movement/bahaviour/territorial_movement_behaviour.gd`.

| Key | Meaning |
|---|---|
| `aggro_radius` | Pixels from the giant inside which it turns angry. Also the drawn ring. |
| `leash_radius` | Pixels beyond which the player counts as escaped. Larger than `aggro_radius`. |
| `calm_down_time` | Seconds the player must stay beyond the leash before it calms. |
| `angry_speed_scale`, `calm_speed_scale` | Shares of its movement-speed stat. Above 1 gains nothing: `Enemy` clamps to the stat. |
| `wander_radius` | How far a calm wander point is picked from the giant. |
| `burrow_time` | Seconds of the sink-away at wave end, before it frees itself without a reward. |

## `world.trees`

Read by `src/Systems/tree_spawner.gd`. `docs/systems/trees.md` has the mechanics.

| Key | Meaning |
|---|---|
| `roll_interval` | Seconds between spawn rolls during a wave. |
| `spawn_chance` | 0-1. Chance one roll adds a tree. Expected trees per wave = `phase_duration / roll_interval * spawn_chance`. Never scales with the stage. |
| `health` | A tree's health on stage 1, multiplied by the enemy stage curve (`enemies.scaling`). |
| `coins_min`, `coins_max` | Coins paid for a felled tree, rolled inclusive, then scaled by `coin_gain`. |
| `item_drop_chance` | 0-1. Chance a felled tree also drops an item pickup. The fruit (heal pickup) always drops. |
| `min_player_distance` | Pixels from the player a tree must spawn at least. |
| `arena_margin` | Pixels from the arena edge a tree keeps. |
| `spawn_attempts` | Re-picks of the spot before a tree spawns closer than `min_player_distance`. |
| `sprout_time` | Seconds the `TreeSprout` effect plays before a rolled tree appears. |
