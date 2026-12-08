# Balance

Purpose
- The single source of truth for **how much power a weapon, item, modifier or character is allowed to give**, and how to check a new one before it ships.
- **Read this before adding a weapon, an item, a modifier or a character.** Section 5 (weapons) and Section 7 (modifiers) end in copy-paste checklists.
- This document is **prescriptive** — it states rules, not facts about the code. It is deliberately kept free of audit material so it stays stable: when the game changes, this file should not need to. What the game does *today*, including where it breaks these rules, lives in **`docs/systems/balance_audit.md`**.
- Conventions: **[CURRENT]** marks a statement about the code as written. **[PROPOSED]** marks the intended target state, not yet implemented. A rule marked **[PROPOSED]** is not enforced by code.

---

## 1. The core rule

> ### An item changes a character's power by **at most +15%**. Never more.
>
> A single item may never add more than 15% to a character's offense or its
> survivability, no matter what it does mechanically. If an item needs to feel
> bigger than that, it is a weapon (Section 5), not an item.

Why 15% and not "as much as feels good":

- With a +15% ceiling, reaching **5× baseline power takes ~12 items** (`ln 5 / ln 1.15 ≈ 11.9`). That is a normal roguelike run length, and it means every item you pick is a real decision instead of a rounding error.
- Without a ceiling, one item decides the run. A build is only as strong as its luckiest offer, and the shop cannot be balanced by tuning enemy HP because the player's power has no upper bound.
- The ceiling is per item, **not per stack**. Three cheap items that each give +15% are fine (+49%). One item that gives +300% is not, because the player cannot decline it without declining the whole offer row.

### 1.1 How power is measured

Two independent axes. An item is legal only if it is under the cap on **both**.

**OFF — offense**, `WB` (weapon budget):

```
WB = damage_per_volley × attacks_per_second

# from BaseWeapon.gd:45-49 and BaseWeapon.gd:152
damage_per_hit  = (weapon.base_damage + Σ weapon.scaling[stat] × stats.get_stat(stat)) × stats.get_stat("damage")
attacks_per_sec = stats.get_stat("attack_speed") × weapon.base_attack_speed
```

`WB` is always evaluated **at baseline character stats** (`damage 1.0`, `ranged_damage` / `melee_damage` / `area_damage` 0.0, `attack_speed 1.0`, no items) unless stated otherwise. That is deliberate: the character's items then multiply every weapon equally, so weapons stay comparable to each other forever. A weapon's own two `.tres` numbers never change; the character around it does.

Section 5 splits this into `WB_raw` (the `.tres` numbers) and `WB_solo` (after the uptime discount). `WB` here means `WB_solo` — use whichever the surrounding section names.

**DEF — survivability**, `EHP` (effective hit points), over a 10-second exposure window:

```
mitigation   = 10.0 / (10.0 + armor)          # Damage.armor_multiplier()
shield_pool  = energy_shield + heal_per_second × 10.0
EHP          = (max_health + shield_pool) / mitigation
```

The 10-second window is what makes regen and life leech scoreable: a +0.5 HP/0.5s regen (`flat_regen_modifier.gd`, the shop default) is +10 EHP, not a rounding error.

**Δ% = (after − before) / before**, per axis. Report both.

### 1.2 The two hard failures this rule exists to prevent

| Failure | What it looks like | Rule that stops it |
|---|---|---|
| **Item inflation** | One item is worth +200% or more. | §2 item budget table, §3 per-stat budgets. |
| **Snowball** | A weapon found at stage 3 doubles a build that already has 10 items. | §4.4 anti-snowball rule. |

### 1.3 The third axis — ECO (economy)

An economy item gives no offense and no survivability. It pays coins, and the coins buy power later. It is budgeted on a third axis so it can be compared with the other two. The mechanics are in `docs/systems/economy.md`.

```
ECO = coins the item returns from the shop it was bought in to the stage-3 shop,
      each coin divided by that stage's price growth  1 + item_price_growth_per_stage × (stage − 1)
ROI = ECO / the price paid
```

Measured for a purchase in the **stage-1 shop**, against the **income profile** below. Coins are deflated because prices rise each stage: a coin earned at stage 3 buys half of what it did at stage 1.

| Rule | Value | Why |
|---|---|---|
| ROI of a coin-returning item | **2.0 … 3.0×** | Below 2× a stat item is always the better pick. At 3× the item returns three price-1 stat items' worth of coins, bought late: +9…15% power, delayed — exactly the §1 cap. |
| ROI of a shop-quality item (free rerolls) | **1.5 … 3.0×** | Coins saved understate a reroll, whose value is the better offer it finds. |
| Upside | economy only | No `OFF`/`DEF` gain. The cost is fighting the next wave without one. |
| Cash-out modifiers (coins or stock → a combat stat) | the §1 cap, +15% at their cap | They are `OFF` items whose size depends on the economy, so they are budgeted like any other item. |
| Anything that compounds | a config cap | Stages past 3 have no ceiling. |

**Income profile [CURRENT]** — measured 2026-11-22, Multitasker, stages 1-3, one run. It is a measurement, not a design value; re-measure it when enemy pacing or rewards change.

| Stage | Kills | Income (kills + boss) | Carried into the shop | Spent in the shop |
|---|---|---|---|---|
| 1 | 45 | 50 | 0 | 42 |
| 2 | 70 | 80 | 8 | 55 |
| 3 | 62 | 77 | 33 | 93 |

`test/Systems/economy/test_economy_roi_budget.gd` holds the shop-spend column of this profile and checks the economy items that are in budget against the band, through the real payout code, with the item numbers read from `game_config.json`. Change a `roll` or a modifier number and the suite says whether it is still in budget.

Not checked, and why:
- `coin_gain` and `interest_rate` items pay back only **1.03×** and **0.65×** at their shipped rolls, under the 2× floor. They are tracked in `docs/systems/balance_audit.md` (rows 23-24) instead of enforced by the suite.
- `resale_value` and `FireSaleModifier` return coins only when something is sold, and the profile has no sales data.
- `InsurancePolicyModifier` is a `DEF` item whose value is a death avoided, not coins.
- The Tycoon's `WB_solo` and EHP are shown in the character table (§5), which no longer enforces a band; his Credit Line and starting stock are an economy kit that table does not see.

---

## 2. Power budgets at a glance

### 2.1 Items — price **is** the budget

`ItemPriceAnalyzer` (`src/Systems/Items/item_price_analyzer.gd:7-10`) already prices offers in four bands. Make the bands mean something: **the price of an item is its power budget.** An offer is correct if a player would be happy to pay that many stat items' worth of a smaller gain for it.

