# Plan: modifier ideas — intersections and tradeoffs

Status: **ideas only, nothing decided.** A pool to pick from, not a backlog. Each idea is a `BaseModifier` in `src/Systems/Items/modifiers/` once picked, with its numbers in `game_config.json` (AGENTS.md "No hardcoded tunables") and a budget check against `docs/systems/balance.md` (one item ≤ +15% offense or survivability).

The goal of the set: modifiers that make the player **ask a question** instead of reading a bigger number. Each one either links two systems that do not talk today (money ↔ stats, movement ↔ damage, shop ↔ combat), or gives power with a cost the player can steer around.

How to read the tables:
- **Twist** — the intersection or the tradeoff, i.e. why it is interesting and not just "+X%".
- **Hooks** — what it listens to. Plain names are events that exist today (`docs/systems/event_manager.md`), conditions are in `src/Systems/stats/stats.gd`. **New:** marks something that would have to be added.
- **Size** — S: a listener plus a published stat, like the existing economy modifiers. M: needs a new event, condition, timer or small VFX. L: needs a new system or touches the shop / spawner.

---

## 1. Money → stats (cash-out modifiers)

Gilded Edge (`damage` per coin held) and Market Rally (`attack_speed` per stock) already exist through `src/Systems/Items/modifiers/economy_scaling_modifier.gd`. These widen that family, mostly with the same script and a different source or target.

| # | Name | Mechanic | Twist | Hooks | Size |
|---|---|---|---|---|---|
| 1.1 | **Slot Machine** | Every `reroll_interval` s, a random stat (from a configured list) gets `+X%` per 10 coins held, capped. The rolled stat shows in the buff bar. | The user's example. You know *how much* you get (coins), not *what*. Holding money for it fights spending money in the shop. | timer, `on_money_changed` | S |
| 1.2 | **Spend It To Prove It** | Each coin spent in the shop gives `+X` to a random stat for the **next stage only**. | Rewards spending, the exact opposite of Gilded Edge. Owning both makes every purchase a real decision. | `on_purchase`, `on_shop_enter` | S |
| 1.3 | **Heavy Pockets** | `+armor` per coin held, `−movement_speed` per coin held. | Rich and slow. Good for builds that stand still (see `standing_still` items), bad for kiting. | `on_money_changed` | S |
| 1.4 | **Poverty Fury** | `+damage %` that grows the **less** money you hold, max at 0 coins. | Turns "I spent everything" into a feature. Directly opposed to Interest and Gilded Edge — pick a side. | `on_money_changed` | S |
| 1.5 | **Coin Burner** | Each attack has a chance to spend 1 coin; that attack deals `+X%` damage and always crits. Does nothing at 0 coins. | Damage that costs money every second. The player tunes it by how much they keep. Pairs with `coin_gain`. | `on_attack`, `before_deal_damage` | M |
| 1.6 | **Blue Chip** | `+max health` equal to `floor(stock_investment × X)`. | Stock becomes survivability, Market Rally becomes offense — the stock build picks which one to cash out into. | `on_stat_changes` | S |
| 1.7 | **Hedge Fund** | Gives `+X%` of whichever of `damage` / `armor` you have **less** of (relative to base). | Self-balancing. Strong on a lopsided build, weak on an even one — rewards specialising, then patches the hole. | `on_stat_changes` | S |

## 2. Combat → money (earn while fighting)

| # | Name | Mechanic | Twist | Hooks | Size |
|---|---|---|---|---|---|
| 2.1 | **Overkill Dividend** | Damage past an enemy's remaining HP on the killing blow becomes coins (`X` coins per `Y` overkill). | Big slow hits make money, fast small hits do not. Gives Shotgun-style builds an economy angle. | `on_kill` (reads `damage_context`) | S |
| 2.2 | **Untouchable Bonus** | At the end of a stage, pay `X` coins per `Y` seconds you went without taking damage. Resets on hit. | Playing well pays. Conflicts with Thorns / Death Aura builds that want to be hit. | `after_take_damage`, `on_shop_enter` | M |
| 2.3 | **Pickpocket** | Hitting an enemy has a chance to drop a coin that must be **picked up**. Uncollected coins vanish after `X` s. | Money now needs movement and risk; standing still and shooting earns nothing extra. | `on_hit`, **new:** coin pickup scene | M |
| 2.4 | **Hazard Pay** | `coin_gain +X%` while below 50% HP. | Encourages playing hurt, which fights every heal item you own. | `on_health_changed`, **new:** `low_health` condition | S |
| 2.5 | **Combo Meter** | Kills within `X` s of each other build a streak; the streak pays `streak²` coins at the end. Taking a hit breaks it. | Rewards aggression and AoE (more kills at once) over careful play. | `on_kill`, `after_take_damage` | M |

## 3. Movement and position

