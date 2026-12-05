# Plan: weapon identity — reasons to commit to one weapon or type

Status: **parts 1, 2, 3 and 5 are built** (described in `docs/systems/weapons.md`); part 6 is not. Five parts, each shippable on its own. Every number below is a *starting proposal* that goes into `game_config.json` (AGENTS.md "No hardcoded tunables") and is budgeted against `docs/systems/balance.md`. None of them belong in a script or a UI string.

## The problem

Every weapon scales the same way today:
- `BaseWeapon.damage_with()` is `(rarity_damage() + flat_weapon_damage) × damage` for every weapon. No item, stat or character favours one weapon over another, except that flat damage quietly favours the fastest weapons (part 2).
- Rarity only multiplies `base_damage` (`RARITY_DAMAGE_MULTIPLIERS`, ×1 → ×2.5). A legendary Pistol is a common Pistol with a bigger number.
- The shop rolls weapons uniformly (`ItemFactory.get_random_weapon()` is `pick_random()`), so two copies of the same name and rarity, the thing combining needs, is luck.

So six different weapons scale exactly as well as six copies of one. The player has no reason to build around a weapon or a type.

## The goal

The player should be able to answer "why am I buying this weapon?" with something other than "its number is bigger". Each part below gives a different answer:

| Part | The player's reason |
|---|---|
| 1. Classes with set bonuses | "Two more Firearms and my shots ricochet." |
| 2. Each weapon scales from its damage type | "I stacked melee damage, and my Fist gets all of it while my SMG would get a third." |
| 3. Rarity unlocks behaviour | "One more Pistol and it pierces." |
| 5. Shop favours what you hold | "Committing pays: the shop keeps offering my weapons." |
| 6. Class items and character affinity | "This item is weak in general but perfect for my build." |

(Part 4, a bonus for holding duplicate copies instead of combining them, was considered and rejected.)

---

## 1. Weapon classes with set bonuses

### Classes

Each weapon carries one or two class tags. The more weapons of a class the player holds, the bigger that class's bonus. Every class has at least two members, so no set is a single weapon held six times. A weapon with two tags (Pistol) lets builds overlap instead of locking the player into one rigid set.

| Class | Members | Identity |
|---|---|---|
| **Firearm** | Pistol, SMG, Shotgun | Projectiles that travel further and pass through more. |
| **Precision** | Pistol, Fist | Few big hits, built around crits. |
| **Spray** | SMG, Shotgun | Volume of fire, many small hits. |
| **Brawl** | Fist, Thorns | Up close, sustain and control. |
| **Ward** | Thorns, DeathAura | Damage around you without aiming; poison. |

| Weapon | Tags |
|---|---|
| Pistol | Firearm, Precision |
| SMG | Firearm, Spray |
| Shotgun | Firearm, Spray |
| Fist | Precision, Brawl |
| Thorns | Brawl, Ward |
| DeathAura | Ward |

Rules:
- The tags are an exported `classes: Array[String]` on `BaseWeapon`, set in each weapon `.tres`. A new weapon joins the class that has the fewest members.
- **Every equipped weapon counts once per tag.** Two Pistols count 2 toward Firearm and 2 toward Precision. Rarity does not change the count.
- Thresholds are **2 / 4 / 6** (the player holds 6 at most, `WeaponHolder.max_weapons`). A tier's bonus adds to the tiers below it.
- Player only. Enemy holders (the boss carries up to ten weapons) get no set bonuses.

### Bonuses

Each tier gives a *behaviour or a number the player can act on*, not just "+damage". Most rows reuse an effect that already exists.

| Class | 2 held | 4 held | 6 held |
|---|---|---|---|
| Firearm | +1 pierce on Firearm shots | Firearm shots bounce once (the `BounceProjectile` effect) | Every Nth Firearm attack fires twice |
| Precision | +X% crit chance on Precision weapons | +X crit multiplier on Precision weapons | A Precision crit explodes for X% of its damage (`explosive_shot`) |
| Spray | +X% attack speed on Spray weapons | −X% spread on Spray weapons | Spray hits shred X armor for Y s (the `MinusArmorOnHitDebuff` effect) |
| Brawl | +X life leech on Brawl hits | Brawl hits knock back X m/s (`knockback`) | Brawl hits stun for X s (**new** effect) |
| Ward | +X% area size | Ward hits poison: X% chance, Y s (`poison`) | +X max poison stacks on Ward poison |

### How it is built

