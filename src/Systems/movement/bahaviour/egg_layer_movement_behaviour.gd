# An egg layer: it never chases. It wanders between arena points that keep its
# distance from the target, turns away when the target gets closer than
# `egg_layer.keep_away`, and every `egg_layer.egg_interval` seconds stops briefly
# and drops an egg. It never has more than `egg_layer.max_eggs` of its own eggs
# alive, so a build that hunts it faces a few eggs and one that ignores it a
# growing number of hatchlings.
extends MovementBehaviour
class_name EggLayerMovementBehaviour

## The egg it drops (`EnemyEgg.tscn`). Set on the behaviour's scene node.
@export var egg_scene: PackedScene

## How far from itself a new wander point may be picked when there is no arena.
const FALLBACK_WANDER_RADIUS := 600.0
## Wander tries before giving up and taking the last candidate.
const WANDER_TRIES := 8

var _goal: Vector2 = Vector2.ZERO
var _has_goal: bool = false
var _since_egg: float = 0.0
var _pause_left: float = 0.0
var _eggs: Array[Node] = []


func process_movement(creature_self: CharacterBody2D, delta: float) -> void:
    var node = creature_self.target
    if not node:
        return
    if _pause_left > 0.0:
        _pause_left -= delta
        creature_self.velocity = Vector2.ZERO
        creature_self.anim_player.play("idle")
        if _pause_left <= 0.0:
            _lay_egg(creature_self)
        return
    _since_egg += delta
    if _since_egg >= _config("egg_interval", 5.0) and _live_egg_count() < int(_config("max_eggs", 3)):
        _since_egg = 0.0
        _pause_left = _config("lay_pause", 0.6)
        return
    var to_target: Vector2 = node.global_position - creature_self.global_position
    if to_target.length() < _config("keep_away", 450.0):
        # Too close: run directly away and forget the old goal.
        _has_goal = false
        _move(creature_self, -to_target.normalized())
        return
    if not _has_goal or creature_self.global_position.distance_to(_goal) < 20.0:
        _goal = _pick_goal(creature_self, node)
        _has_goal = true
    _move(creature_self, (_goal - creature_self.global_position).normalized())


func _move(creature_self: CharacterBody2D, direction: Vector2) -> void:
    creature_self.velocity = direction * creature_self.stats.get_movement_speed_px()
    creature_self.anim_player.play("move")
    creature_self.sprite.flip_h = direction.x < 0


## A random arena point at least `keep_away` from the target.
func _pick_goal(creature_self: CharacterBody2D, target: Node) -> Vector2:
    var arena := creature_self.get_tree().get_first_node_in_group("arena") as Arena
    var keep_away: float = _config("keep_away", 450.0)
    var goal := creature_self.global_position
    for _i in WANDER_TRIES:
        var angle := randf_range(0.0, TAU)
        goal = creature_self.global_position + Vector2(cos(angle), sin(angle)) * randf_range(0.5, 1.0) * FALLBACK_WANDER_RADIUS
        if arena != null:
            goal = arena.clamp_to_arena(goal, creature_self.body_radius())
        if goal.distance_to(target.global_position) >= keep_away:
            break
    return goal


func _live_egg_count() -> int:
    # A freed egg is no longer a `Node` to the typed lambda, so filter() would
    # throw on it and drop the still-live eggs too. Loop and test validity first.
    var live: Array[Node] = []
    for egg in _eggs:
        if is_instance_valid(egg) and egg.is_in_group("enemies"):
            live.append(egg)
    _eggs.assign(live)
    return _eggs.size()


func _lay_egg(creature_self: CharacterBody2D) -> void:
    var container := creature_self.get_parent()
    if egg_scene == null or container == null:
        return
    var egg := egg_scene.instantiate() as Enemy
    egg.global_position = creature_self.global_position
    var egg_stats := egg.get_node_or_null("Stats") as Stats
    if egg_stats != null:
        egg_stats.set_base_stat("health", _config("egg_health", 6.0))
    EnemySpawner.apply_damage_dealt_multiplier(egg)
    egg.set_target_position(creature_self.target)
    container.add_child(egg)
    _eggs.append(egg)


func _config(key: String, fallback: float) -> float:
    return float(GameConfig.section("enemies.egg_layer").get(key, fallback))