| # | Name | Mechanic | Twist | Hooks | Size |
|---|---|---|---|---|---|
| 3.1 | **Momentum** | `+damage %` scaling with how long you have been `moving`, reset when you stop. | The mirror of standing-still bonuses. Owning both makes the player switch rhythm. | `moving` condition, timer | S |
| 3.2 | **Turret Mode** | After `standing_still_seconds ≥ X`: `+attack_speed`, `+attack_range`; `−armor` while standing. | Big power, but enemies reach you. A decision every few seconds, not a passive. | `standing_still_seconds` | S |
| 3.3 | **Footwork** | Every `X` meters walked stores one charge; the next attack spends all charges for `+Y%` damage each. | Rewards running far between shots; useless for a fast-firing SMG, great for a slow one. | **new:** distance travelled tracker, `on_attack` | M |
| 3.4 | **Crowd Surfer** | While `surrounded`: `+armor` and `+area_size_multiplier`; otherwise `−X%` damage. | Wants to be in danger. Pairs with Death Aura and Thorns. | `surrounded` | S |
| 3.5 | **Lonely Hunter** | `+crit chance` when **no** enemy is within `X` m. | The opposite of Crowd Surfer. Rewards long `attack_range` and kiting. | target selector radius query | M |

## 4. Health as a resource

| # | Name | Mechanic | Twist | Hooks | Size |
|---|---|---|---|---|---|
| 4.1 | **Blood Price** | Each attack costs `X` HP and deals `+Y%` damage. Cannot kill you (stops at 1 HP). | Turns life leech and regen into offense. Without sustain it is a trap. | `on_attack`, `before_deal_damage` | S |
| 4.2 | **Glass Cannon** | `+damage %` per point of max HP **below** the character's base max HP (from selling health items or health curses). | Rewards selling health items. A shop decision, not a fight one. | `on_stat_changes` | S |
| 4.3 | **Overheal Shield** | Healing past max HP becomes `energy_shield`, up to a cap; the shield decays over time. | Makes heal items useful at full health, connects regen with Energy Shield. | `on_heal`, `on_shield_changed` | M |
| 4.4 | **Second Wind** | After surviving a hit that left you below 20%, gain `+movement_speed` and `+attack_speed` for `X` s. Cooldown. | Intersects with Insurance Policy and Emergency Heal: both create these moments on purpose. | `after_take_damage` | S |
| 4.5 | **Pain Into Profit** | Every `X` damage taken pays 1 coin. | Defense becomes economy. Bad with dodge-style play, good with armor stacking. | `after_take_damage` | S |

## 5. Item count, stacks and inventory shape

| # | Name | Mechanic | Twist | Hooks | Size |
|---|---|---|---|---|---|
| 5.1 | **Minimalist** | `+X%` all damage per empty item slot under a threshold (e.g. fewer than 8 items). | Makes "skip this item" a real choice. Fights every other item in the pool, including itself — the cheapest way to make the shop interesting. | `on_item_added`, `on_item_removed` | S |
| 5.2 | **Collector** | `+X` to a random stat for each **distinct** modifier you hold; duplicates do not count. | Pushes against stacking one effect. Opposite of the `X + S × (stacks − 1)` stacking reward. | `on_item_added`, `on_item_removed` | S |
| 5.3 | **Monoculture** | `+X%` damage per stack of your **most-stacked** modifier. | Rewards going all-in on one effect; anti-synergy with Collector. | `on_item_added` | S |
| 5.4 | **Hoarder** | Unsold pickups in inventory each give `+X` armor; selling one removes it. | Fights Fire Sale and `resale_value`: keep junk for defense or sell it for stock. | `on_item_added`, `on_sell` | S |
| 5.5 | **Weapon Polygamy** | `+X%` attack speed per **different** weapon type equipped, `−Y%` per duplicate. | Rewards a mixed loadout over six pistols. | `on_weapon_changes` | S |

## 6. Shop and risk

| # | Name | Mechanic | Twist | Hooks | Size |
|---|---|---|---|---|---|
| 6.1 | **Mystery Box** | One shop card each visit is face-down and half price. You only see it after buying. | Gambling as a shop mechanic, no combat effect at all. | `on_shop_enter`, **new:** hidden card in `src/Scenes/menu/shop_menu.gd` | L |
| 6.2 | **Double or Nothing** | At shop entry, 50%: double the coins earned this stage, 50%: lose them. Can be turned off by selling the item. | Pure variance. Interesting only because Insurance Policy and Interest care about held money. | `on_shop_enter` / `on_payday` | S |
| 6.3 | **Loyalty Card** | Buying the **same item type** twice in a row discounts the third by `X%`. | Pushes towards stacking; mixes with Monoculture. | `on_purchase` | M |
| 6.4 | **Reroll Rage** | Each reroll this shop gives `+X%` damage next stage, resets after. | Rerolls become an offense investment; Regular Customer's free rerolls feed it. | `on_reroll`, `on_shop_enter` | S |
| 6.5 | **Haggler's Curse** (`COST`) | Items are `X%` cheaper, rerolls cost `+Y` more. | A curse that is sometimes a gift, depending on whether you reroll a lot. | price hook in `src/Systems/Items/item_price_analyzer.gd` | M |

## 7. Time and stage rhythm

