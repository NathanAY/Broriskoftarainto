# res://src/Scenes/particles/tree_sprout.gd
#
# Where a fruit tree is about to grow: a green glow spreads over the ground,
# gold-veined roots creep out of the spot, gold sparks rise and leaves spiral
# in. At `duration` it emits `sprouted`, the spawner adds the tree, and the
# effect bursts (leaves thrown up and falling, a gold shower, a shockwave ring)
# while `grow_in()` pops the tree up out of the ground. Then it frees itself.
#
# The tree's cousin of `SpawnPortal`, but a script only: every emitter's
# material is built here per instance, so there is no shared sub-resource to
# duplicate. Leaves use `particle_leaf.png` and the sparks the ink-free sprites,
# because the inked particle art cannot be tinted (rule 3 in
# docs/systems/effects.md).
extends Node2D
class_name TreeSprout

## The moment the tree should appear, at the effect's position.
signal sprouted(at: Vector2)

const SPARK := preload("res://src/Assets/particles/particle_spark.png")
const LEAF := preload("res://src/Assets/particles/particle_leaf.png")

## Seconds the burst plays after the tree appears, before the node frees itself.
const BURST_TIME := 0.9
## Seconds the tree's grow-in pop takes.
const GROW_TIME := 0.45
## Ground shapes are ellipses this tall per unit of width: the floor is seen at an angle.
const GROUND_SQUASH := 0.42
const ROOT_COUNT := 7

@export var duration := 1.0
## Ground glow and root reach. The spawner passes half the tree's drawn width.
@export var radius := 70.0
@export var leaf_light := Color(0.55, 0.9, 0.3)
@export var leaf_dark := Color(0.18, 0.5, 0.14)
@export var gold := Color(1.0, 0.82, 0.32)
@export var ground_color := Color(0.4, 0.95, 0.35)

var _age := 0.0
var _sprouted := false
## A despawn: the bursts play at once and `_withering_tree` sinks into the ground.
var _withering := false
var _withering_tree: Enemy = null
## The tree's full-size scale and half height, captured the moment it starts to sink.
var _sink_base := Vector2.ONE
var _sink_half := 0.0
var _roots: Array[PackedVector2Array] = []
var _motes: GPUParticles2D
var _swirl: GPUParticles2D
var _leaf_burst: GPUParticles2D
var _gold_burst: GPUParticles2D


## Puts a sprout at `global_pos` under `parent` and returns it.
static func play(parent: Node, global_pos: Vector2, play_duration: float, sprout_radius: float) -> TreeSprout:
	var sprout := TreeSprout.new()
	sprout.duration = play_duration
	sprout.radius = sprout_radius
	parent.add_child(sprout)
	sprout.global_position = global_pos
	return sprout


## Pops `tree` up out of the ground: the art stretches up from its roots with an
## springy overshoot and settles exactly on the scale `Enemy._fit_sprite()` gave
## it. Written on the visual container, which nothing else animates, and bound
## to the tree so it dies with it.
static func grow_in(tree: Enemy) -> void:
	var visual := tree.visual
	var base := visual.scale
	var half_height := float(tree.sprite.texture.get_height()) * base.y * 0.5
	var step := func(k: float) -> void:
		if not is_instance_valid(visual):
			return
		visual.scale = base * Vector2(lerpf(0.55, 1.0, k), k)
		# Grow from the roots, not the middle: keep the art's bottom edge planted.
		visual.position.y = half_height * (1.0 - k)
	step.call(0.05)
	var tween := tree.create_tween()
	tween.tween_method(step, 0.05, 1.0, GROW_TIME) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# Remembered so a despawn can stop a grow that is still running. The tween
	# frees itself on finish, so drop the meta first.
	tween.finished.connect(func() -> void:
		if is_instance_valid(tree):
			tree.remove_meta("tree_grow_tween"))
	tree.set_meta("tree_grow_tween", tween)


