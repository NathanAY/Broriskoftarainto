# Fruit trees

Still, harmless targets that appear during a wave. Cutting one down pays coins, always drops a fruit (the heal pickup) and sometimes an item.

- **Scene:** `src/Systems/enemies/EnemyTree.tscn` is an ordinary `Enemy` with no contact weapon and the stationary movement behaviour, so weapons, damage, hit flash and the death animation all work unchanged. After spawning it is taken out of the `enemies` group (it stays `damageable`), so the wave-end check, bounty marks and mines ignore it.
- **Spawner:** `src/Systems/tree_spawner.gd` sits under `StageManager` in `src/Scenes/Game.tscn` and puts trees in `Nodes/Trees`, not `Nodes/Enemies`, so a tree never holds a wave open. It is kept apart from `EnemySpawner` on purpose: every `roll_interval` seconds it rolls `spawn_chance` for at most one tree, and nothing about that grows with the stage. Only a tree's health follows the enemy stage curve (`EnemySpawner.health_bonus`).
- **Look:** each tree picks a random PNG from `src/Assets/trees/` and is flipped horizontally half the time. Drop a new PNG in that folder and it joins the pool. The sprites are cut from the sheets in `docs/plans/images/trees/` by `test/tools/extract_tree_sprites.gd`.
- **Spawn effect:** a roll does not add the tree straight away. It plays `TreeSprout` (`src/Scenes/particles/tree_sprout.gd`) for `sprout_time`, and the tree is added when that emits `sprouted`. The sprout sits in `Nodes/Trees`, so `clear_trees()` also cancels a tree still on its way. `docs/systems/effects.md` describes the effect.
- **Wave flow:** `StageManager` starts the rolls with each wave and stops them when the wave timer runs out. The trees then stay up for the whole boss fight; `clear_trees()` runs only when the boss is killed. It calls `TreeSprout.despawn()` on each grown tree: the same effect as the spawn backwards, the tree dropping into the ground under the leaf and gold burst. `Health.is_dead` is latched first, so a shot landing during the sink cannot fell it for loot. A sprout still growing its tree is simply freed.
- **Loot:** paid by the spawner on the tree's `on_death`: `coins_min`..`coins_max` coins through `Wallet` (source `"tree"`), one heal pickup, and an item pickup on `item_drop_chance`.

Numbers live in the `world.trees` section of `game_config.json` (`docs/systems/game_config.md`). Tests: `test/Systems/test_tree_spawner.gd`.