| # | Name | Mechanic | Twist | Hooks | Size |
|---|---|---|---|---|---|
| 7.1 | **Slow Starter** | `+damage %` that grows every second of the stage, from `−X%` at start to `+Y%` at the end. | Weak at the start of every wave, strong at the end. Bad against the boss if the fight is short. | timer, **new:** stage-start event or `on_shop_enter` reset | M |
| 7.2 | **Opening Bell** | The reverse: strong first `X` s of each stage, then a small penalty. | Rewards killing fast with burst; opposite of Slow Starter. | same as 7.1 | M |
| 7.3 | **Boss Hunter** | `+X%` damage to the boss, `−Y%` to everything else. | Clear pure tradeoff. More interesting after stage 3 when the player chooses final boss vs another stage. | `before_deal_damage` (needs an "is boss" flag on the target) | S |
| 7.4 | **Late Bloomer** | Gives nothing until stage 3, then a large bonus that scales with `current_stage`. | An investment that only pays on long runs, which `StageManager.current_stage` allows (no ceiling). Needs a cap. | `on_shop_enter` | S |

## 8. Enemy-side intersections

| # | Name | Mechanic | Twist | Hooks | Size |
|---|---|---|---|---|---|
| 8.1 | **Contagion** | When a poisoned enemy dies, its poison stacks jump to the nearest enemy. | Turns Poison from single-target into spread. Strong with `on_kill` effects. | `on_kill`, `src/Systems/Items/modifiers/poison_modifier.gd` | M |
| 8.2 | **Marked for Profit** | Bounty Mark's marked enemy also takes `+X%` damage from you, but marks appear twice as often on **tougher** enemies. | Links an economy modifier to combat targeting. | extends `src/Systems/Items/modifiers/bounty_mark_modifier.gd` | M |
| 8.3 | **Chain Reaction Tax** (`COST`) | Every explosion you cause also has a small chance to damage **you**. | A curse for explosion builds — exactly the builds strong enough to afford it. | explosion spawn | M |
| 8.4 | **Executioner's Fee** | Hits on enemies below `X%` HP kill instantly, but each execute costs 1 coin. | Damage and money trade directly. At 0 coins it silently stops — a reason to keep a reserve. | `before_deal_damage` | S |

## 9. Meta / rule-breakers (complicated, high payoff)

| # | Name | Mechanic | Twist | Hooks | Size |
|---|---|---|---|---|---|
| 9.1 | **Mirror Stat** | Your lowest non-economy stat (relative to base) copies `X%` of your highest. | Rewards imbalance in a way that patches itself; very hard to budget. | `on_stat_changes` | M |
| 9.2 | **Stat Swap** | Every stage, two random stats swap their percent bonuses. Shown in the shop. | Chaos item for experienced players; makes the shop a reaction to the swap. | `on_shop_enter` | L |
| 9.3 | **Transmute** | Selling a modifier converts its price into **permanent** flat stat points of a random kind. | Turns the inventory into a stat bank; synergy with Fire Sale and `resale_value`. | `on_sell` | M |
| 9.4 | **Echo** | Every `X`-th trigger of **any** other modifier fires it again. | Multiplies everything, so it must be weak per stack. Interacts with every other modifier — the hardest to balance in this list. | **new:** a generic "modifier triggered" event | L |
| 9.5 | **Contract** | At shop entry, offers a task ("kill 30 enemies without being hit", "finish the wave with ≥ 20 coins"). Success: big reward. Failure: a temporary curse. | A quest system in an item. Strong replay value, the most work in this list. | **new:** task tracker + UI | L |

---

# Part 2 — combat, weapons, projectiles, melee

Sections 1-9 lean on the economy. These are about how a weapon fires, flies and hits. The weapon kinds they target are the ones in `src/Systems/weapon/`: projectile (Pistol, SMG, Shotgun), melee (Fist), area (Death Aura), contact (Thorns) and laser. Existing projectile effects to not duplicate: bounce, chain, homing, spread, explosion, pierce (`projectile_pierce`), knockback, shurikens, reflect, bomb on hit.

Most of these listen on `on_attack` / `on_hit` / `before_deal_damage`, so the damage still goes through `Damage.deal` (`docs/systems/damage.md`); a listener that changes `final_amount` needs a `Damage.PHASE_*`.

## 10. Projectile behaviour

