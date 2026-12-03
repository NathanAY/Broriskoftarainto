# A territorial enemy: calm and slow until the target steps inside
# `territorial_giant.aggro_radius`, then it chases. It only calms again once the
# target has stayed beyond `leash_radius` for `calm_down_time` seconds, so a
# player who stepped in by mistake can get out by committing to run.
#
# When the wave's spawning stops, a calm one burrows away and frees itself with
# no death event (no reward), because an enemy the player is meant to avoid
# would otherwise hold the wave open forever (`StageManager` ends a wave when
# the enemy container is empty). An angry one calms down first.
extends MovementBehaviour
class_name TerritorialMovementBehaviour

enum State { CALM, ANGRY, BURROW }

var state: int = State.CALM

var _ring: TerritoryRing = null
var _goal: Vector2 = Vector2.ZERO
var _has_goal: bool = false
var _beyond_leash_for: float = 0.0
var _burrow_left: float = 0.0


func process_movement(creature_self: CharacterBody2D, delta: float) -> void:
	var node = creature_self.target
	if not node:
		return
	_ensure_ring(creature_self)
	if state == State.BURROW:
		_burrow(creature_self, delta)
		return
	var distance: float = creature_self.global_position.distance_to(node.global_position)
	if state == State.CALM:
		if distance <= _config("aggro_radius", 350.0):
			_enter_angry()
		elif _wave_is_over(creature_self):
			_start_burrow(creature_self)
			return
	if state == State.ANGRY:
		_beyond_leash_for = _beyond_leash_for + delta if distance > _config("leash_radius", 550.0) else 0.0
		if _beyond_leash_for >= _config("calm_down_time", 2.0):
			state = State.CALM
			_has_goal = false
			_update_ring_color()
	if state == State.ANGRY:
		_chase(creature_self, node)
	else:
		_wander(creature_self)


func _enter_angry() -> void:
	state = State.ANGRY
	_beyond_leash_for = 0.0
	_update_ring_color()


func _chase(creature_self: CharacterBody2D, node: Node) -> void:
	var direction: Vector2 = (node.global_position - creature_self.global_position).normalized()
	_move(creature_self, direction, _config("angry_speed_scale", 1.0))


func _wander(creature_self: CharacterBody2D) -> void:
	if not _has_goal or creature_self.global_position.distance_to(_goal) < 20.0:
		_goal = _pick_goal(creature_self)
		_has_goal = true
	_move(creature_self, (_goal - creature_self.global_position).normalized(), _config("calm_speed_scale", 0.3))


## Scales are of the movement-speed stat, which `Enemy` also clamps to, so a
## scale above 1 gains nothing.
func _move(creature_self: CharacterBody2D, direction: Vector2, speed_scale: float) -> void:
	creature_self.velocity = direction * creature_self.stats.get_movement_speed_px() * speed_scale
	creature_self.anim_player.play("move")
	creature_self.sprite.flip_h = direction.x < 0


func _pick_goal(creature_self: CharacterBody2D) -> Vector2:
	var angle := randf_range(0.0, TAU)
	var goal: Vector2 = creature_self.global_position + Vector2(cos(angle), sin(angle)) * _config("wander_radius", 250.0)
	var arena := creature_self.get_tree().get_first_node_in_group("arena") as Arena
	return arena.clamp_to_arena(goal, creature_self.body_radius()) if arena != null else goal


## True once the enemy spawner has stopped. No spawner means no wave to end.
func _wave_is_over(creature_self: CharacterBody2D) -> bool:
	var spawner := creature_self.get_tree().get_first_node_in_group("enemy_spawner") as EnemySpawner
	return spawner != null and not spawner.spawn_active


func _start_burrow(creature_self: CharacterBody2D) -> void:
	state = State.BURROW
	_burrow_left = _config("burrow_time", 1.0)
	creature_self.velocity = Vector2.ZERO
	creature_self.anim_player.play("idle")
	# Out of the world at once: it can no longer be targeted or hit, and a kill
	# during the sink would pay a reward for an enemy that was leaving anyway.
	creature_self.remove_from_group("damageable")
	creature_self.remove_from_group("enemies")
	creature_self.call_deferred("_disable_colision")
	if _ring != null:
		_ring.queue_free()
		_ring = null
	var visual := creature_self.get_node_or_null("Node2D") as Node2D
	if visual != null:
		var tween := creature_self.create_tween().set_parallel(true)
		tween.tween_property(visual, "scale:y", 0.0, _burrow_left)
		tween.tween_property(visual, "modulate:a", 0.0, _burrow_left)


func _burrow(creature_self: CharacterBody2D, delta: float) -> void:
	creature_self.velocity = Vector2.ZERO
	_burrow_left -= delta
	if _burrow_left <= 0.0:
		creature_self.queue_free()


func _ensure_ring(creature_self: CharacterBody2D) -> void:
	if _ring != null or state == State.BURROW:
		return
	_ring = TerritoryRing.new()
	_ring.radius = _config("aggro_radius", 350.0)
	creature_self.add_child(_ring)
	_update_ring_color()


func _update_ring_color() -> void:
	if _ring != null:
		_ring.color = Color(1, 0.2, 0.15, 0.4) if state == State.ANGRY else Color(1, 0.8, 0.3, 0.25)


func _config(key: String, fallback: float) -> float:
	return float(GameConfig.section("enemies.territorial_giant").get(key, fallback))