- **Scoping.** A bonus must only help weapons of its class, or a mixed build gets it for free. Two mechanisms, both already used in the code:
  - *Effects* (bounce, knockback, poison, explosion) are bound modifiers, the same way `WeaponBuiltinEffects.attach_for_weapon` binds a weapon's built-in effects: the modifier reacts only to events whose weapon carries the class tag.
  - *Numbers* (crit, attack speed, pierce, damage) need a per-class stat. Add `<class>_damage`, `<class>_attack_speed` etc. only as each bonus needs one, and read them in the weapon's `*_with()` getters over the weapon's tags. Part 6 uses the same stats, so this is built once.
- **Recounting.** `WeaponHolder` recounts the classes in `add_weapon`, `remove_weapon` and `combine`, and attaches or detaches each tier's modifier when a count crosses a threshold.
- **Config.** One section, e.g. `weapon_classes`: `{"thresholds": [2, 4, 6], "firearm": {"pierce": 1, "bounces": 1, "double_shot_every": 5}, ...}`. Documented in `docs/systems/game_config.md`.

### UI

- The weapon card (`ItemTooltip.weapon_card_rows`) gets a class row: `Firearm 3/4 · Precision 1/2`, the count toward the *next* threshold, so the player sees how close a set is before buying.
- The character menu and the shop list the active set bonuses with their numbers filled in from config ("Firearm (4): +1 pierce, shots bounce once"), and greyed-out next tiers.

### Balance

A full six-weapon commitment is a real power spike, so it is budgeted like one (`balance.md` §2.2): **all three tiers together ≤ one weapon tier step (×1.6)** for the class's weapons. As a guide: tier 2 ≈ +10%, tier 4 ≈ +15% more, tier 6 ≈ +25% more. A new row in `balance.md` should hold that rule once the first class ships.

### Tests

- Holding 1 Firearm gives no bonus, holding 2 gives the tier-2 bonus, and selling one removes it again.
- The bonus reaches a Firearm and not a Fist held at the same time.
- A two-tag weapon counts toward both classes.
- An enemy holder with the same weapons gets nothing.

---

## 2. Each weapon scales from its damage type, at its own ratio

### The problem with `flat_weapon_damage`

`flat_weapon_damage` adds the same amount to every hit of every weapon. A fast or multi-hit weapon gets far more from it than a slow one: +5 more than triples an SMG (2 damage, 5 hits/s, +25 damage per second), adds about 43% to a Pistol (11.5 damage, 0.9 hits/s), lands on every Shotgun pellet, and makes DeathAura (1 damage, every enemy in its area) six times stronger. So the one flat stat in the game already picks the best weapon for the player, and it is always the same one.

### Mechanic

`flat_weapon_damage` is **removed** and replaced by three flat **damage-type stats**, one per way a weapon delivers damage:

| Stat | Weapons |
|---|---|
| `ranged_damage` | Pistol, SMG, Shotgun |
| `melee_damage` | Fist, Thorns |
| `area_damage` | DeathAura |

Each weapon adds a share of the stats it scales from:

`damage_with = (rarity_damage() + Σ ratio × stat) × damage`

