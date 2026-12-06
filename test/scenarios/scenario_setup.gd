extends Node
class_name DebugScenarioSetup

## Dev-only: the state one debug scenario forces on a run.
##
## Every `test/scenarios/scenario_*.tscn` instances `src/Scenes/Game.tscn` and
## ends with one node of this script, configured through the exports below. That
## keeps a scenario to a single short file: the scene *is* the configuration, and
## nothing has to be remembered between the picker and the run.
##
## The scenario never returns here - `_on_phase_applied` is the log line to read
## when a scenario did not do what it claims.

const DEFAULT_CHARACTER := "res://src/Assets/character/multitasker/Multitasker.tres"
const ITEMS_DIR := "res://src/Resources/items"
const WEAPONS_DIR := "res://src/Resources/weapons"
const MODIFIERS_DIR := "res://src/Systems/Items/modifiers"

## The cast of the `spawn_enemy_roster` gallery: one scene per shipped roster
## row, boss included. Written out rather than read off `EnemySpawner.spawn_table`
## because the table is sampled by weight and no single run fields every type.
const ENEMY_ROSTER := [
	"res://src/Systems/enemies/Enemy.tscn",
	"res://src/Systems/enemies/EnemyBulwark.tscn",
	"res://src/Systems/enemies/EnemyGunner.tscn",
	"res://src/Systems/enemies/EnemySlimeling.tscn",
	"res://src/Systems/enemies/EnemyLancer.tscn",
	"res://src/Systems/enemies/EnemyToadstinker.tscn",
	"res://src/Systems/enemies/EnemyBlink.tscn",
	"res://src/Systems/enemies/EnemyShieldbearer.tscn",
	"res://src/Systems/enemies/EnemySwarmer.tscn",
	"res://src/Systems/enemies/EnemyBoss.tscn",
]

## Radius of the ring the roster is laid out on, in pixels. Wide enough that the
## 225px boss sprite does not overlap its neighbour.
const ROSTER_RADIUS := 420.0

enum StartMode {
	PHASE_ONE, ## normal run: the enemy phase of `current_stage`.
	BOSS_PHASE, ## straight to phase 2 - the enemy phase is skipped entirely.
	STAGE, ## the enemy phase of `start_stage`, with both spawners already scaled.
	FINAL_BOSS, ## the final boss at `start_stage`, as if the Finale Gate was just taken.
}

## Monster-density multiplier for the run the picker is about to start, read by
## every scenario as `monster_multiplier`. Static rather than a node, because the
## picker sets it and the scenario is a *different* scene: there is no shared
## node to hang it on, and it has to survive the scene change. The picker writes
## it and is the only writer; a scenario never writes it back.
static var pending_monster_multiplier: float = 1.0

## Character the picker chose for the run about to start; empty keeps the
## scenario's own `character_path`. Static for the same reason as the multiplier.
static var pending_character_path: String = ""

@export var scenario_title := "Debug scenario"
## Must be a real `src/Assets/character/<id>/<Id>.tres`: `CharacterInitializer`
## derives the sprite folder from this path, so a synthetic resource loads with
## no art.
@export var character_path: String = DEFAULT_CHARACTER
## Bare file names under `src/Resources/weapons`. The character's own
## `starting_weapons` are added on top of these by `CharacterInitializer`, so a
## character that ships one (Multitasker has a Fist) ends up with one more than
## listed here.
@export var weapon_names: Array[String] = []
## Bare file names under `src/Resources/items`.
@export var item_names: Array[String] = []
## Adds the stacked mid-game build from `stacked_items()` on top of the above.
@export var stacked_build: bool = false
@export var start_mode: StartMode = StartMode.PHASE_ONE
## Only read by `StartMode.STAGE`.
@export var start_stage: int = 1
## Bare file name under `src/Resources/items`. Given to every enemy the spawner
## fields, so an item that curses whatever it hits actually lands on the player.
## Enemies carry no items in the shipped game (`src/Scripts/Enemy.gd`), which is
## why the player's debuff row needs a scenario to be reachable at all - see
## `docs/systems/debug_scenarios.md`.
@export var enemy_item_name: String = ""
## 0..1 per enemy. Only read when `enemy_item_name` is set.
@export_range(0.0, 1.0, 0.05) var enemy_item_chance: float = 1.0
## Adds the sandbox panel (`SandboxMenu`) and its pause-menu button, so enemies
## with hand-typed stats can be dropped into the arena mid-run. Dev-only like the
## rest of this folder.
@export var sandbox: bool = false
## Puts one of every enemy type in a ring around the character, boss included.
## A gallery rather than a fight: the roster is disarmed and the phase is frozen,
## because a live wave would kill the player before the whole set could be read.
@export var spawn_enemy_roster: bool = false
## Holds the run empty and adds a "New arena" pause-menu button that rolls the
## arena theme again, so every look can be flicked through.
@export var arena_preview: bool = false
## Adds "Boss: phase 2" and "Boss: phase 3" pause-menu buttons that skip the
## final boss to that phase (`BossBrain.skip_to_phase`), so a late phase can be
## played without fighting through the earlier ones.
@export var boss_phase_buttons: bool = false


