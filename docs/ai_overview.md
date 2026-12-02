# Overview

## What this is
- Genre: Top-down arena roguelite (wave-based shooter with boss and shop stages).
- Core stage: Clear enemy waves → defeat boss → enter shop/upgrade phase → repeat with increased difficulty → after every third stage (3, 6, 9...), choose the final boss (win) or another stage.
- Inspiration: Brotato-style item/weapon stacking and fast-paced wave combat.
- Engine: Godot 4.6. Stage: early prototype — the stage is playable, balance is not (see `docs/systems/balance_audit.md`).

## Key gameplay pillars
- Rapid arena combat with multiple orbiting/attached weapons.
- Item-driven character progression: persistent modifiers, temporary buffs, and effect scenes.
- Wave → boss → shop stage with scaling difficulty.
- Modular systems using resource-based weapons/items to enable fast iteration.

## Reading order

Start here, then follow one system at a time. Every path below is repo-root-relative and checked by `test/test_doc_links.gd`, so it resolves as written.

**Orientation**
| Doc | What it answers |
|---|---|
| `docs/architecture.md` | Which scene is which, which script owns what, how systems talk to each other |
| `docs/visual_style.md` | Icon naming, sizes, the Borderlands art direction, the two style blocks and two palettes (UI vs art), menu background layers, sprite sheets, the character rig |
| `docs/systems/balance.md` | How much power a new weapon, item, modifier or character may give — **read before designing one** |
| `docs/systems/balance_audit.md` | Where the game currently breaks those balance rules |

**Systems** — `docs/systems/`
| Doc | What it covers |
|---|---|
| `characters.md` | `CharacterData` resources, character select UI, how a character is applied at spawn |
| `damage.md` | `Damage.deal()`, the one pipeline every hit goes through: crit, armor, listener phases, direct vs secondary hits |
| `debug_scenarios.md` | The main menu's "Debug scenarios" button: the dev-only mid/endgame runs (final boss included) and how a scenario is configured |
| `enemies.md` | `Enemy` behaviour, health, boss variant |
| `economy.md` | Money: the `Wallet` every coin goes through, the five economy stats, payday, shop events, price growth per stage, the boss bounty |
| `effects.md` | Every VFX the game spawns — impact sparks, blast fireballs, damage flashes, death shards — and the three authoring traps that decide whether one works |
| `event_manager.md` | The `LocalEventManager` event bus and the `event_contract.gd` schema checker |
| `final_boss.md` | The Vault Baron: `BossBrain` phases, the attack timeline, coin patterns, how `BossSpawner` spawns it |
| `game_config.md` | `game_config.json`: the one hand-edited file for item drop weights and other tunable numbers |
| `gamepedia.md` | The Gamepedia opened from the main and pause menus: characters, weapons, enemies and modifiers read straight from the shipped data |
| `items.md` | The `Item` resource, `ItemHolder`, `ItemBuilder`, pricing |
| `item_factory.md` | Procedural item generation, the gift/curse roll, `drop_pool` |
| `modifiers.md` | Effects (the Node behaviours items attach), the `BaseModifier` contract, the full catalog |
| `options.md` | The options panel: window mode, volumes, show-stats, and why the values live in an autoload rather than on the menu |
| `player.md` | The runtime player entity and its scene |
| `save_system.md` | The `SaveManager` autoload and `<project>/saves/save.json`: file format, location, how to add a section |
| `spawners.md` | `enemy_spawner.gd`, `boss_spawner.gd`, spawn pacing |
| `trees.md` | Fruit trees: the separate `TreeSpawner`, their flat spawn roll, loot and wave-end clearing |
| `stage_manager.md` | Wave → boss → shop orchestration, stage progression, and the end-of-run final-boss / one-more-stage choice |
| `run_history.md` | `RunHistory.record`: floating text over the player and the Run history tab for effects that pay out (bounty, dividend, stat on kill) |
| `stats.md` | Stat storage, modifiers, conditions, modifier-owned (provided) stats |
| `testing_speed.md` | Why the test runners use a fixed frame step, the parallel runner, and the state leaks that only show when suites run in another order |
| `ui_theme.md` | The shared `Theme` resource: fonts, label/panel type variations, how to add a font or style |
| `ui_shop_portal.md` | Shop, item cards, tooltips, the tone/colour system, the HUD's buff/debuff tiles |
| `weapons.md` | `BaseWeapon`, weapon scripts, built-in weapon effects, weapon resources |