| Price | Category | Share of generated offers **[CURRENT]** | Target Δ power | **Hard cap** | May do |
|---|---|---|---|---|---|
| 1 | Stat item | 40% (`item_factory.gd:178`) | +3 … +5% | **+5%** | Change exactly one stat, by a small amount |
| 2 | Buff / debuff | 30% (`:180`) | +5 … +8% | **+10%** | Temporarily change one stat |
| 3 | Effect / modifier | 25% (`:182`) | +8 … +12% | **+15%** | Add one mechanic |
| 5 | Weapon | 10% (`shop_menu.gd:22`) | ×1.10 … ×1.25 | **×1.25** | Replace the character's damage engine |

A **cursed** item (the 35% roll, `item_factory.gd:18`) keeps the same band but **must** carry a real downside of **1.0 … 1.2× the magnitude of its upside** (§3.2). A curse that is a no-op on the current character is a bug, not a free item.

### 2.2 Weapons

All figures are `WB_solo` (§4.1) — the effective DPS a weapon actually delivers, uptime included. Stated as multiples of the T0 reference so the table is archetype-independent: the Fist is `WB_raw 10.0` at melee uptime 0.70, so `WB_solo 7.0`. A ranged T1 with `WB_raw 8.0` at uptime 0.95 is `WB_solo 7.6` — the same tier.

| Tier | `WB_solo` | Multiple of T0 | Where it appears |
|---|---|---|---|
| **T0 starting** | 7.0 | 1.00× | Character's innate weapon. Not purchasable, not in `src/Resources/weapons`. |
| **T1 common** | 7.5 – 9.0 | 1.10 – 1.25× | Early shop, price 5 |
| **T2 uncommon** | 10.0 – 11.5 | 1.40 – 1.60× | Mid shop |
| **T3 rare** | 13.0 – 15.5 | 1.80 – 2.20× | Late shop |
| **T4 legendary** | 18.0 – 21.0 | 2.50 – 3.00× | ≤ 1 per run |

### 2.2.1 Solo vs clear — two numbers, not one

`WB_solo` ranks a weapon against **one** target. It cannot rank a weapon against a pack, because a weapon that reaches more bodies does not multiply its own per-hit damage — it spends the same budget on more targets. Every weapon therefore has two independent figures:

| | Solo DPS | Clear DPS |
|---|---|---|
| **Measured against** | 1 enemy in range | N enemies clustered |
| **What varies** | damage × rate × uptime | the same, × how many bodies the archetype reaches |
| **Archetype reach** | always 1 | melee arc: all in cone · projectile: `1 + pierce` · aura: all in radius · contact: bodies touching you |

Balance a weapon on **solo first**, then read clear as the archetype's payoff. A weapon that is strong on both is out of budget; a weapon strong on neither is a dead pickup. Reaching more bodies is a *legitimate* reason for a weapon to be strong in a pack — it is the entire point of the cone, the aura and the pierce — so clear DPS is bounded by the archetype, not by the same tier band.

For scale, the pack figures below assume **4 clustered enemies**: the Fist sweeps an arc and hits all 4; the Pistol is capped by `pierce`; the aura catches all 4 in radius; contact assumes 2 bodies can physically touch you at once.

### 2.2.2 The five weapons as measured **[CURRENT]**

`docs/systems/balance_audit.md` holds what is broken; this is the balanced state the numbers below were tuned to. Fist is the T0 reference and is unchanged.

| Weapon | Archetype | `base_damage` | Rate | Range | Solo | vs Fist | Clear (4) | vs Fist |
|---|---|---|---|---|---|---|---|---|
| **Fist** | melee arc | 10.0 | 1.0 | 1.0 | **7.0** | 1.00× | 28.0 | 1.00× |
| Pistol | single shot + pierce 2 | 11.5 | 0.9 | 1.33 | **8.8** | 1.26× | 26.4 | 0.94× |
| Shotgun | pellet cone, 5 pellets | 3.5 | 0.8 | 1.33 | **9.9** | 1.41× | 39.7 | 1.42× |
| DeathAura | aura + stacking poison | 6.0 | 0.5 | 0.8 | **17.9** | **2.55×** | 71.4 | **2.55×** |
| Thorns | contact | 5.0 | 1.6 | — | **7.2** | 1.03× | 14.4 | 0.51× |

Reading the spread, which is the intended part:

- **Thorns is weakest in a pack (0.51×) by design.** Only bodies physically touching you can be hit, versus the Fist's arc sweep. That is the contact archetype's cost for dealing with melee at zero range, and it should not be inflated away.
- **The Pistol trades clear (0.94×) for reach.** `pierce 2` reaches 3 bodies, not 4, so it cannot match an arc or an aura; it pays for that with a 1.33 m range that keeps it safe.
- **DeathAura's solo figure is a steady-state number, and it is the one weapon where the table is known to disagree with playtest.** Two effects push its *measured* output below the modelled 17.9:
  1. It **ramps**. Poison reaches its 3-stack cap ~8 s after first contact (§4.5), so a short encounter never sees the steady state at all.
  2. The §4.3 area uptime of **0.85 is too generous for a short aura**. That figure was chosen for an aura that is essentially always in contact with something; at 0.8 m the aura spends much of a fight with nothing in radius, and every one of those seconds is a full stop on both the weapon's hits and poison re-application. Tuning it to `base_damage 2.5` — a modelled 7.4, i.e. 1.06× the Fist — still played as *weak*, which is the measurement that the 0.85 assumption, not the `.tres` number, was the thing that was wrong.

  It now sits at **2.55× the Fist on paper, above the T4 legendary ceiling**, and is the one weapon whose budget is deliberately set by feel rather than by the §4.3 table. If it now over-performs in a long fight, `max_stacks` is the cleanest lever (2 drops it to 1.75×) — it costs the player the stacking identity last, so prefer it over cutting `base_damage`, which weakens every hit including the weapon's own.

Three notes on how these were derived, because they are the parts that are easy to get wrong:

- **The Shotgun is budgeted on `pellet_count × base_damage`, not `base_damage`.** Each pellet deals the full `base_damage`, so `5 × 3.5 = 17.5` lands on one target at 0.6/s = `10.5` raw. Budgeting it as `3.5 × 0.6` would have understated it by 5×.
- **DeathAura is budgeted on `base_damage × (max_stacks + rate)`, not `base_damage × rate`.** Poison deals full hit damage per stack per second, so its cap of 3 makes `(3 + 0.5) × 6.0 = 21.0` the real figure (§4.5) — `3.0` from the weapon's own hits plus `18.0` from poison at cap.
- **The aura's range is 0.8 m, not the Fist's 1.0 m, even though both weapons reach "about a body length".** An aura is a *circle* of that radius and the Fist is an *arc*, so at equal radius the circle catches strictly more. 0.8 m keeps clear at parity with the Fist instead of above it. The previous 0.66 m was below the character's own hitbox, so it rarely pulsed at all.

Full design rules and a worked example in Section 5.

### 2.2.3 Weapon-class set bonuses