## Runs before *any* child's `_ready`, which is what makes this the right hook:
## `Character` and its `CharacterInitializer` both read `GlobalGameState` from
## their own `_ready`, so the character has to be chosen here rather than after a
## frame. The loadout below is added afterwards through the holder API instead,
## because those holders only exist once `Character` is built.
func _enter_tree() -> void:
	GlobalGameState.starting_character = pending_character_path if pending_character_path != "" else character_path
	GlobalGameState.starting_weapons = []
	GlobalGameState.starting_items = []


func _ready() -> void:
	# The loadout and the phase jump both need a character and a `StageManager`
	# that have finished their own `_ready`, so they wait one frame.
	await get_tree().process_frame
	_equip_loadout()
	_equip_enemy_items()
	_apply_start_mode()
	_apply_monster_multiplier()
	_install_sandbox_menu()
	_install_arena_preview()
	_install_boss_phase_buttons()
	_freeze_phase()
	_spawn_enemy_roster()
	_on_phase_applied()


func _equip_loadout() -> void:
	var character := _character()
	if character == null:
		push_warning("DebugScenarioSetup: no character in the tree, scenario '%s' starts empty." % scenario_title)
		return

	for weapon_name in weapon_names:
		character.weapon_holder.add_weapon(load("%s/%s.tres" % [WEAPONS_DIR, weapon_name]))
	for item_name in item_names:
		character.item_holder.add_item(load("%s/%s.tres" % [ITEMS_DIR, item_name]))
	if stacked_build:
		for item in stacked_items():
			character.item_holder.add_item(item)


## The mid-game build: items carrying 3-5 modifiers each, which no shipped
## `src/Resources/items/*.tres` does - every one of those is a single modifier.
## They are built with `ItemBuilder` rather than added as new `.tres` files so
## the numbers stay readable next to the scenario that uses them.
func stacked_items() -> Array[Item]:
	return [
		ItemBuilder.make_stat_item(
			"Veteran's Charm",
			"+4 and +25% damage, +15% crit chance, +3 ranged damage, pierce 2",
			{
				"damage": {"flat": 4.0, "percent": 0.25},
				"critical_chance_increase": {"flat": 0.15},
				"ranged_damage": {"flat": 3.0},
				"projectile_pierce": {"flat": 2.0},
			}
		),
		ItemBuilder.make_effect_item(
			"Chain Reactor",
			"Chains on hit, and +20% damage with +30% area",
			load("%s/LightningChainProjectileModifier.tscn" % MODIFIERS_DIR),
			{
				"damage": {"percent": 0.2},
				"area_size_multiplier": {"percent": 0.3},
				"attack_speed": {"percent": 0.1},
			}
		),
		ItemBuilder.make_stat_item(
			"Survivor's Ward",
			"+30 health, 20 shield, +20% speed, +50% crit damage",
			{
				"health": {"flat": 30.0},
				"energy_shield": {"flat": 20.0},
				"movement_speed": {"percent": 0.2},
				"critical_multiplier_increase": {"flat": 0.5},
			}
		),
	]


## Hangs an `EnemyDebuffModifier` off the enemy spawner, which is the spawner's
## own extension point: it calls `attach_to_enemy()` on every child that has the
## method, once per enemy, before the enemy enters the tree.
##
## Deliberately not "give every enemy a debuff item in the shipped game": that is
## a balance change, and `docs/systems/balance.md` governs those. This keeps the
## player's debuff row reachable for a visual check and nothing else.
func _equip_enemy_items() -> void:
	if enemy_item_name.is_empty():
		return
	var enemy_spawner := get_node_or_null("../StageManager/EnemySpawner") as EnemySpawner
	if enemy_spawner == null:
		push_warning("DebugScenarioSetup: no EnemySpawner for '%s' to give items to." % scenario_title)
		return
	var modifier := EnemyDebuffModifier.new()
	modifier.name = "EnemyDebuffModifier"
	modifier.item_path = "%s/%s.tres" % [ITEMS_DIR, enemy_item_name]
	modifier.chance = enemy_item_chance
	enemy_spawner.add_child(modifier)
	# `_ready()` collects the spawner's modifiers into a list before this node
	# exists, so adding the child alone would leave it never called.
	enemy_spawner.modifiers.append(modifier)