- **Flat, with a per-weapon ratio.** The ratio is what gives a weapon identity: it sets how much one point of the stat is worth *to this weapon*. A percent type stat ("+10% melee damage") would only be a narrower `damage` multiplier, and the weapon with the highest base would stay best in every build.
- **Percent stays where it is:** the global `damage` multiplier, and the per-class percent stats of parts 1 and 6 (Gun Oil's "+X% Firearm damage"). Flat says *what a weapon scales from*, percent says *how much the build multiplies it*.
- **Type is a separate axis from class.** Classes (part 1) decide set bonuses and percent bonuses; the damage type decides which flat stat a weapon reads. There is no `firearm_damage` flat stat, so a two-tag weapon never counts one bonus twice.
- All three stats default to 0, so an unbuilt character gets nothing from scaling and the base weapon numbers in the tier tables stay valid.

### Ratios

The ratio is weapon data, like `base_damage`. As a rule of thumb it goes **down as hit volume goes up** (hits per second × targets per hit), so one point of a stat is worth roughly the same damage per second to every weapon. Starting proposal:

| Weapon | Scales from | Ratio | Why |
|---|---|---|---|
| Pistol | `ranged_damage` | 100% | Few hits, so each point counts in full. |
| SMG | `ranged_damage` | 35% | Five hits a second. |
| Shotgun | `ranged_damage` | 40% per pellet | Several pellets per shot. |
| Fist | `melee_damage` | 100% | One target per swing. |
| Thorns | `melee_damage` 50% + `armor` 50% | | The one defensive hook kept: armor turns into return damage. |
| DeathAura | `area_damage` | 25% | Hits every enemy in its area. |

A weapon may deliberately break the rule of thumb to get a different curve: high base damage and a low ratio (strong early, falls off), or low base damage and a high ratio (weak until built for). Whether the ratio should also rise with rarity is part of open question 1.

### Data

- One exported field on `BaseWeapon`, set per `.tres`: `scaling: Dictionary`, stat name → ratio, e.g. `{"ranged_damage": 0.35}`. Most weapons list one entry; Thorns lists two. The ratio is rebalanced in the `.tres` (`balance.md` treats the `.tres` as data).
- An empty `scaling` means no flat bonus, so the boss weapons are unaffected. Every enemy has `flat_weapon_damage` at 0 today, so removing it changes no enemy.
- `ranged_damage`, `melee_damage` and `area_damage` go into `Stats` with default 0, each with a stat icon and an `ItemTooltip` stat hint. `flat_weapon_damage` is deleted from `stats.gd`, `BaseWeapon.damage_with()`, the stat hints, the enemy `.tscn` stat dictionaries, `test/scenarios/scenario_setup.gd`, and the docs that describe it (`weapons.md`, `item_factory.md`, `balance.md`, `balance_audit.md`, `modifier-ideas.md`).
- A non-damage stat in `scaling` (Thorns' `armor`) reads how far the stat sits above its default (`stat − Stats.default_stat(stat)`), so a character with no armor gets nothing from it.

### UI

The weapon card names the scaling after the damage numbers on its `Damage` row, filled in from the resource: `Damage: 5 (5.5) (+50% Melee Damage +50% Armor)`. It is shown even before the player owns the stat, so it tells the player what to buy next.

### Tests

- Damage rises by `ratio × stat` when the scaling stat rises, and doubling the ratio doubles the gain (derived from the resource, no pinned numbers).
- A weapon that does not scale from a stat ignores a change to it (a Fist ignores `ranged_damage`).
- Two scaling entries add up (Thorns gains from both `melee_damage` and `armor`).
- The Artificer still deals 0 (`weapons_deal_no_damage` wins over scaling).
- `test/Systems/weapon/test_weapon_initial_damage.gd` and `test/ui/test_weapon_tooltip_final_stats.gd` move from `flat_weapon_damage` to the type stats.

---

## 3. Rarity unlocks new behaviour, not just damage

### Mechanic

Each weapon gains **one trait at rare and one at legendary**. Common, uncommon and epic are damage-only steps: the first two combines are the damage climb, the rare combine unlocks the identity hook, and the legendary combine is the payoff. The damage multiplier stays for now (open question 1).

| Weapon | Rare (tier 3) | Legendary (tier 5) |
|---|---|---|
| Pistol | +1 pierce | Explosive shot: 20% of hit damage, 0.21 m |
| SMG | +1 pierce | Bullets bounce to 1 extra target (the `bounce` effect) |
| Shotgun | +1 pellet | Crits explode for 30% of the hit, 0.4 m (the `crit_explosion` effect) |
| Fist | +0.4 m/s knockback | Crits send a shockwave for 25% of the hit, 1 m (the `crit_explosion` effect) |
| Thorns | Contact hits poison: 50% chance, 3 s, 2 stacks | Contact hits shred 2 armor for 2 s (the `armor_shred` effect) |
| DeathAura | +2 max poison stacks | Poisoned enemies spread half their stacks to enemies within 1.5 m on death (`poison_spread`) |

`crit_explosion`, `bounce` and `armor_shred` already exist as weapon-bindable effects (they are used by the class tiers), so only the Shotgun pellet count and the DeathAura `poison_spread` need new plumbing. The pellet count is a numeric trait read by `ShotgunWeapon.pellet_count_with()`; `poison_spread` is a small `on_kill` modifier.

### Data

This rides on the existing built-in effect system (`BaseWeapon.modifiers`, `WeaponBuiltinEffects`):
- Add `rarity_modifiers: Array[Dictionary]` to `BaseWeapon`, one entry per rarity, in the same `{effect: config}` shape as `modifiers`.
- The effective effect set is `modifiers` with every `rarity_modifiers` entry up to the current rarity merged into it as a delta (numeric fields add). On `WeaponHolder.combine` the weapon detaches its bound effects and attaches the new set.
- Existing keys (`pierce`, `pellets`, `knockback`, `poison`, `explosive_shot`, `bounce`, `crit_explosion`, `armor_shred`) need no new modifier code. `poison_spread` is the one new modifier in the shipped set.
- Trait numbers live in the weapon `.tres`, like the current built-in `modifiers`.

### UI

- A companion `WeaponRarityBonuses` card sits beside a weapon tooltip or shop offer, under `WeaponSetBonuses` when both apply, and lists every declared trait with reached rarities green and locked ones muted: `Rare: +1 pierce`, `Legendary: explosive shot, 20% of hit damage`. It shares the `WeaponBonusPanel` shell with the set-bonus card.
- The shop's **Combine** button tooltip names the trait the combine unlocks (`WeaponBuiltinEffects.next_trait_line`).

### Tests

- Combining a Pistol to rare attaches its pierce, and selling it detaches it.
- Each rarity's traits stack on the ones below it.
- A trait stays bound to its weapon (a rare Pistol's pierce does not reach a common SMG), as the built-in effects already do.

---

## 5. Shop favours weapons you already hold

### Mechanic

Today a weapon offer is `pick_random()` over every weapon at an independently rolled rarity. Instead:

- **Weight by what is held.** Each weapon's weight is `1 + per_copy × copies held + per_class × held weapons sharing a class with it`. Holding a Pistol makes Pistols likely and SMGs and Fists somewhat likely.
- **Match rarity.** When the rolled weapon is one the player holds, there is an `X%` chance its rarity is set to the rarity of a held copy that can still combine. Otherwise it is rolled as now (`ItemFactory.roll_rarity`). This makes combining a plan instead of luck.
- **Respect restrictions.** Weapons the holder cannot accept (`WeaponHolder.accepts_kind`, the Miner's ranged-only rule) get weight 0.

### Data

- A `shop.weapon_offers` section: `{"chance": 0.10, "per_copy_weight": 2.0, "per_class_weight": 0.5, "match_rarity_chance": 0.5}`.
- `chance` replaces the `WEAPON_CHANCE` constant in `src/Scenes/menu/shop_menu.gd`, which breaks the no-hardcoded-tunables rule today.
- The weighting lives in `ItemFactory.get_random_weapon()`, which gets the holder passed in. The shop already has it.

### Tests

These use a seeded `factory.rng`:
- Over many rolls a held weapon is offered more often than an unheld one, and an unheld weapon still appears.
- With `match_rarity_chance` at 1, a held weapon's offer always matches a combinable copy's rarity.
- A Miner is never offered a melee weapon.

---

## 6. Smaller supporting pieces

### Class items

Items that only help one class, so a weak-looking item is perfect for the right build:
- One stat item per class over the per-class stats from part 1, e.g. **Gun Oil**: `+X% Firearm damage`, **Whetstone**: `+X% Brawl damage`.
- They fit the item budget (`balance.md`: one item ≤ +15%), because they help only a part of the loadout. A full-class build gets the whole +15%, a mixed build less.
- `ItemFactory` should weight a class item up when the player holds that class, the same way part 5 weights weapons (`per_class_weight`, same config).

### Character affinity

Each character gets a class lean through `CharacterData.modifiers`, as a per-class stat:

| Character | Affinity |
|---|---|
| Soldier | +X% Firearm damage |
| Ranger | +X% Precision crit chance |
| Brawler | +X% Brawl damage |
| Wildling | +X% Ward and Brawl damage |
| Tycoon | +X% Spray attack speed |
| Miner | +X% Firearm damage (ranged only already) |
| Multitasker | **+X% damage per distinct class held**: the deliberate opposite, a reason to spread out |
| Artificer | None. Weapon damage is 0 for him, so class items and weapon rarity are dead offers. The shop should filter them for him (the open gate in `docs/plans/modifier-ideas.md` §20) |

The character card shows the affinity with its number. The power stays inside the character budget (`balance.md` §5).

---

## Open questions

1. **Rarity multiplier.** Once traits exist, should `RARITY_DAMAGE_MULTIPLIERS` top out lower than ×2.5 (e.g. ×1.8), so legendary power is half number and half trait?
2. **Does Multitasker's spread-out bonus undercut the whole goal?** It is meant as the one character for whom spreading out is the build. If it outperforms committed builds, it should shrink.
3. **Is 2 / 4 / 6 right?** With six slots and two-tag weapons a tier 6 is reachable. If it feels too easy, the top tier could need 6 of a class *and* at least one epic.
4. ~~Should scaling be shown before the player owns the stat?~~ Decided: always shown, even at +0 (part 2, UI).

## Build order

1. **Part 5 (shop weighting).** Small, one function and one config section, and it makes parts 1 and 3 reachable in play.
2. **Part 1 (classes and set bonuses)** with the per-class stats it needs.
3. **Part 6 (class items, affinity).** Reuses part 1's per-class stats, mostly `.tres` data.
4. **Part 3 (rarity traits).** Start with traits on existing effect keys only, then add the **new** ones one by one.
5. **Part 2 (damage-type scaling).** It removes `flat_weapon_damage`, touches every weapon's damage and the tier tables in `balance.md`, so it goes last, after the roster grows.

Each step updates `docs/systems/weapons.md` (and `docs/systems/game_config.md` for its config) in the same change.