## The spawn run backwards: `tree` sinks back into the ground while leaves and
## gold burst out of it, then the tree is freed. A tree that appeared but is
## still growing is stopped first, so it can leave cleanly at any age.
static func despawn(tree: Enemy) -> void:
	if not is_instance_valid(tree) or tree.is_queued_for_deletion() or tree.has_meta("tree_despawn"):
		return
	tree.set_meta("tree_despawn", true)
	if tree.has_meta("tree_grow_tween"):
		var grow: Variant = tree.get_meta("tree_grow_tween")
		if is_instance_valid(grow):
			(grow as Tween).kill()
		tree.remove_meta("tree_grow_tween")
	var parent := tree.get_parent()
	if parent == null:
		tree.queue_free()
		return
	# Harmless from this frame: out of the target group, hitboxes off, and the
	# dead latch set like a corpse, so a shot that lands during the sink cannot
	# fell it for loot or fire `on_death`.
	tree.remove_from_group("damageable")
	tree.health_node.is_dead = true
	tree.collisition_shape.set_deferred("disabled", true)
	var hitbox_shape := tree.get_node_or_null("Hitbox/CollisionShape2D") as CollisionShape2D
	if hitbox_shape != null:
		hitbox_shape.set_deferred("disabled", true)
	var sprout := TreeSprout.new()
	sprout._withering = true
	sprout._withering_tree = tree
	sprout.duration = GROW_TIME
	sprout.radius = tree.drawn_width() * 0.5
	sprout._sink_base = tree.visual.scale
	sprout._sink_half = float(tree.sprite.texture.get_height()) * sprout._sink_base.y * 0.5
	parent.add_child(sprout)
	sprout.global_position = tree.global_position
	# Before the tree, as in the spawn: the trunk draws over the ground glow.
	parent.move_child(sprout, tree.get_index())


## A wither owns its tree's lifetime: if the effect is cut short (a second
## `clear_trees()` frees every sprout), the tree must not be left behind.
func _exit_tree() -> void:
	if _withering and is_instance_valid(_withering_tree):
		_withering_tree.queue_free()
		_withering_tree = null


func _ready() -> void:
	_build_roots()
	_motes = _emitter(SPARK, 22, 0.7, true, 0)
	var motes_mat := _motes.process_material as ParticleProcessMaterial
	motes_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	motes_mat.emission_box_extents = Vector3(radius * 0.8, radius * 0.8 * GROUND_SQUASH, 0.0)
	motes_mat.direction = Vector3(0, -1, 0)
	motes_mat.spread = 20.0
	motes_mat.initial_velocity_min = 30.0
	motes_mat.initial_velocity_max = 80.0
	motes_mat.gravity = Vector3(0, -60, 0)
	motes_mat.scale_min = 0.3
	motes_mat.scale_max = 0.55
	motes_mat.color_ramp = _fade(gold, true)

	_swirl = _emitter(LEAF, 16, 0.6, false, 0)
	var swirl_mat := _swirl.process_material as ParticleProcessMaterial
	swirl_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	swirl_mat.emission_ring_axis = Vector3(0, 0, 1)
	swirl_mat.emission_ring_radius = radius * 1.5
	swirl_mat.emission_ring_inner_radius = radius * 1.2
	swirl_mat.emission_ring_height = 0.0
	# Travel = 0.5 * accel * lifetime^2, so the leaves reach the centre as they fade.
	var pull := -2.0 * radius * 1.35 / (_swirl.lifetime * _swirl.lifetime)
	swirl_mat.radial_accel_min = pull
	swirl_mat.radial_accel_max = pull
	swirl_mat.tangential_accel_min = 120.0
	swirl_mat.tangential_accel_max = 200.0
	swirl_mat.angle_min = 0.0
	swirl_mat.angle_max = 360.0
	swirl_mat.angular_velocity_min = -360.0
	swirl_mat.angular_velocity_max = 360.0
	swirl_mat.scale_min = 0.22
	swirl_mat.scale_max = 0.34
	swirl_mat.color_initial_ramp = _leaf_shades()
	swirl_mat.color_ramp = _fade(Color.WHITE, true)

	_leaf_burst = _emitter(LEAF, 38, BURST_TIME * 0.9, false, 1)
	var leaf_mat := _leaf_burst.process_material as ParticleProcessMaterial
	leaf_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	leaf_mat.emission_sphere_radius = radius * 0.35
	leaf_mat.direction = Vector3(0, -1, 0)
	leaf_mat.spread = 75.0
	leaf_mat.initial_velocity_min = 160.0
	leaf_mat.initial_velocity_max = 320.0
	leaf_mat.gravity = Vector3(0, 420, 0)
	leaf_mat.damping_min = 40.0
	leaf_mat.damping_max = 90.0
	leaf_mat.angle_min = 0.0
	leaf_mat.angle_max = 360.0
	leaf_mat.angular_velocity_min = -540.0
	leaf_mat.angular_velocity_max = 540.0
	leaf_mat.scale_min = 0.28
	leaf_mat.scale_max = 0.48
	leaf_mat.color_initial_ramp = _leaf_shades()
	leaf_mat.color_ramp = _fade(Color.WHITE, false)
	_one_shot(_leaf_burst)

	_gold_burst = _emitter(SPARK, 44, BURST_TIME * 0.8, true, 1)
	var gold_mat := _gold_burst.process_material as ParticleProcessMaterial
	gold_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	gold_mat.emission_sphere_radius = radius * 0.25
	gold_mat.direction = Vector3(0, -1, 0)
	gold_mat.spread = 60.0
	gold_mat.initial_velocity_min = 180.0
	gold_mat.initial_velocity_max = 360.0
	gold_mat.gravity = Vector3(0, 300, 0)
	gold_mat.damping_min = 20.0
	gold_mat.damping_max = 50.0
	gold_mat.scale_min = 0.4
	gold_mat.scale_max = 0.8
	gold_mat.color_ramp = _fade(gold, false)
	_one_shot(_gold_burst)

	_motes.emitting = true
	if _withering:
		# A despawn bursts on its first frame, while the tree sinks.
		_leaf_burst.emitting = true
		_gold_burst.emitting = true
	else:
		_swirl.emitting = true