func _apply_start_mode() -> void:
	var stage_manager := get_node_or_null("../StageManager") as StageManager
	if stage_manager == null:
		push_warning("DebugScenarioSetup: no StageManager next to '%s'." % scenario_title)
		return

	match start_mode:
		StartMode.PHASE_ONE:
			# `StageManager._ready()` already ran phase 1 for us.
			pass
		StartMode.BOSS_PHASE:
			# The same call `_end_phase()` makes, so the boss gets the normal
			# scaling and the phase-end rule stays in one place.
			stage_manager.go_to_phase(2)
		StartMode.STAGE:
			# Each spawner keeps its own `current_stage`. `start_new_stage()` is
			# deliberately not used here: it advances the enemy spawner through
			# `_on_next_stage()`, which would leave the two counters disagreeing.
			stage_manager.current_stage = start_stage
			stage_manager.enemy_spawner.current_stage = start_stage
			stage_manager.boss_spawner.current_stage = start_stage
			# Re-enter the enemy phase so the wave is sized for the new stage
			# (`start_wave()` reads `current_stage`) instead of the stage-1 wave
			# that `_ready()` already started.
			stage_manager.go_to_phase(1)
		StartMode.FINAL_BOSS:
			# Scaled the way the Finale Gate does it: every counter on `start_stage`,
			# then the same phase call `StageChoicePortal` makes.
			stage_manager.current_stage = start_stage
			stage_manager.enemy_spawner.current_stage = start_stage
			stage_manager.boss_spawner.current_stage = start_stage
			stage_manager.go_to_phase(StageManager.PHASE_FINAL_BOSS)


## Applies the picker's monster density. Last of the three, because
## `_apply_start_mode()` can call `start_wave()`, which re-sizes the wave from
## `current_stage` and would drop a multiplier set before it.
func _apply_monster_multiplier() -> void:
	var stage_manager := get_node_or_null("../StageManager") as StageManager
	if stage_manager == null:
		push_warning("DebugScenarioSetup: no StageManager next to '%s'." % scenario_title)
		return
	if pending_monster_multiplier == 1.0:
		return
	stage_manager.enemy_spawner.set_spawn_multiplier(pending_monster_multiplier)


## Builds the sandbox panel and adds a button for it to the pause menu, so a
## scenario can put hand-typed enemies into the arena without leaving the run.
##
## Both nodes are added in code rather than authored in the scenario `.tscn`:
## they only exist for scenarios that ask for them, so a scene that does not want
## a sandbox should not carry one, and one shared button beats the same button
## copied into every sandbox scene.
##
## The panel is a child of this node rather than of `UI/`, because that is where
## the scenario's other helpers live and because it keeps the whole dev-only
## addition on one subtree that can be freed by freeing the scenario.
func _install_sandbox_menu() -> void:
	if not sandbox:
		return
	var pause_menu := get_node_or_null("../UI/PauseMenu")
	if pause_menu == null:
		push_warning("DebugScenarioSetup: no PauseMenu to open the sandbox from.")
		return
	var enemies_node := get_node_or_null("../Nodes/Enemies")
	if enemies_node == null:
		push_warning("DebugScenarioSetup: no Nodes/Enemies for the sandbox to spawn into.")
		return

	var menu := SandboxMenu.new()
	menu.name = "SandboxMenu"
	menu.setup(enemies_node, _character())
	add_child(menu)

	var button := UiMenuButton.new()
	button.name = "SandboxButton"
	button.text = "Spawn enemy"
	button.pressed.connect(menu.open)
	(pause_menu.get_node("Control/VBoxContainer") as VBoxContainer).add_child(button)


## Holds the run at phase 1 with nothing spawning, so the arena holds only what
## the scenario put there - the sandbox panel or the roster preview. Applied to
## both, because either way the wave would otherwise fill the arena and move the
## run on under the thing being looked at.
##
## Three parts, and the first is the one that matters:
##
## - `StageManager.phase_active = false` freezes the *phase clock*. That is a
##   separate clock from the spawner's, and it is the one that moves the run on:
##   `_process_enemy_phase()` counts `phase_time_elapsed` to `phase_duration`,
##   then `_end_phase()` calls `go_to_phase(2)`, which spawns the boss and turns
##   `spawn_active` back on. Silencing only the spawner still gets a boss at 20s.
## - `spawn_active = false` stops the spawn cadence on its own terms, rather than
##   relying on the phase being frozen.
## - `spawn_timer.stop()` puts the timer to sleep, because with the phase frozen
##   it would otherwise keep ticking and keep re-reading the empty arena through
##   `EnemySpawner._process()`, the refill watchdog.
func _freeze_phase() -> void:
	if not (sandbox or spawn_enemy_roster or arena_preview):
		return
	var stage_manager := get_node_or_null("../StageManager") as StageManager
	if stage_manager == null:
		push_warning("DebugScenarioSetup: no StageManager to hold for '%s'." % scenario_title)
		return
	stage_manager.phase_active = false
	var spawner := stage_manager.enemy_spawner
	spawner.spawn_active = false
	if spawner.spawn_timer != null:
		spawner.spawn_timer.stop()


