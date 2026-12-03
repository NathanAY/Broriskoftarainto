extends BaseModifier

## When the holder takes a hit that lands, a ring of needles flies out. Each needle is an
## item-effect projectile, so it hits the first enemy in its path. See docs/plans/modifier-ideas.md §19.

@export var display_name: String = "Needle Explosion"

var modifier_meta := "spawned_by_NeedleExplosionModifier"
var ignore_groups: Array = []
## Seconds until the burst can fire again. Ticks down in `_process`.
var _cooldown_left := 0.0
## Built on the first needle and shared by every later one: the texture lookup, the
## sprite scale and the collision shape do not change from needle to needle.
var _texture: Texture2D
var _sprite_scale := Vector2.ONE
var _shape: CircleShape2D


func attachEventManager(em: EventManager):
	_cache_holder(em)
	ignore_groups = holder.get_groups().filter(func(g): return g != "damageable")
	_subscribe("after_take_damage", Callable(self, "_on_after_take_damage"))


func get_tooltip_stats() -> String:
	# Godot's format strings have no %g, so the multiple is written with str().
	return "Fires %d needles in a ring when you take a hit (+%d per extra stack), at most once every %.1f s.\nEach needle deals %sx item damage, plus %d%% of your armor." % [
		_setting_int("needles_base", 3), _setting_int("needles_per_stack", 3),
		_setting("cooldown", 1.0), str(_damage_fraction()), roundi(_armor_ratio() * 100.0)]


func crit_section() -> String:
	return "modifiers.needle_explosion"


## Share of `item_damage` each needle deals; the tooltip turns it into a number.
func tooltip_item_damage_fraction() -> float:
	return _damage_fraction()


## Share of the holder's armor each needle adds to its damage; the card adds it to the final number.
func tooltip_item_armor_ratio() -> float:
	return _armor_ratio()


func _process(delta: float) -> void:
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)


func _on_after_take_damage(event: Dictionary) -> void:
	if _cooldown_left > 0.0 or stats == null:
		return
	_cooldown_left = _setting("cooldown", 1.0)
	var count := _setting_int("needles_base", 3) + _setting_int("needles_per_stack", 3) * (_active_stacks() - 1)
	# Read the holder's stats now, not when the needles spawn: the damage is the hit's, the moment it lands.
	var armor := maxf(stats.get_stat("armor"), 0.0)
	var damage := (stats.get_stat("item_damage") + armor * _armor_ratio()) * _damage_fraction() * stats.get_stat("damage")
	for i in count:
		call_deferred("_spawn_needle", WeaponHolder.slot_angle(i, count), damage, Damage.causes_of(event["damage_context"]))


func _spawn_needle(angle: float, damage: float, causes: Array[BaseModifier]) -> void:
	if not is_instance_valid(holder):
		return
	var needle := Projectile.new()
	# The same physics layers as the lightning bolt, so the needle meets enemies.
	needle.collision_layer = 5
	needle.collision_mask = 7
	_ensure_needle_assets()
	var sprite := Sprite2D.new()
	sprite.texture = _texture
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.scale = _sprite_scale
	needle.add_child(sprite)
	var shape := CollisionShape2D.new()
	shape.shape = _shape
	needle.add_child(shape)
	needle.damage = damage
	needle.base_speed = int(_setting("needle_speed", 1100.0))
	needle.life_time = _setting("needle_life_time", 1.0)
	needle.ignore_groups = ignore_groups
	needle.attachEventManager(event_manager)
	needle.item_effect = self
	needle.causes = causes
	needle.set_meta(modifier_meta, true)
	needle.global_position = holder.global_position
	var world: Node = get_tree().current_scene if get_tree().current_scene else get_tree().root
	world.add_child(needle)
	needle.set_direction(Vector2.RIGHT.rotated(angle))


## The art is authored larger than it is drawn, so it is scaled here, not re-exported
## smaller. The sprite sets mipmaps so the minified texture does not shimmer.
func _ensure_needle_assets() -> void:
	if _shape != null:
		return
	_texture = load(_setting_text("needle_texture")) as Texture2D
	_sprite_scale = Vector2.ONE * (_setting("needle_length", 64.0) / _texture.get_width())
	_shape = CircleShape2D.new()
	_shape.radius = _setting("needle_radius", 6.0)


func _armor_ratio() -> float:
	return _setting("armor_ratio", 0.5)


func _damage_fraction() -> float:
	return _setting("damage_fraction", 2.0)


func _setting(key: String, fallback: float) -> float:
	return float(GameConfig.section("modifiers.needle_explosion").get(key, fallback))


func _setting_int(key: String, fallback: int) -> int:
	return int(GameConfig.section("modifiers.needle_explosion").get(key, fallback))


func _setting_text(key: String) -> String:
	return str(GameConfig.section("modifiers.needle_explosion").get(key, ""))