func _process(delta: float) -> void:
	_age += delta
	if _withering:
		_sink(clampf(_age / maxf(duration, 0.001), 0.0, 1.0))
		if _age >= duration and is_instance_valid(_withering_tree):
			_withering_tree.queue_free()
			_withering_tree = null
		if _age >= duration + BURST_TIME:
			queue_free()
			return
		queue_redraw()
		return
	# Stop feeding the telegraph so its last particles finish by the sprout.
	if _age >= duration - _swirl.lifetime:
		_swirl.emitting = false
	if _age >= duration - _motes.lifetime:
		_motes.emitting = false
	if not _sprouted and _age >= duration:
		_sprouted = true
		_leaf_burst.emitting = true
		_gold_burst.emitting = true
		sprouted.emit(global_position)
	if _age >= duration + BURST_TIME:
		queue_free()
		return
	queue_redraw()


## Reverse of `grow_in`: as `progress` runs 0 -> 1 the art shrinks and drops until
## its bottom edge is at the roots, then the tree is freed.
func _sink(progress: float) -> void:
	if not is_instance_valid(_withering_tree):
		return
	var above_ground := 1.0 - progress
	var visual := _withering_tree.visual
	visual.scale = _sink_base * Vector2(lerpf(0.55, 1.0, above_ground), above_ground)
	visual.position.y = _sink_half * (1.0 - above_ground)


func _draw() -> void:
	if _withering:
		_draw_wither()
		return
	var grow := ease(clampf(_age / maxf(duration, 0.001), 0.0, 1.0), 0.4)
	var burst := clampf((_age - duration) / (BURST_TIME * 0.6), 0.0, 1.0)
	var fade := 1.0 - burst
	# Roots first, drawn already squashed, so the glow lies over their bases.
	for root in _roots:
		var shown := maxi(2, ceili(grow * root.size()))
		var part := root.slice(0, shown)
		draw_polyline(part, Color(leaf_dark, 0.9 * fade), 4.0, true)
		draw_polyline(part, Color(gold, 0.85 * fade), 1.5, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, GROUND_SQUASH))
	var r := radius * grow
	draw_circle(Vector2.ZERO, r, Color(ground_color, 0.16 * fade))
	draw_circle(Vector2.ZERO, r * 0.72, Color(ground_color, 0.22 * fade))
	draw_circle(Vector2.ZERO, r * 0.42, Color(ground_color.lightened(0.4), 0.3 * fade))
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, Color(gold, 0.7 * fade), 2.5, true)
	if _sprouted:
		# Shockwave ring racing out from the trunk, plus a short bright flash.
		draw_arc(Vector2.ZERO, radius * (0.6 + 1.4 * burst), 0.0, TAU, 64, Color(gold, fade), 3.0 + 7.0 * fade, true)
		draw_circle(Vector2.ZERO, radius * (0.6 + 0.8 * burst), Color(gold.lightened(0.5), 0.8 * fade * fade))
	draw_set_transform(Vector2.ZERO)