**Decisions** — `docs/adr/`
| Doc | What it decided |
|---|---|
| `docs/adr/0001-character-means-archetype.md` | *Character* is the archetype, *Player* is the runtime entity; the code class `Character` is the Player and was deliberately left unrenamed |

**Archive** — `docs/archive/`
Implementation logs for shipped work. Kept for provenance, not current truth, and deliberately not link-checked. See `docs/archive/README.md`.

## Major systems and where they live

| System | Entry point |
|---|---|
| Event bus | `src/Scripts/LocalEventManager.gd` (`EventManager`) |
| Player | `src/Scripts/character.gd` (`Character`) — the runtime entity, see ADR-0001 |
| Character data & select | `src/Systems/characters/CharacterData.gd`, `src/Scenes/menu/CharacterSelect.tscn` |
| Enemies | `src/Scripts/Enemy.gd`, `src/Systems/enemies/Enemy.tscn` |
| Stats | `src/Systems/stats/stats.gd` (`Stats`) |
| Weapons | `src/Systems/weapon/*`, `WeaponHolder` |
| Items | `src/Systems/Items/*` (`Item`, `ItemHolder`, `item_holder.gd`) |
| Effects (legacy folder `modifiers/`) | `src/Systems/Items/modifiers/*` — Node behaviours items attach to an actor |
| Spawners | `src/Systems/enemy_spawner.gd`, `src/Systems/boss_spawner.gd` |
| Effects (VFX) | `src/Scenes/effects/`, `src/Scenes/particles/` — see `docs/systems/effects.md` |
| Stage flow | `src/Scripts/stage_manager.gd` |
| UI & shop | `src/Scenes/menu/`, `src/ui/`, `src/Systems/ShopPortal.tscn` |
| Autoloads | `src/Scripts/autoload/` — `GlobalGameState`, `SoundManager`, `MusicManager`, `SaveManager`, `GameSettings` |

## Vocabulary that trips people up

The one thing worth reading before the code: this project uses **effect** and **modifier** in the opposite way to what the names suggest.

- An **effect** is a `Node` behaviour — a scene from `src/Systems/Items/modifiers/` that an item attaches to an actor. It subscribes to `EventManager` events and reacts (spawn a projectile, heal, apply poison).
- A **stat modifier** is a plain `Dictionary` in `Stats.add_modifier` format. No behaviour.

`docs/systems/modifiers.md` is the full contract.

## Working on this project
Rules for agents and contributors live in `AGENTS.md`: test-first, how to run the suites, how to render a scene to a PNG for a visual check, and which doc to read before which kind of change.

## Conventions used across these docs
- **[CURRENT]** — a statement about the code as it is written today. **[PROPOSED]** — the intended target state, not implemented. The distinction matters most in `docs/systems/balance.md`, where the two are different documents' worth of information, but any doc that describes an aspiration rather than an observation should tag it.
- Each `docs/systems/*.md` follows the same shape: **Purpose**, **Key scripts / scenes**, **Data flow**, **Dependencies**, **Known limitations / TODOs**. The last section is not padding — it is where the traps are, so read it before you trust the rest.
- Paths are **repo-root-relative** and carry the `src/` prefix. See below.

The docs are checked, not trusted: `test/test_doc_links.gd` asserts every project path any doc backticks resolves, every bare filename still exists somewhere, and this index lists every doc that exists. A path here is **repo-root-relative**, so it carries the `src/` prefix — the file at Systems/stats/stats.gd is cited as `src/Systems/stats/stats.gd`.