A weapon class's three tiers (2 / 4 / 6 weapons, `weapon_classes` in `game_config.json`) are budgeted as **one step of the weapon tier table**, not as items:

> **All tiers of one class together ≤ ×1.6** of the class weapons' damage with no tier.

A full six-weapon commitment is a real power spike and should feel like one, but it may not beat the ×1.6 step between adjacent weapon tiers (§2.2). Treat the tiers roughly as ×1.10 at 2, another ×1.15 at 4 and another ×1.25 at 6; a tier that breaks the product has to shrink. The bonus is scoped by `BaseWeapon.classes`, so a mixed build pays slots without collecting the full set — that is the cost the ×1.6 buys.

The rule is not enforced by a test yet; the tiers ship as starting proposals in `game_config.json`. See `docs/systems/weapons.md`, "Weapon classes and set bonuses".

### 2.3 The scaling budget across a whole run

**[PROPOSED]** Total player power at the end of each stage, measured in multiples of the T0 baseline:

| Point in run | Target power | How it should be reached |
|---|---|---|
| Stage 1 start | 1.0× | Starting weapon only |
| Stage 1 end | 1.8 – 2.2× | ~4-5 items |
| Stage 2 end | 3.0 – 3.5× | +1 weapon, ~8-10 items |
| Stage 3 end (choice point) | 4.5 – 6.0× | ~12-14 items |

**Enemy HP is a sawtooth, not a ramp** (`enemies.scaling` in `game_config.json`, `docs/systems/game_config.md`): a grunt has `10 → 12 → 14 → 12` HP over stages 1-4, then the same shape one step higher each cycle. It used to grow ×5 across stages 1-3 (`10 → 30 → 50`), the curve this section's power targets were written against. With HP now ×1.4 at the stage-3 peak, a build at 4.5-6× power kills a stage-3 grunt several times faster than it did at stage 1, so **the power targets above are stale until a balance pass picks new ones** (either lower player power or a steeper pattern).

**Stage 3 is no longer the end of the run.** From it on, every third stage (`stage_choice.every_stages` in `game_config.json`) the player chooses between the final boss and another stage (`docs/systems/stage_manager.md`), so the band above describes the point where the *decision* is first offered, not a hard ceiling. Every extra stage continues the same curve: enemy HP `10 × (1 + bonus)` from the sawtooth and the boss `10 + 250 × stage`, with no cap. The final boss uses its own curve from the `final_boss` config, `base_health` + `health_growth_per_stage` × stage (`300 + 400 × stage` shipped), evaluated at `current_stage + final_boss_extra_stages` (2). A player who took no extra stages faces stage-5 scaling, 2300 HP — above the curve's top row but a smaller jump than clearing a whole extra stage's health. The weapon ramp stops at `BossSpawner.LOADOUT_STAGE_CAP` (4), so boss *threat* flattens there even though its health and damage keep climbing.

---

## 3. Item generation budgets

**[PROPOSED] throughout.** This section is the target state for the generator. What the generator does today — the single `5-10% of base` roll and the never-reset `drop_pool` — is described in `docs/systems/item_factory.md`, and the specific numbers it produces wrong are rows 6, 7, 8, 19 and 23 of `docs/systems/balance_audit.md`.

### 3.1 Per-stat budget table

Every stat gets an explicit **Δ% per price-1 item**, plus a **cap on the total** the character may hold. The generator rolls inside the band; the caps are the real balance mechanism, because they stop a build from stacking one stat into a runaway.

| Stat | Price-1 item gives | Cap | Why |
|---|---|---|---|
| `damage` | **+3%** (percent) | ×3.0 | Cleanest WB scaling; multiplies everything |
| `attack_speed` | **+3%** (percent) | ×3.0 | Multiplies on-hit riders too (§6.1) — capped harder than it looks |
| `ranged_damage` / `melee_damage` / `area_damage` | **+1.0** (flat) | **+3.0 total** each | A weapon gets `ratio × stat` (`weapons.md`, damage-type scaling), and the ratios are sized so one point is worth about the same DPS to each weapon. +1 at ratio 100% on a 10 `base_damage` weapon is +10% WB. Cap is mandatory |
| `health` | **+3% of max HP** | +100% | Percentage, not absolute, so it is character-independent |
| `armor` | **+1.0** | +15 | +1 armor = +10% EHP at 0 armor, +4% at 15 |
| `energy_shield` | **+1.5** | +30 | Recharges at 10/s, so 1 point ≈ 0.5 HP sustained |
| `movement_speed` | **+2%** | ×2.0 (600 px/s) | Both an offensive (kiting) and defensive tool — costs ~3% |
| `critical_chance_increase` | **+40–60%** of the weapon's own crit chance | ×2.0 | Raises each weapon's `crit_chance`, so a weapon with no base chance gains nothing. At mid-roll (+50%) it adds expected DPS of Pistol 10%, Fist 11.5%, SMG 5.4%, Shotgun 6.5%, Thorns 4.5% |
| `critical_multiplier_increase` | **+25–35%** of the weapon's own crit multiplier | ×2.0 | Raises each weapon's `crit_multiplier`. At mid-roll (+30%) it adds expected DPS of Pistol 12%, Fist 10.4%, SMG 6.4%, Shotgun 6.5%, Thorns 5.5%. Only worth anything on a weapon that crits |