## Puts one of every enemy type in a ring around the character.
##
## Harmless on purpose: this is a gallery, and ten enemies with a boss among them
## would kill the player before the second row was read. Both halves of an
## enemy's threat are removed - the contact weapon has to go *before*
## `add_child()`, because `Enemy._ready()` is what arms it, while the ranged
## weapon sits in the scene's own `WeaponHolder` and is removed afterwards.
## They still chase, so the walk, the flip and the sprite's scale read exactly as
## they do in a wave.
func _spawn_enemy_roster() -> void:
	if not spawn_enemy_roster:
		return
	var character := _character()
	var enemies_root := get_node_or_null("../Nodes/Enemies")
	if character == null or enemies_root == null:
		push_warning("DebugScenarioSetup: no character or Nodes/Enemies for the roster preview.")
		return
	var arena := get_node_or_null("../Arena") as Arena
	var count := ENEMY_ROSTER.size()
	for index in count:
		var enemy := load(ENEMY_ROSTER[index]).instantiate() as Enemy
		enemy.contact_weapon = null
		enemies_root.add_child(enemy)
		var offset := Vector2.RIGHT.rotated(TAU * float(index) / float(count)) * ROSTER_RADIUS
		var spot: Vector2 = character.global_position + offset
		if arena != null:
			spot = arena.clamp_to_arena(spot, 96.0)
		enemy.global_position = spot
		enemy.set_target_position(character)
		for weapon in enemy.weapon_holder.weapons.duplicate():
			enemy.weapon_holder.remove_weapon(weapon)


func _character() -> Character:
	return get_tree().get_first_node_in_group("character") as Character


func _on_phase_applied() -> void:
	var stage_manager := get_node_or_null("../StageManager") as StageManager
	var phase := stage_manager.current_phase if stage_manager != null else 0
	var stage_number := stage_manager.current_stage if stage_manager != null else 0
	print(
		"Debug scenario '%s': phase %d, stage %d, %d weapons, stacked build: %s, monsters %.1fx, enemies get %s"
		% [
			scenario_title, phase, stage_number, weapon_names.size(),
			str(stacked_build), pending_monster_multiplier,
			enemy_item_name if not enemy_item_name.is_empty() else "nothing",
		]
	)


## Adds a "New arena" button to the pause menu. Each press rolls a new theme
## (and a new ground layout) and names the theme on the button.
func _install_arena_preview() -> void:
	if not arena_preview:
		return
	var pause_menu := get_node_or_null("../UI/PauseMenu")
	var arena := get_node_or_null("../Arena") as Arena
	if pause_menu == null or arena == null:
		push_warning("DebugScenarioSetup: no PauseMenu or Arena for the arena preview.")
		return
	var button := UiMenuButton.new()
	button.name = "NewArenaButton"
	button.text = "New arena"
	button.pressed.connect(func() -> void:
		var index := arena.randomize_theme()
		var themes: Array = GameConfig.section("world.arena").get("themes", [])
		if index >= 0:
			button.text = "New arena (%s)" % themes[index].get("name", index))
	(pause_menu.get_node("Control/VBoxContainer") as VBoxContainer).add_child(button)


## Two pause-menu buttons that skip the final boss to phase 2 or 3. The boss is
## looked up when a button is pressed, not now: it is still teleporting in.
func _install_boss_phase_buttons() -> void:
	if not boss_phase_buttons:
		return
	var pause_menu := get_node_or_null("../UI/PauseMenu")
	var stage_manager := get_node_or_null("../StageManager") as StageManager
	if pause_menu == null or stage_manager == null:
		push_warning("DebugScenarioSetup: no PauseMenu or StageManager for the boss phase buttons.")
		return
	for target_phase in [2, 3]:
		var button := UiMenuButton.new()
		button.name = "BossPhase%dButton" % target_phase
		button.text = "Boss: phase %d" % target_phase
		button.pressed.connect(skip_boss_to_phase.bind(stage_manager, target_phase))
		(pause_menu.get_node("Control/VBoxContainer") as VBoxContainer).add_child(button)


## Skips the live final boss to `target_phase`. Returns false when there is no
## boss (yet) to skip.
func skip_boss_to_phase(stage_manager: StageManager, target_phase: int) -> bool:
	var boss := stage_manager.boss_spawner.boss_instance
	if boss == null or not is_instance_valid(boss) or not (boss.behaviour is BossBrain):
		push_warning("DebugScenarioSetup: no final boss to skip yet - it may still be teleporting in.")
		return false
	(boss.behaviour as BossBrain).skip_to_phase(target_phase)
	return true