| # | Name | Mechanic | Twist | Hooks | Size |
|---|---|---|---|---|---|
| 10.1 | **Boomerang** | Projectiles stop at max range and fly back to you, hitting again on the way. Return hits deal `X%`. | Doubles hits for pierce builds, but shots are "in the air" longer, so fewer of them land at long range. Great with a slow, piercing Pistol. | `on_attack`, projectile behaviour node | M |
| 10.2 | **Ricochet Walls** | Projectiles bounce off the arena edge instead of vanishing. | Free value in a small arena, nothing when enemies are close. Intersects with Bounce (enemies) — walls *and* enemies. | projectile behaviour node | M |
| 10.3 | **Split on Kill** | A projectile that kills splits into 2 smaller ones (`X%` damage) flying sideways. | Rewards overkill-free one-shots; with Pierce, one bullet can cascade through a pack. Needs a split-depth cap. | `on_kill` (`damage_context.projectile`) | M |
| 10.4 | **Heavy Rounds** | `+X%` damage, `−Y%` `projectile_speed_multiplier`, and projectiles get bigger. | Slow bullets miss moving targets but hit more things in their path. Homing fixes the misses, so the two are a natural pair. | stat publish | S |
| 10.5 | **Velocity Damage** | Damage scales with `projectile_speed_multiplier`. | Turns a "utility" stat into offense. Opposite of Heavy Rounds, so the two split the speed stat into two builds. | `before_deal_damage` | S |
| 10.6 | **Distance Falloff / Sniper** | `+X%` damage per meter the projectile travelled; `−Y%` at point blank. | Wants long `attack_range` and kiting. Shotgun hates it (falloff is the Shotgun's identity), Pistol loves it. | `before_deal_damage` (spawn point on projectile) | M |
| 10.7 | **Gravity Well** | Every `X`-th projectile becomes a slow orb that pulls enemies toward it for `Y` s. | Crowd control that feeds Explosion and Death Aura by grouping enemies. | `on_attack` | L |
| 10.8 | **Last Bullet** | The final projectile of a burst (Shotgun pellet group, SMG burst) deals `+X%` and pierces everything. | Only matters for multi-shot weapons and Spread — an item that cares about *how* you fire. | `on_attack` | M |

## 11. Melee

| # | Name | Mechanic | Twist | Hooks | Size |
|---|---|---|---|---|---|
| 11.1 | **Wide Swing** | Melee swing arc `+X%` larger, `−Y%` attack speed. | More targets per swing vs. faster single-target. Matters against swarms, hurts against the boss. | `MeleeWeapon` segment size | S |
| 11.2 | **Sword Beam** | At full HP, each melee swing also fires a projectile along the swing. | Melee with a ranged option that disappears the moment you get hit — melee wants to be close, the beam wants you untouched. | `on_attack`, `on_health_changed` | M |
| 11.3 | **Parry** | A melee swing that hits an enemy projectile destroys it and grants `+X%` damage for the next swing. | Melee as defense. Depends on enemies that shoot, so value varies by stage. | melee hit detection vs projectiles | L |
| 11.4 | **Combo Finisher** | Every 3rd consecutive melee hit on the same target deals `+X%` and knocks back hard. | Rewards staying on one target; Knockback pushes it away and breaks the combo — a real conflict with an existing item. | `on_hit` (target tracking) | M |
| 11.5 | **Lunge** | Melee attacks dash you `X` m toward the target. | Faster engage, but drags you into crowds. Great with Crowd Surfer (3.4) and Thorns, deadly without armor. | `on_attack`, character movement | M |
| 11.6 | **Shockwave** | Melee hits release a short cone of damage behind the target (`X%`). | Turns single-target melee into line clear; pairs with Combo Finisher's knockback, which lines enemies up. | `on_hit` | M |
| 11.7 | **Bare Knuckles** | `+X%` melee damage per **empty** weapon slot. | Fist-only builds become viable; the melee twin of Minimalist (5.1). | `on_weapon_changes` | S |

## 12. Hit and crit interactions

| # | Name | Mechanic | Twist | Hooks | Size |
|---|---|---|---|---|---|
| 12.1 | **Crit Converter** | `critical_chance` above 100% turns into `critical_multiplier` at a rate of `X`. | Removes the dead zone where crit stacking stops paying. Only matters for crit builds — a build-defining finisher. | `on_stat_changes` | S |
| 12.2 | **No Crits, Steady Hands** | Crits disabled; `+X%` flat damage per point of `critical_chance` you had. | Smooths damage for builds that rolled crit by accident. Kills every on-crit effect, including `on_crit` heals. | `before_deal_damage` | S |
| 12.3 | **Shatter** | Hits stack a "brittle" debuff; at `X` stacks the next hit deals `+Y%` and clears them. | Rewards fast-hitting SMG over slow Pistol — opposite of Distance Falloff. | `on_hit`, debuff system | M |
| 12.4 | **First Strike** | `+X%` damage to enemies at full HP. Already exists as `+30%` above 90% HP — this variant **also** applies a slow. | Pairs with Shotgun (first pellet hits a full-HP enemy, the rest finish it). | `before_deal_damage` | S |
| 12.5 | **Execute Threshold** | Enemies below `X%` HP take `+Y%` damage. | The mirror of First Strike: one for alpha, one for cleanup. Owning both covers the whole HP bar but at two item slots. | `before_deal_damage` | S |
| 12.6 | **Elemental Mix** | `+X%` damage against enemies carrying **two or more** different debuffs (poison, bomb, brittle, slow…). | Rewards combining status effects instead of stacking one. Collector (5.2) for status effects. | `before_deal_damage`, target debuff list | M |
| 12.7 | **Overcharge** | Every `X` s, your next hit deals `+Y%` per weapon you own. | A burst for wide loadouts; the slowest weapon wastes it less, so it rewards a mixed loadout. | timer, `before_deal_damage` | S |

## 13. Weapon loadout and targeting

| # | Name | Mechanic | Twist | Hooks | Size |
|---|---|---|---|---|---|
| 13.1 | **Focus Fire** | All weapons switch to the **same** target (the first weapon's pick); `+X%` damage while they agree. | Kills one enemy fast, ignores the swarm. Strong against the boss, weak in waves. | target selectors in `src/Systems/weapon/target/` | M |
| 13.2 | **Scatter Brain** | Every weapon targets a **different** enemy if possible; `+X%` attack speed. | The opposite of Focus Fire — area denial over burst. | target selectors | M |
| 13.3 | **Synchronised** | When all weapons fire within `X` s of each other, the volley deals `+Y%`. | Rewards similar attack speeds; a mixed loadout loses it. Conflicts with Weapon Polygamy (5.5). | `on_attack` | M |
| 13.4 | **Relay** | A weapon's hit gives the **next** weapon to fire `+X%` damage, stacking up to the loadout size. | Order-dependent combo; more weapons = longer chain. | `on_hit`, `on_attack` | M |
| 13.5 | **Big Gun Energy** | Your slowest weapon deals `+X%` per other weapon equipped; the others deal `−Y%`. | One "main" weapon plus support guns. Pistol becomes the main, SMGs become buff batteries. | `on_weapon_changes`, `before_deal_damage` | M |
| 13.6 | **Overheat** | `+X%` attack speed, but firing builds heat; at max heat all weapons stop for `Y` s. | Burst windows instead of steady DPS. Standing still / moving conditions could cool it faster — ties into Section 3. | `on_attack`, timer | M |

## 14. Area, aura and contact

| # | Name | Mechanic | Twist | Hooks | Size |
|---|---|---|---|---|---|
| 14.1 | **Expanding Aura** | Death Aura radius grows while you stand still, shrinks while you move. | Ties the aura to positioning; Turret Mode (3.2) and Momentum (3.1) pull it in opposite directions. | `standing_still_seconds`, `area_size_multiplier` publish | S |
| 14.2 | **Concentrated Aura** | `−X%` `area_size_multiplier`, `+Y%` aura damage per percent lost. | Small and deadly vs. wide and weak — the area stat as a slider. | stat publish | S |
| 14.3 | **Barbed Wire** | Contact (Thorns) damage also applies one poison stack. | Links contact and poison; with Contagion (8.1) a single touch can spread. | `on_hit` | S |
| 14.4 | **Aftershock** | Every explosion leaves a burning patch for `X` s that deals `Y%` per second. | Area denial; turns burst into damage over time. Needs the generated fire sprites, not the inked particles (`docs/systems/effects.md`). | explosion spawn, new VFX | M |
| 14.5 | **Laser Sweep** | Laser beams sweep sideways by `X`° while firing. | More targets per beam, less time on the one it locked onto. | `LaserWeapon` | M |
| 14.6 | **Lightning Rod** | Chain lightning jumps prefer enemies that are already poisoned or marked, and deal `+X%` to them. | Makes Lightning Chain Projectile care about status effects instead of distance. | extends `src/Systems/Items/modifiers/lightning_chain_projectile_modifier.gd` | M |

---

# Part 3 — item damage (`item_damage`)

`item_damage` (base 5.0, `src/Systems/stats/stats.gd`) is damage that belongs to no weapon. Two effects read it today: Spinning Shurikens (`src/Systems/Items/modifiers/spinning_shurikens_modifier.gd`, `item_damage × damage_fraction × damage`) and Reflect Projectiles (`src/Systems/Items/modifiers/reflect_projectiles_modifier.gd`, `item_damage × damage`). Without one of them an `item_damage` roll on an item does nothing, so every new reader also makes that stat roll stop being a dead line.

What an item-damage hit is, from `src/Systems/damage/damage.gd`:
- It **never crits** today (crit reads the weapon, and there is none). **Decided:** item-damage effects get their own crit, see §18.
- It **never fires `on_hit`** and never life-leaches, so it cannot proc poison, bombs or shurikens, and cannot chain into itself.
- It **does** fire `after_deal_damage` and `on_kill`, so an `on_kill` effect that deals item damage can feed itself and needs a depth cap.
- It is credited to the item's Stage Damage row when `ctx.item_effect` is set, and the card shows "Damage: base (final)" when the modifier exposes `tooltip_item_damage_fraction()`. Every source below does both, so its UI comes for free.

Balance (`docs/systems/balance.md` §6.3): item damage is the same on every weapon, so it is worth most on a weak one. The ideas below lean into that and treat it as the **second damage axis**, the "few or weak guns, many items" build, instead of fighting it. Each one is still checked against a 4.0 and a 28.0 `WB_raw` weapon (§6.4).

## 15. New item-damage sources

| # | Name | Mechanic | Twist | Hooks | Size |
|---|---|---|---|---|---|
| 15.1 | **Corpse Burst** | A killed enemy bursts for `item_damage × X` in radius `R`. A burst kill can burst again, up to depth `D`. | Pack clear that does not care what weapon got the kill. The weaker your gun, the bigger its share of your damage. | `on_kill`, explosion spawn | M, **implemented** (no depth cap: the item-chain rule stops a burst kill from bursting; radius scales with `area_size_multiplier`) |
| 15.2 | **Coin Shrapnel** | Each coin gained in a fight fires a coin at the nearest enemy for `item_damage × X`. | `coin_gain` turns into offense, and kills pay coins that fire more coins. Gilded Edge wants the coins kept, this wants them earned. | `on_money_changed` (positive delta, not in the shop), Reflect's projectile spawn | M |
| 15.3 | **Static Charge** | Every `X` damage taken stores a charge (max `N`). At `N` charges, a nova hits everything within `R` for `item_damage × Y × N`. | Reflect answers each hit; this saves up and answers once, as AoE. Armor slows the charging, so the tank build has to choose between taking less and hitting back more. | `after_take_damage` | M |
| 15.4 | **Caltrops** | Every `X` m walked drops a spike that lasts `Y` s and hits the first enemy to step on it for `item_damage × Z`. | Damage from walking, not attacking. A kiting build leaves a trail; Turret Mode (3.2) drops nothing. | `moving`, **new:** distance tracker (shared with Footwork 3.3) | M |
| 15.5 | **Shield Shatter** | When `energy_shield` hits 0, a blast within `R` deals `item_damage × X` per point of max shield. Cooldown `C` s. | A shield you *want* broken. Fights the reason to own a shield, and rewards a big max shield that recharges fast. | `on_shield_changed` | M |
| 15.6 | **Sentry** | Standing still `X` s plants a sentry (max `N`) that fires `item_damage × Y` bolts every `Z` s. Walking `D` m away removes it. | Turret Mode for a gun you do not hold. Moving costs your sentries, so it pulls against Caltrops and Momentum. | `standing_still_seconds`, **new:** sentry scene | L |

## 16. Item-damage scalers

| # | Name | Mechanic | Twist | Hooks | Size |
|---|---|---|---|---|---|
| 16.1 | **Disarmed** | `+X%` `item_damage` per empty weapon slot, `−Y%` weapon damage. | The entry item for the item build: fewer guns, stronger shurikens. Competes with Bare Knuckles (11.7) for the same empty slots. | `on_weapon_changes` | S |
| 16.2 | **Tinkerer** | `+X` `item_damage` per item held. | Every pickup becomes a small item-damage item. The direct opposite of Minimalist (5.1). | `on_item_added`, `on_item_removed` | S |
| 16.3 | **Scrap Press** | Selling a modifier adds permanent `+X` `item_damage` per coin of its sell price. | Transmute (9.3) locked to one stat, so it can be budgeted. Fights Hoarder (5.4) for the same junk. | `on_sell` | S |
| 16.4 | **Royalties** | `+X` `item_damage` per point of `stock_investment`. | The stock build's third cash-out, next to Market Rally (attack speed) and Blue Chip (1.6, HP). | `on_stat_changes` | S |

## 17. Bridges between item damage and weapons

| # | Name | Mechanic | Twist | Hooks | Size |
|---|---|---|---|---|---|
| 17.1 | **Riveted Rounds** | Every weapon hit adds a flat `item_damage × X`. | The first reason for a *weapon* build to buy `item_damage`. Flat per hit, so SMG and Shotgun pellets gain a lot and a slow Pistol little: the opposite of the Pistol bias in §6.3. Budget it per hit per second. | `before_deal_damage` (`PHASE_MODIFY`, `ctx.weapon != null`) | S |
| 17.2 | **Overclock** | Each weapon crit gives `+X%` `item_damage` for `Y` s, stacking to `N`. | Weapon crits feed item damage, so a crit build pays both damage axes. With item crit (§18) an item crit also counts, which makes it a loop: cap `N`. Pairs with Crit Converter (12.1). | `on_crit`, buff | S |
| 17.3 | **Armor Piercer** | Item-damage hits ignore `X%` of the target's armor. | A niche against armored enemies (Bulwark, Shieldbearer), where weapon hits fall off and item hits keep going. | **new:** an armor-pierce field on `DamageContext`, read in `Damage.apply_armor` | M |
| 17.4 | **Conduit** | ~~Item-damage hits have an `X%` chance to count as direct hits~~ **Done in a different form:** every item-damage hit is a direct hit now, and each item's listeners skip its own hits and the hits it caused (`docs/systems/damage.md`, "Item chains"). | — | — | — |

## 18. Item crit (decided)

Item-damage effects crit the way weapons do. Each source declares its own `crit_chance` and `crit_multiplier` in its `game_config.json` section, and `Damage._roll_crit` reads them from `ctx.item_effect` when `ctx.weapon` is null. The holder's `critical_chance_increase` and `critical_multiplier_increase` scale them like a weapon's, so crit items stop being dead offers for an item build.

Things this changes:
- `on_crit` now fires for item hits. HealOnEvent heals a flat amount per `on_crit`, so an effect that fires many small hits (needles, shurikens) turns crit into healing. Budget that pair, or let HealOnEvent count weapon crits only.
- Overclock (17.2) now feeds itself through item crits and needs its stack cap.
- The item card's "Damage" row should also show crit chance and multiplier, like a weapon card.
- Spinning Shurikens and Reflect Projectiles have their own crit numbers (`crit_chance`, `crit_multiplier` in `game_config.json`, 0.1 and 2.0 to start). The item card's Damage row does not show them yet; the effect line does.

## 19. Needle Explosion (implemented)

When you take a hit, needles fly out in a ring and each one hits the first enemy in its path.

| Part | Rule | Config key (`needle_explosion`) |
|---|---|---|
| Trigger | `after_take_damage`, so a hit that never landed does not fire. Internal cooldown. | `cooldown` |
| Needles | `3 + 3 × (stacks − 1)`, spread evenly around 360°. | `needles_base`, `needles_per_stack` |
| Damage per needle | `(item_damage + armor × 0.5) × 2.0 × damage`. Armor below 0 counts as 0. | `damage_fraction` (2.0), `armor_ratio` (0.5) |
| Crit | 15% chance, ×2.0 (§18). | `crit_chance`, `crit_multiplier` |
| Tooltip | Needle count, damage per needle with the armor bonus filled in, crit numbers, cooldown. | — |

Why it works:
- **It is not a second Reflect.** Reflect aims at attackers; needles fly in a ring. One attacker in front takes about one needle in three. A surrounded player is hit by most of them. The more enemies around you, the more damage it does.
- **The ring limits stacking.** `3 × stacks` is linear stacking, which `balance.md` §6.4 only allows for a tiny `X`. Here more needles only help when there are enemies on more sides, so the real gain per stack falls off. Measure it at 1 and at 3 stacks with 1, 4 and 8 enemies around.
- **Armor counts twice.** Armor cuts the damage you take but never fires fewer needles, and it raises needle damage. That is the point (the tank that hits back), but it is the number to watch: at the +15 armor cap it is `+7.5` item damage per needle.

Things it needs:
- **The cooldown is required.** Without it, a swarm of contact enemies fires a burst per touch. The fix is the cooldown, not fewer needles.
- `ctx.item_effect` set on every needle, so it gets the Stage Damage row and its crit.
- Pairs: Crowd Surfer (3.4), Static Charge (15.3, which charges by damage taken, not by hits), HealOnEvent on crit (see §18).

## 20. Character: the Artificer (item-damage only)

The character whose guns do no damage. Weapons are still fired, and each hit still counts, so they trigger the item effects.

| Part | Proposal |
|---|---|
| `base_stats` | `item_damage: 10.0` (absolute: `base_stats` overwrite the default 5.0, so this is "+5"). |
| `starting_items` | Spinning Shurikens. |
| `starting_weapons` | SMG. The fastest hit rate keeps the shurikens alive, and attack speed becomes the stat for keeping them up. |
| `modifiers` | `ArtificerModifier` (generation weight 0, like `MinerMineModifier`): sets a flag on `WeaponHolder` that makes `BaseWeapon.damage_with()` return 0. |

**Use a flag, not `ranged_damage −100`:**
- **Negative damage heals.** Nothing clamps `final_amount`, and `Health.apply_damage` subtracts it, so every weapon hit would heal the enemy past its max HP. `Health.apply_damage` should clamp at 0 either way. `BaseWeapon.damage_with()` now clamps at 0, but other damage paths do not.
- Weapon cards would print negative damage, and the shop's damage-type stat rolls would show as useless "+1" lines.
- A 0-damage hit still lands. `apply_damage` returns true, so `on_hit` still fires: shurikens spawn, life leech procs, and Riveted Rounds (17.1) turns each weapon hit into a pure item-damage hit.

What has to be true before the Artificer ships:
1. **At least 4 item-damage effects in the pool.** Today there are 2 (Spinning Shurikens, Reflect). Needle Explosion (19), Riveted Rounds (17.1) and Corpse Burst (15.1) make it a build instead of a single item.
2. **Dead offers are handled.** For the Artificer these do nothing: `ranged_damage`, `melee_damage` and `area_damage` rolls, weapon rarity upgrades (rarity only scales damage), and on-hit riders that copy the hit's damage (Lightning Chain Projectile reads `final_amount`). Either the shop leaves them out for this character, or it labels them the way the Miner's offers show "Ranged only".
3. **Its budget is measured on item damage alone.** For this character the §6.3 hazard (item damage is worth more on a weak weapon) goes away: weapons deal 0, so item damage is the only axis and can be compared straight against the other characters in `balance.md` §5.

Still useful for the Artificer: `attack_speed` and more weapons (more triggers), `damage` (multiplies every item effect), crit increases (§18), `armor` (Needle Explosion).

## Item-damage combos

- **Disarmed (16.1) + Tinkerer (16.2) + Spinning Shurikens** — the no-gun build: one weak weapon to make shurikens, everything else into items.
- **Riveted Rounds (17.1) + SMG** — flat damage per hit on the fastest weapon. The combo to measure first when budgeting 17.1.
- **Corpse Burst (15.1) + Coin Shrapnel (15.2)** — kills pay coins, coins fire shrapnel, shrapnel kills. A loop, so both caps (`D`, and shrapnel only from weapon kills or a per-second limit) are needed.
- **Static Charge (15.3) + Reflect Projectiles + Pain Into Profit (4.5)** — a build that wants to be hit, and gets damage and money for it.
- **Overclock (17.2) + Crit Converter (12.1)** — crit stacking also pays the item effects.
- **Caltrops (15.4) vs Sentry (15.6)** — the moving and the standing version of the same item-damage build.
- **Scrap Press (16.3) vs Hoarder (5.4)** — sell the junk for damage, or keep it for armor.
- **Conduit (17.4) + Spinning Shurikens + Poison** — shurikens that poison. Strong enough that Conduit's chance is its whole budget.
- **Artificer (20) + Riveted Rounds (17.1)** — the 0-damage gun hits for pure item damage, so the starting weapon stops feeling dead.
- **Needle Explosion (19) + armor + Crowd Surfer (3.4)** — stand in the pack, and every hit you take sends needles into it.
- **Needle Explosion (19) + HealOnEvent on crit** — needle crits heal; one of the two needs a cap (§18).

## Item-damage first picks

1. **Riveted Rounds (17.1)** — one listener, and it gives `item_damage` value on every build, not only shuriken builds.
2. **Disarmed (16.1)** — a stat publish that defines the item build.
3. **Corpse Burst (15.1)** — the first new source; reuses the explosion and the Stage Damage plumbing.
4. **Tinkerer (16.2)** — one listener; with Minimalist it makes item count a real choice in both directions.

## Item-damage open questions

1. ~~Should item effects keep multiplying by the `damage` stat?~~ **Decided: yes.** Every item-damage effect multiplies by `damage`, so `damage` items count for both builds.
2. Should the shop roll `item_damage` on items only when the player holds a reader? Today it is a dead line without shurikens or reflect. More readers make this less urgent.
3. Conduit (17.4) changes a rule in `Damage.deal` that other effects rely on to not chain. Is that allowed, or should it stay out?

---

## Combos worth designing around

Pairs where owning both changes how you play, which is the point of the list:

- **Gilded Edge + Poverty Fury (1.4)** — impossible to max both; a build has to choose rich or broke.
- **Coin Burner (1.5) + Overkill Dividend (2.1)** — the burner spends, overkill earns back; a self-funding loop if big hits are frequent.
- **Turret Mode (3.2) + Heavy Pockets (1.3)** — the slow penalty stops mattering when you never move.
- **Momentum (3.1) + Turret Mode (3.2)** — fight in two rhythms: run to charge, stop to fire.
- **Blood Price (4.1) + Life Leech** — HP as ammo, leech as reload.
- **Minimalist (5.1) + Transmute (9.3)** — sell modifiers into stats and keep slots empty.
- **Reroll Rage (6.4) + Regular Customer** — free rerolls become free damage.
- **Hazard Pay (2.4) + Insurance Policy** — play near death on purpose, with a safety net that costs the coins you are earning.
- **Heavy Rounds (10.4) + Homing** — slow, fat bullets that still find their target.
- **Split on Kill (10.3) + Pierce + Spread** — one volley cascades through a whole pack; needs the split-depth cap.
- **Combo Finisher (11.4) vs Knockback** — knockback pushes the target out of the combo; pick one, or add Lunge (11.5) to follow it.
- **Focus Fire (13.1) vs Scatter Brain (13.2)** — the boss build and the wave build; the stage-3 portal choice decides which to own.
- **Elemental Mix (12.6) + Poison + Shatter (12.3) + Barbed Wire (14.3)** — a status-effect build that does not need raw damage items.
- **Expanding Aura (14.1) + Turret Mode (3.2)** — stand still, grow, shred.
- **Overheat (13.6) + Momentum (3.1)** — fire while standing, run while cooling.

## Suggested first picks

If any of these get built, the cheapest with the most interesting choice per line of code are the **S**-size ones that reuse `economy_scaling_modifier.gd` or a single listener:

1. **Slot Machine (1.1)** — the requested example, and a direct extension of the Gilded Edge script.
2. **Poverty Fury (1.4)** — one line of math on the same script, and it creates the rich-vs-broke split.
3. **Minimalist (5.1)** — makes skipping items a choice, which no current item does.
4. **Momentum (3.1)** / **Turret Mode (3.2)** — use conditions that already exist.
5. **Overkill Dividend (2.1)** — one `on_kill` listener, gives slow weapons an economy angle.

Combat side, same rule (S/M with the most choice per line):

6. **Execute Threshold (12.5)** + **First Strike (12.4)** — one `before_deal_damage` listener each, and the pair splits the HP bar.
7. **Velocity Damage (10.5)** / **Heavy Rounds (10.4)** — two cheap items that split the speed stat into two builds.
8. **Concentrated Aura (14.2)** — a stat publish, gives Death Aura its first real choice.
9. **Combo Finisher (11.4)** — melee's first item that conflicts with an existing one (Knockback).
10. **Focus Fire (13.1)** — biggest play-style change for a medium cost; reuses the target selectors.

## Open questions

1. Should random-stat effects (1.1, 1.2, 9.2) pick from **all** stats or a configured list? A list keeps them away from economy stats and `movement_speed`, which feels bad to roll.
2. Are curses (`COST`) here meant for the negative pool, or as the downside half of a positive item? The tables mix both.
3. Several ideas need a stage-start event (7.1, 7.2). The economy plan skipped `on_wave_start` because one wave = one stage; if two of these are picked, it may be worth adding.
4. Melee-only and aura-only items (Section 11, 14.1, 14.2) do nothing for a build without that weapon kind. Should the shop weight them by the equipped weapons, or is a dead offer an acceptable cost?
5. Split on Kill (10.3), Echo (9.4) and Relay (13.4) can feed themselves. Each needs a depth or count cap in `game_config.json` before it is built.