The crit numbers are expected DPS, `E = 1 + chance × (multiplier − 1)`, so a crit item's gain is `E' / E − 1`. A damage item gives 5–10%, and the +15% per-item cap in §1 applies to these too: the rolls are sized so that the largest single crit item, at the top of its roll, stays at or under 15% (Pistol multiplier 14%, Fist chance 13.8%). The cap itself is unchanged.

**Crit tiers [PROPOSED].** Crit is a weapon's own pair of numbers, and the tier decides how big they are:
- **Low-crit** (Shotgun, SMG, Thorns): crit chance 10–20%, crit multiplier 2.0–2.5×.
- **High-crit** (Pistol, Fist): crit chance 15–30%, crit multiplier 2.0–3.5×.
- Inside a tier, the weapon with the higher chance has the lower multiplier and the reverse: Pistol 25% / 2.0× against Fist 15% / 3.0×.
- A weapon that never crits (Death Aura, enemies) keeps chance 0 and no increase helps it.

**Which increase a weapon should favour [PROPOSED].** A high-chance weapon should gain more from `critical_chance_increase` than from `critical_multiplier_increase`, and a high-multiplier weapon the reverse. The plain product does not give this on its own. A chance roll adds `p·r·(m−1)/E` and a multiplier roll adds `p·m·s/E`, so at equal roll sizes the multiplier roll wins by `m/(m−1) > 1` on every weapon. Making the rule hold needs a per-weapon efficiency on each increase. That mechanism is not built yet.
| `life_leach` | **+0.05** (flat, chance per hit to heal 1 HP) | +0.10 total (10% chance) | Re-score: it no longer scales with damage, so the old OFF/DEF double-dip note is obsolete |
| `projectile_pierce` | **+1** | +2 | Only meaningful for projectile weapons; +1 is a doubling on a piercing one |
| `projectile_speed_multiplier` | **+3%** | ×2.0 | Mostly uptime; low weight in the candidate pool |
| `area_size_multiplier` | **+2%** | ×2.0 | Area damage scales ~r², so +2% radius = +4% AoE damage |
| `item_damage` | **+3%** | ×2.0 | Renamed from `base_damage` to say it is *not* weapon damage; only two modifiers read it (§6.3) |
| `attack_range_multiplier` | — | — | Scales every weapon's own `weapon_range` through `BaseWeapon.range_with`. No per-item budget set yet |
| `luck` | **+10–20%** (fraction shown as a percent) | **none** (by design) | Raised the odds of a rarer shop/drop offer. Budgeted on the **ECO** axis, not OFF/DEF: a rarer offer is power *bought later* at a rarer offer's price, so it does not add a stat to the character. `+50%` = one stage deeper of rarity. Uncapped because the value is a *chance at* an offer, not a stat, and common stays the likeliest tier at any luck (the weight rule is in `docs/systems/item_factory.md`) |

Buff and debuff items use the same table, scaled by the price-2 band: a price-2 buff gives **2× the price-1 amount** and lasts `duration` seconds (default 3.0), with `max_stacks 10` — both defaults on `src/Systems/Items/Buffs/buff.gd`. Budget the *time-averaged* value, not the peak: `amount × min(duration, expected_uptime)`. A buff applies its payload **once per stack**, so the peak it actually reaches is `amount × stacks` — that is why the HUD's buff tile reports the multiplied total (`docs/systems/items.md`), and it is the number to budget against, not `amount`.

### 3.2 The curse — its budget **[PROPOSED]**

Every generated item gets exactly one downside, 35% of the time a real `COST` modifier (`FlatLifeDrainModifier`, `PercentLifeDrainModifier`) and otherwise a negated stat at ×1.0 or ×2.0 scale. **[CURRENT]** — see `docs/systems/item_factory.md`, "Gift and curse", for the two shapes and the `_roll_negative_modifier` split. The rules:

- **Curse magnitude = 1.0 … 1.2× the gift.** Use the §3.1 table for the gift, then take 1.0-1.2× of *that* — never a second independent roll. Today the curse is re-rolled independently (`_roll_negative_stat` calls `_generate_stat_modifiers` again), so a 0.5-HP gift can carry a 1.0-HP curse and a 1.0-HP gift a 0.5-HP curse.
- **The curse must never be a no-op.** A `-0.5 health` line on a 120 HP Soldier is a free item. Rule: if the curse's Δ% of the relevant axis is under **-1%**, re-roll the stat.
- **The curse may not target a stat the gift already used** — `_roll_negative_stat`'s `exclude` argument handles this, and the reason is in the code comment: `Dictionary.merge()` does not overwrite, so picking the same key would erase the curse.
- **`COST` modifiers are per-second drains, not one-time costs.** A `-0.25 HP / 0.5s` flat life drain (the shop default) is -0.5 HP/s = **-10 EHP over the §1.1 window**. Price a `COST` item's curse at 1.2× and do not let a drain item also carry a negated-stat curse.

---

## 4. Weapons — design rules

There are five weapons today and there will be dozens. Every new one is designed against this section.

### 4.1 The two numbers

A weapon resource (`BaseWeapon.gd`) exposes `base_damage` (`:8`), `base_attack_speed` (`:7`), `weapon_range` (`:19`, **in meters**) and a `modifiers` dict (`:9`) of built-in riders. Two derived figures decide everything:

```
WB_raw  = base_damage × base_attack_speed            # at baseline character stats
WB_solo = WB_raw × uptime                              # uptime: §4.3
```

`WB_solo` is the number that goes in the tier table (§2.2). It is measured **against one basic enemy, in range, no crits, no on-hit riders** — riders are budgeted separately in §4.5 so a weapon's baseline stays readable.

### 4.2 Archetypes and their split

Pick an archetype first; it fixes how `WB_solo` splits into rate and per-hit damage.

| Archetype | `base_attack_speed` | Hits per volley | Σ per-hit damage | `WB` per extra hit |
|---|---|---|---|---|
| Snipe / burst | 0.25 – 0.60 | 1 | 100% | n/a |
| Single shot | 0.8 – 1.2 | 1 | 100% | n/a |
| Rapid fire | 1.5 – 3.0 | 1 | 100% | n/a |
| Pellet / cone | 0.4 – 0.8 | 3 – 8 | **≤ 100%** | ≤ 33% |
| Beam / sweep | 1.0 – 2.0 | 1 tick hits all in arc | 25 – 40% per tick | ≤ 33% |
| Contact | 2.0 – 3.0 | all bodies touching | 25% each | ≤ 25% |

**Hard rules on the split:**

- `base_attack_speed ∈ [0.25, 3.0]`. **3.0 is a wall, not advice**: every on-hit rider in `src/Systems/Items/modifiers/` fires per hit, and the ones with a fixed `duration` accumulate stacks at `hits_per_second × duration` (§4.5), so raising the rate raises rider bookkeeping and projectile counts faster than it raises weapon power.
- **Pellet weapons are budgeted on the sum, not the per-pellet number.** `Shotgun.tres` deals the full `base_damage` on every pellet (`shotgun_weapon.gd`), so the number that matters is `Σ = pellet_count × base_damage` into one target. Budget `base_damage` against that sum rather than dividing it down per pellet: a shotgun that reads `5` on the card and deals `5` per pellet is honest, and the cone is what separates it from a single-shot weapon.
- **The `WB_raw` formula for a pellet weapon is `Σ per-hit damage × rate`, not `base_damage × rate`.** `WB_raw = base_damage × base_attack_speed` (below) assumes one hit per volley, so it understates any multi-hit weapon by its hit count. For the Shotgun the correct figures are `Σ = 5 × 3.5 = 17.5` and `WB_raw = 17.5 × 0.8 = 14.0` — which is why §4.8's `WB_raw` line must be read as "one hit per volley" and a pellet weapon's `base_damage` divided out before comparison.
- **[CURRENT]** `DeathAura.tres` is a case where this matters in the other direction: its poison deals the **full** hit damage per stack per second (`poison_modifier.gd:35`), so its steady-state output is `(max_stacks + base_attack_speed) × base_damage`, not `base_damage × base_attack_speed`. See §4.5 for how that is budgeted.

### 4.3 Uptime — why range is part of the budget

A melee weapon with `WB_raw 12` at 70% uptime delivers 8.4 effective DPS. A ranged weapon with `WB_raw 10` at 95% uptime delivers 9.5. `WB_raw` alone does not rank weapons, so every budget figure has to be stated at a real uptime:

```
WB_solo = WB_raw × uptime          # effective DPS actually delivered
WB_raw  = WB_solo / uptime = WB_solo × (1 / uptime)
```

The `1 / uptime` factor is the inflation a designer applies to the `.tres` numbers to hit a target `WB_solo`:

| Effective range | Typical uptime | Inflate `WB_raw` by |
|---|---|---|
| > 2.0 m (ranged) | 0.95 | ×1.05 |
| 1.33 – 2.0 m | 0.85 | ×1.18 |
| ≤ 1.33 m (melee swing) | 0.70 | ×1.43 |
| ≤ 0.2 m (contact / orbiting) | 0.90 | ×1.11 |

Movement speed is `1.0 m/s`, i.e. 300 px/s at `PIXELS_PER_METER 300.0` (`stats.gd:11,94`), so closing 1.33 m (400 px) takes ~1.3 s — that is where 0.70 comes from. Use 1.0 uptime for a melee weapon with enough knockback or a dash to close reliably.

**[CURRENT]** `Fist.tres` declares `weapon_range = 1.0` (300 px) — the property `BaseWeapon` actually exports. The stale `range = 300.0`, which no script exported and which was silently ignored so the Fist swung at the 400.0 default, is gone; `melee_weapon_node.gd`'s swing and hitbox stretch now follow the 1.0 m the file authors.

### 4.4 Anti-snowball rule **[PROPOSED]**

Two constraints, checked at the moment of purchase:

1. `WB_solo(new weapon) ≤ 1.25 × max( WB_solo(best weapon owned), WB_solo(character right now) )`
2. `WB_solo(new weapon) ≤ 1.5 × WB_solo(character right now)`

Constraint 2 is the strict one: a player who already invested in a damage build cannot double their output off one lucky offer. Constraint 1 is relative to the character's *current* output, not to the weapon alone — so a fresh player holding only a T0 Fist is correctly locked out of the upper tiers, and those tiers unlock as items raise the character past them. That is what makes "keep your best weapon" a strategy rather than a trap.

### 4.5 Budgeting on-hit riders

A weapon may declare riders in its `modifiers` dict (`weapon_builtin_effects.gd:15-35` currently supports `knockback`, `poison`, `pierce`). Riders are the easiest way to accidentally triple a weapon's power, because they fire **per hit**:

```
rider_WB = hit_damage_per_hit × hits_per_second × rider_multiplier
```

**A rider may add at most 25% of `WB_solo`.** At 25% the rider is a flavourful bonus; at 100% it is a second weapon wearing the first weapon's clothes.

**Exception — a sustained-DoT archetype, where the rider *is* the weapon.** The 25% cap assumes the weapon works without its rider and the rider is bolted on. That does not describe an aura whose identity is a stacking poison: the DoT is the damage, and budgeting it as a 25% garnish would leave the archetype unable to function. For these, budget the **whole** DoT-inclusive output against the tier band, and hold the stacking itself to the rules below:

- `max_stacks` is the DoT's power knob, not a safety limit. `poison_modifier.gd` ticks `damage_per_tick × stacks` every `tick_interval`, so peak DoT dps is `base_damage × max_stacks / tick_interval` — **budget the peak, not the average.** Applications arrive at `chance × base_attack_speed`, so reaching cap takes `1 / (chance × base_attack_speed)` seconds; a weapon whose DoT needs longer than its own reach window to ramp is under-budgeted in practice even when the peak is right.
- `duration` only has to outlast the gap between applications (`1 / (chance × base_attack_speed)`), so it is a **smoothness** knob, not a power knob. Power lives entirely in `max_stacks × tick_interval`.
- **[CURRENT]** `DeathAura.tres` (`base_damage 6.0`, rate 0.5, `max_stacks 3`, `tick_interval 1.0`, `duration 3.0`) reaches 3 stacks in ~8 s at 50% chance, then holds `3 × 6.0 = 18.0` poison dps plus `3.0` weapon dps = `21.0` raw, `17.9` `WB_solo` at §4.3 area uptime. That is **2.55× the T0 Fist** — the weapon is budgeted against the tier band, not the rider cap, and it now sits above the T4 legendary ceiling (§2.2). See §2.2.2 for why playtest and table disagree on this weapon.

The failure mode to watch for is a rider whose power is set by a `duration` rather than by a multiplier:

```
stacks  ≈ hits_per_second × duration        # unbounded case
stacks  = min(max_stacks, above)            # any DoT with a stack cap
rider_dps = hit_damage × stacks / tick_interval
```

Note that `attack_speed` **cancels out** in the unbounded case — the stack count and the weapon's own DPS both scale with hit rate, leaving `duration` as the multiplier. What makes that dangerous is that `duration` is a bare number with no budget attached.

A `max_stacks` cap breaks the cancellation and is the thing to budget instead: once the cap binds, raising `base_attack_speed` stops adding stacks and only adds the weapon's own damage, so the DoT's contribution becomes a *fixed* multiple of `base_damage` rather than a runaway. That is what makes `max_stacks` a legitimate power knob under the sustained-DoT exception above.

At its **script defaults**, `PoisonModifier` has `duration 3.0`, `tick_interval 1.0` and `max_stacks 500` (`poison_modifier.gd:11-12`), applies on every hit at 99.93% chance (`:9`), and each stack ticks for the **full hit damage** (`poison_modifier.gd:35` → `poison_effect.gd:52`). With an uncapped 500 the `duration` case above applies:

```
poison_dps = 3.0 × weapon_dps
```

**At those defaults poison alone is +300% WB, at any attack speed.** **[PROPOSED]** `duration 0.6` puts it at +60%, still above the 25% rider budget; the honest fix for a *rider* is `duration × multiplier = 0.25`. Note this is the **item-side** default, not the weapon case: `DeathAura.tres` overrides `max_stacks` to 3 and `chance` to 0.5, which is what brings it under the sustained-DoT exception.

Three more things about this modifier, all **[CURRENT]**:

- **`max_stacks 500` never binds** in normal play (9 stacks at 3 attacks/s). It is not a safety limit, it is dead configuration that reads like one.
- **`damage_per_tick` is set once and never refreshed.** `poison_effect.gd:20` assigns it in `start_effect`, and later hits only call `add_poison()`. Swapping to a bigger weapon mid-fight does not raise an already-applied poison, and `poison_modifier.gd:39`'s per-stack bonus is likewise only read at application time.
- **All poison sources on a target share one `PoisonEffect`** (`poison_modifier.gd:34-44` looks it up by name on the target's `Health`). A poisoned Death Aura and a poisoned Pistol therefore **add their stack counts together but both tick at whichever weapon applied poison first.** That is a correctness bug, not just a balance one.

The same `hits_per_second × duration` shape applies to Bomb (`bomb_on_hit_modifier.gd:8`, 30% of hit damage but attached per hit and detonating after 3 s) and to any future stacking DoT.

### 4.6 Validating against the stage curve

**[CURRENT]** enemy HP and DPS, from `EnemySpawner.health_bonus()` (`enemies.scaling` config) and `boss_spawner.gd:13-14`:

| Stage | Basic enemy HP | Basic enemy contact DPS | Boss HP | Boss weapon DPS |
|---|---|---|---|---|
| 1 | 10 | 8 | 260 | 45 |
| 2 | 12 | 16 | 510 | 110 |
| 3 | 14 | 24 | 760 | 278 |

(Basic enemy contact DPS = `5.0 × damage_stat × 1.6`, from the `Thorns` weapon it spawns with — `Enemy.gd` — so it is *per touching enemy*. That weapon is now the `contact_weapon` export's default, so an enemy that clears it does not hurt on touch at all, and the number above is only the basic enemy's. Boss weapon DPS is the summed `WB_raw` of its whole loadout from `boss_spawner.gd`: 2 boss shotguns per stage iteration, plus 2 Pistols from stage 3, plus its own contact weapon, with `damage_stat = 1 + stage`. A pellet weapon's `WB_raw` is `pellet_count × base_damage × base_attack_speed` (§4.2), so a boss shotgun contributes `4 × 3.0 × 0.6 = 7.2`. It assumes **every pellet connects**, which is the boss at best-case uptime — treat it as a ceiling, not a typical value. The pellets are deliberately slow, so real DPS sits well under this.)

**[CURRENT]** the roster of enemy types. These numbers are `.tscn` data, not design constants: a type is rebalanced by editing its scene, and `docs/systems/enemies.md` describes what each one is.

| Type | Scene | Health | Speed (m/s) | Contact DPS | Role |
|---|---|---|---|---|---|
| Grunt | `src/Systems/enemies/Enemy.tscn` | 10 | 1.0 | 8 | The baseline the stage table above is written against. |
| Bulwark | `src/Systems/enemies/EnemyBulwark.tscn` | 30 | 0.4 | 8 | A slow wall: three times the grunt's health at a third of its speed. |
| Gunner | `src/Systems/enemies/EnemyGunner.tscn` | 7 | 0.9 | 0 | Ranged: it holds a firing distance and shoots `GunnerPistol` (same damage as the `Pistol`, longer range, slower projectile), which the player can dodge, so it is weaker and slower than the grunt at touch range. |
| Slimeling | `src/Systems/enemies/EnemySlimeling.tscn` | 6 | 0.7 | 8 | Splits: it dies into three children at `split_scale` 0.6, each with half the parent's scaled health, the parent's speed, scaled damage and collider, so its real TTK is the parent plus three minis. Weaker than the grunt up front to pay for the bodies it leaves behind. |
| Lancer | `src/Systems/enemies/EnemyLancer.tscn` | 8 | 0.9 | 8 | Charges: it walks in, telegraphs, then drives along a locked direction at `charge_speed_scale` 2.8. Frailer than the grunt, because the charge is what makes contact. |
| Toadstinker | `src/Systems/enemies/EnemyToadstinker.tscn` | 15 | 1.1 | 0 | Detonates on death inside 0.7 m for 3 × its `item_damage` (15 at the default 5) before the roster-wide enemy softening. It arms no contact weapon; the threat is where it dies. Frailer and a little faster than the grunt. |
| Blink | `src/Systems/enemies/EnemyBlink.tscn` | 8 | 1.0 | 8 | Teleports into a 220 px ring around the player every 3 s. It still hurts on touch, so the repositioning is the whole row. |
| Shieldbearer | `src/Systems/enemies/EnemyShieldbearer.tscn` | 14 | 0.8 | 8 | 9 armor on every side (about half damage). Tougher and slower than the grunt. |
| Swarmer | `src/Systems/enemies/EnemySwarmer.tscn` | 8 | 1.0 | 4.8 | 0.6 damage, 0.55 drawn scale, and the Swarmer row spawns 12 at a time (`pack_size`). The pack is the threat, so its per-body budget is deliberately the lowest. |
| Egg Layer | `src/Systems/enemies/EnemyEggLayer.tscn` | 12 | 0.9 | 0 | Drops an egg every 5 s (max 3 alive). The pressure is the hatchlings it leaves, not contact. |
| Hatchling | `src/Systems/enemies/EnemyHatchling.tscn` | 20 | 0.9 (charge x2.5) | 24 | Hatches from an egg after 6 s. High health and damage, charge dodge threat. |
| Territorial Giant | `src/Systems/enemies/EnemyTerritorialGiant.tscn` | 40 | 1.0 (0.3 calm) | 32 | Avoidable by design: calm outside a 350 px ring, chases at player speed inside it, and leaves at wave end. Killing it is optional and pays normally. |

**The rule a new type has to keep.** A type is a *shape* of threat, not a bigger number, so it has to differ from the basic enemy in what it asks of the player:

- Its **time to kill** may be longer, but only if the player has a way to avoid the fight. The Bulwark's health triples its TTK, and its speed drops to a third, so the answer is to walk around it rather than to out-shoot it. A type that is both slower to kill *and* faster than the player is a stat check, not a shape.
- Its **threat** may not be a damage number the basic enemy also has. The Bulwark carries the same Thorns the grunt does, so its danger is the wall it is, not the damage it does.
- Its **cost to the player** is judged at the stage it appears in, like a weapon (§4.6): a type that appears at stage 1 has to fit the stage-1 TTK band, and one that appears later has the later band's power to match.

The numbers themselves are not pinned by tests — `test/Systems/test_enemy_variant_loadouts.gd` compares one enemy against another, so a balance pass does not have to touch a test.

A weapon is balanced when, at the stage it is *found* in, its time-to-kill on a basic enemy lands in a band:

| Stage found in | Target TTK on a basic enemy | `WB_solo` needed at baseline |
|---|---|---|
| 1 | 1.5 – 3.0 s | 3.5 – 7.0 |
| 2 | 1.5 – 3.0 s | 4 – 8 |
| 3 | 1.5 – 3.0 s | 5 – 9 |

A T1 weapon (`WB_solo` 7.5-9.0) found at stage 3 is a dead pickup — that is the intent, and the two tables are how you tell the difference between a weapon that is under-budgeted and one that has simply outstaged its tier.

### 4.7 Worked example — designing "a slow heavy rifle"

1. **Archetype**: snipe. `base_attack_speed = 0.5`, single hit, Σ = 100%.
2. **Target**: `WB_solo = 10.0`, which lands in the T2 band (10.0-11.5). Uptime 0.95 (§4.3) → inflate `WB_raw` by ×1.05 → `WB_raw = 10.5`.
3. **Split**: `base_damage = WB_raw / base_attack_speed = 10.5 / 0.5 = 21.0`. That is the whole weapon: `base_damage 21.0`, `base_attack_speed 0.5`.
4. **No riders.** A rifle that is slow *and* carries poison is the §4.5 trap: `duration 3.0` makes the poison +300% of whatever the rifle does, and at 0.5 hits/s the stacks arrive so slowly that the tooltip promises something the fight never delivers.
5. **Validate** (§4.6). Stage 2 enemy, HP 30 → TTK 3.0 s, top of the 1.5-3.0 s band. Stage 3 enemy, HP 50 → TTK 5.0 s, over the band. So the weapon wants to appear **early-to-mid stage 2**, once the character has enough damage to keep up — which is exactly what a T2 should do.
6. **Anti-snowball** (§4.4). A fresh character's `WB_solo` is 7.0, so `10.0 ≤ 1.25 × max(7.0, 7.0) = 8.75`? **No.** The rifle is correctly *unbuyable on turn 1*. It unlocks once roughly two damage items have pushed the character to ~8.0. The rule decided this weapon's availability window without anyone noticing it by feel.

For contrast, this is what the code produces by accident: leaving `base_damage` at the `BaseWeapon` default (5.0) and `base_attack_speed` at 1.0 gives `WB_raw 5.0` and `WB_solo 4.75` — **-32% against the starting Fist**, permanently unbuyable. That is why four of the five existing weapons never set `base_damage` at all.

### 4.8 New-weapon checklist **[PROPOSED]**

```
[ ] Archetype chosen (§4.2) and base_attack_speed within [0.25, 3.0]
[ ] Sum of per-hit damage fractions <= 100% (pellets / beam ticks)
[ ] WB_raw = base_damage x base_attack_speed, and WB_solo after the §4.3 uptime multiplier
[ ] WB_solo sits inside exactly one tier band (§2.2)
[ ] Tier step from the tier below is <= 1.6x
[ ] Every declared rider <= 25% of WB_solo (§4.5)
[ ] Any rider with a `duration` budgeted as duration x multiplier <= 0.25 (§4.5)
[ ] TTK against the §4.6 stage table is 1.5-3.0s
[ ] Anti-snowball (§4.4) holds against the T0 starting weapon
[ ] target_selector is the .tres you meant (the `aim/` file names describe their scripts; check the `script` line, not `script_class`, which Godot can leave stale)
[ ] sprite is set - a missing sprite means no WeaponVisual node is created (weapon_holder.gd:71)
[ ] A gdUnit4 test asserts WB_solo from the .tres (see below)
```

The last one is not optional. WB is two multiplications plus an uptime constant, and it is exactly the kind of number that silently drifts when someone edits a `.tres`:

```gdscript
# TODO: test/Systems/weapon/test_weapon_power_budget.gd  - NOT WRITTEN YET
const UPTIME := { "MeleeWeapon": 0.70, "ContactWeapon": 0.90, "ProjectileWeapon": 0.95, "AreaWeapon": 0.85 }