## The spawn telegraph collapsing: the roots pull back and the ground glow
## closes and fades over `duration`, while the tree sinks through it.
func _draw_wither() -> void:
	var close := clampf(_age / maxf(duration, 0.001), 0.0, 1.0)
	var fade := 1.0 - close
	for root in _roots:
		var shown := maxi(0, ceili((1.0 - close) * root.size()))
		if shown < 2:
			continue
		var part := root.slice(0, shown)
		draw_polyline(part, Color(leaf_dark, 0.9 * fade), 4.0, true)
		draw_polyline(part, Color(gold, 0.85 * fade), 1.5, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, GROUND_SQUASH))
	var r := radius * (1.0 - 0.35 * close)
	draw_circle(Vector2.ZERO, r, Color(ground_color, 0.16 * fade))
	draw_circle(Vector2.ZERO, r * 0.72, Color(ground_color, 0.22 * fade))
	draw_circle(Vector2.ZERO, r * 0.42, Color(ground_color.lightened(0.4), 0.3 * fade))
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, Color(gold, 0.7 * fade), 2.5, true)
	draw_set_transform(Vector2.ZERO)


## Wobbly root lines from the spot outward, pre-squashed onto the ground plane.
func _build_roots() -> void:
	for i in ROOT_COUNT:
		var angle := TAU * float(i) / ROOT_COUNT + randf_range(-0.3, 0.3)
		var length := radius * randf_range(0.75, 1.15)
		var dir := Vector2.RIGHT.rotated(angle)
		var side := dir.orthogonal()
		var phase := randf() * TAU
		var points := PackedVector2Array()
		for step in 9:
			var along := float(step) / 8.0
			var p := dir * length * along + side * sin(along * 7.0 + phase) * 6.0 * along
			points.append(Vector2(p.x, p.y * GROUND_SQUASH))
		_roots.append(points)


## A GPU emitter with its own material. Additive for the glowing sparks;
## leaves blend normally so their green holds on the tan floor.
## `local_coords` so the particles obey any scale on this node (rule 2).
func _emitter(texture: Texture2D, amount: int, lifetime: float, additive: bool, z: int) -> GPUParticles2D:
	var emitter := GPUParticles2D.new()
	emitter.texture = texture
	emitter.amount = amount
	emitter.lifetime = lifetime
	emitter.local_coords = true
	emitter.emitting = false
	emitter.z_index = z
	if additive:
		var blend := CanvasItemMaterial.new()
		blend.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		emitter.material = blend
	var mat := ParticleProcessMaterial.new()
	mat.particle_flag_disable_z = true
	mat.gravity = Vector3.ZERO
	emitter.process_material = mat
	add_child(emitter)
	return emitter


func _one_shot(emitter: GPUParticles2D) -> void:
	emitter.one_shot = true
	emitter.explosiveness = 1.0


## `color` fading in (optional) and out over a particle's life.
func _fade(color: Color, fade_in: bool) -> GradientTexture1D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(color, 0.0 if fade_in else 1.0))
	gradient.set_color(1, Color(color, 0.0))
	gradient.add_point(0.2 if fade_in else 0.6, color)
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	return texture


## Each leaf picks a random green between dark and light, so a burst is not one flat colour.
func _leaf_shades() -> GradientTexture1D:
	var gradient := Gradient.new()
	gradient.set_color(0, leaf_dark)
	gradient.set_color(1, leaf_light)
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	return texture