func test_every_weapon_solo_dps_is_in_a_tier_band() -> void:
    for weapon in load_all_weapon_tres():
        var uptime: float = UPTIME.get(weapon.get_script().get_global_name(), 0.85)
        var wb := weapon.base_damage * weapon.base_attack_speed * uptime
        assert_between(wb, TIER_MIN[weapon.tier], TIER_MAX[weapon.tier])
```

The test needs `tier` on `BaseWeapon` (see `balance_audit.md`), and the range bands have to be derived from `weapon_range` rather than the script class, or a new archetype silently gets the wrong uptime.

---

## 5. Characters

**[CURRENT]** `CharacterData.base_stats` **overwrites** `DEFAULT_STATS` entries (it is assigned into `Stats.stats` directly), so a character's power is its `base_stats` plus its `modifiers`. `WB_raw` scales the *starting weapon's* own `base_damage` (`Σ = base_damage × pellet_count` for a pellet weapon) by the character's `damage` and `attack_speed`; `WB_solo` applies the §4.3 uptime.

| Character | `base_stats` | `modifiers` | Starting weapon | `WB_raw` | `WB_solo` |
|---|---|---|---|---|---|
| Multitasker (default) | `health 20` | — | Fist | 10.0 | **7.0** |
| Brawler | `attack_speed 1.05`, `damage 1.2`, `health 20`, `movement_speed 0.9`, `armor 4` | — | Fist | 12.6 | **8.8** |
| Ranger | `attack_speed 1.0`, `damage 0.85`, `health 20`, `movement_speed 1.25` | — | Pistol (starts with the Spread item) | 7.8 | **6.6** |
| Soldier | `attack_speed 0.85`, `damage 0.85`, `health 20`, `movement_speed 0.9`, `armor 5` | — | Shotgun (`Σ 17.5`) | 10.1 | **8.6** |
| Wildling | `attack_speed 1.15`, `damage 1.05`, `health 20`, `movement_speed 1.1` | `WildlingRegenModifier` (0.25 HP / 0.5 s) | Thorns (contact) | 9.7 | **8.7** |
| Tycoon | `damage 0.9`, `health 20`, `stock_investment 5`, `coin_gain −0.25` | `CreditLineModifier` | SMG (`2.0 × 5`) | 9.0 | **7.7** |
| Miner | `attack_speed 0.7`, `movement_speed 1.05` (default `health` and `damage`) | `MinerMineModifier` | Shotgun (`Σ 17.5`), fired through mines at ×1.5 | 9.8 | **8.3** |

The seven characters in this table live in `src/Assets/character/<id>/<Id>.tres`; `docs/systems/characters.md` is the format reference. The Artificer (item damage only) is not in this table yet: its budget is measured on item damage alone, and its design gates are still open (`docs/plans/modifier-ideas.md` §20). Five attack archetypes are represented: melee arc (Multitasker, Brawler), ranged single shot (Ranger), rapid fire (Tycoon), pellet cone (Soldier), contact (Wildling) and mines (Miner). The Miner's ×1.5 mine damage is outside `WB_solo`: it pays for shots flying in random directions and only firing when an enemy walks over a mine.

**Character balance is judged by playtesting, not by a number band.** The `WB_solo` and EHP columns above describe a kit's raw strength only. They cannot see what makes a character play differently: the Miner's mine disables all of his weapons while it is active, and the Soldier's slower movement means enemies hit him more often, which EHP does not count. The former `WB_solo` ±30% and EHP ±60% bands were removed for that reason, and no test enforces them any more. `test/Systems/characters/test_character_power_budget.gd` checks only that every character starts armed and that no two kits are identical.

Character `health` is capped at **20**; the default is 10 (the Miner keeps it). EHP spread, for reference:

| Character | `health` | `armor` | Mitigation | `EHP` | vs reference |
|---|---|---|---|---|---|
| Miner | 10 | 0 | 1.00 | **10** | 0.50× |
| Ranger | 20 | 0 | 1.00 | **20** | 1.00× |
| Tycoon | 20 | 0 | 1.00 | **20** | 1.00× |
| Wildling | 20 | 0 | 1.00 | **20** | 1.00× |
| Multitasker | 20 | 0 | 1.00 | **20** | 1.00× |
| Brawler | 20 | 4 | 0.714 | **28** | 1.40× |
| Soldier | 20 | 5 | 0.667 | **30** | 1.50× |

- **A character's own regen is outside the EHP table.** EHP counts armor, which reduces each hit; a regen tick recovers health over time, so folding it in would need a damage-rate model the table deliberately does not have. The Wildling's `0.25 HP / 0.5 s` (half the shop regen's rate) is therefore an unmeasured sustain add-on on top of its listed `EHP 20` — set it low, and prefer the archetype it reinforces (the Wildling trades hits taken for speed and contact damage) over raw throughput.
- **A character that starts with no weapon is a design error until it has one.** All seven now start armed.
- **Ranger's Spread is a deliberate clear-power exception.** `SpreadModifier` is +200% clear `WB` (audit row 1) and is kept as-is by design; Ranger is a glass cannon whose solo `WB_solo` (6.6) sits below the Multitasker's 7.0 while its pack damage is far above. The `WB_solo` column measures the weapon only, not the item.
- Each character owns a distinct kit: no two share the same `base_stats` + weapon + item signature (asserted by `test_characters_have_distinct_kits`).

---

## 6. Modifiers — design rules

An effect item (price 3) and a weapon's built-in `modifiers` dict both end up as `BaseModifier` nodes under the holder. Same rules.

### 6.1 The three scaling models, and their cost

Every modifier scales with `_active_stacks()`, which is `max(1, stacks.count(true))` (`base_modifier.gd:99-100`). Three models are in use:

| Model | Shape | Cost of the Nth copy |
|---|---|---|
| **Linear in stacks** | `X × stacks` | full `X` — compounds forever, no natural stop |
| **Diminishing** | `X + S × (stacks - 1)` | constant `S`, first copy at full power — **the default, and the correct one** |
| **Multiplier on other items** | `other_item.flat × M × stacks` | exponential across every item bought after it — **banned**, see below |

The `_active_stacks()` floor at 1 means a modifier whose condition is currently false still runs at one stack of power. Conditions are therefore free damage when inactive, and any modifier with a condition must be budgeted at the condition *satisfied*.

**The banned model.** `StatMultiplierModifier` (`stat_multiplier_modifier.gd:8,28`) is `multiplier 2.0` per stack, applied to `item.modifiers[target]["flat"]` on every `on_item_added`. Two copies make every subsequently-bought damage item **+4×**. There is no cap, no ordering rule that is visible to the player, and it compounds with itself. It also has **no `.tscn`**, so it is currently unreachable in normal play — which is the only reason the game is playable at all. Keep it script-only or delete it; do not give it a scene.

### 6.2 Effect-item budget by class

Price 3, hard cap **+15% WB / +15% EHP**. Measured against the §1.1 reference frame:

| Class | Budget per item | Cap on total | Notes |
|---|---|---|---|
| Extra hit / projectile at full damage | **+25%** | 1 such item | 4 at full damage is a new weapon |
| Extra hit at reduced damage | ≤ +10% each | ≤ +30% | Pellets, shuriken ticks, beam segments |
| Extra **target** (pierce, chain, bounce) | **+25%** per extra target | ≤ 2 extra targets | +100% at 4 targets — a weapon, not an item |
| On-hit rider (poison, bomb, explosion) | **+20%** | ≤ 2 riders | Budget as `duration × multiplier` (§4.5) |
| Reactive rider (reflect, rocket) | **+10%** | 1 | Triggers on *taking* damage — scales with enemy DPS, not yours |
| Defensive (shield, heal-on-event) | **+10% EHP** | see §3.1 caps | `EmergencyHeal` alone is +75% max HP |

Two notes from the current catalog:

- **`Spread` is the clearest violation**: `spread_modifier.gd:24-33` stages `range(active_count)` and spawns **two** extra projectiles per iteration, so one stack makes the weapon fire **3× as many projectiles — +200% WB** for a price-3 item. One stack should be one extra projectile (+50% at most, and that is already the whole budget).
- **`Lightning Chain Projectile` is the same problem in target space**: `lightning_chain_projectile_modifier.gd:94` sets `max_bounces * active`, and each lightning chain projectile deals `max(base_amount, final_amount)` — full damage. Three bounces = **+300% WB** against a pack.

### 6.3 Modifiers that read the wrong stat

`item_damage` is a **standalone stat** defaulting to 5.0 (`stats.gd:33`). It is not the weapon's `base_damage`. Two modifiers derive their damage from it:

- `spinning_shurikens_modifier.gd:68` — 2 shurikens × 50% of 5.0 = 5.0 damage, independent of your weapon
- `reflect_projectiles_modifier.gd:31` — `item_damage` stat × multiplier, per incoming hit

On a Pistol (`WB_raw 4.0`), Spinning Shurikens is **+125% WB_raw**. On a rifle with `base_damage 28.0` it is +18%. **Any modifier that derives damage from a stat instead of the weapon's damage context is a balance hazard**, because its value is inversely proportional to your build — it gets *stronger* as your weapon gets worse. Either read the weapon's `current_damage` (as `Lightning Chain Projectile` does at `lightning_chain_projectile_modifier.gd:41`, which carries the already-multiplied hit through in `damage_ctx`) or flag the modifier as build-dependent and budget it against the T0 baseline only.

### 6.4 New-modifier checklist **[PROPOSED]**

```
[ ] Scales via X + S*(stacks-1), not X*stacks, unless X is tiny
[ ] Measured delta measured on BOTH axes at the reference frame, both under +15%
[ ] If it derives damage from a stat, checked against both a 4.0 WB_raw and a 28.0 WB_raw weapon
[ ] If it fires per hit, its duration-based power is budgeted as duration x multiplier <= 0.25 (§4.5)
[ ] effect_kind = COST only if it is a genuine continuous downside
[ ] get_tooltip_stats() states the real number, not the base
[ ] gdUnit4 test for the power delta at 1 stack and at 3 stacks
```

---

## 7. Where the current game breaks these rules

Not here. See **`docs/systems/balance_audit.md`** — the measured violations, a fix order, and the assumptions these numbers rest on.

That separation is the point of the split. This file answers "what may a new weapon give?" and changes only when a design decision changes. The audit answers "what does the game give today?" and changes every time someone edits a `.tres`. Keeping them in one file meant every balance edit had to touch the rulebook, which is exactly the pressure that stops anyone writing the rulebook down.
