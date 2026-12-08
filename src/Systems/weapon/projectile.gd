extends Area2D
class_name Projectile

## The red rim that marks a shot as an enemy's, so it cannot be mistaken for the
## player's own projectile. Assigned by `set_enemy_outline`.
const ENEMY_OUTLINE_SHADER := preload("res://src/Systems/weapon/enemy_projectile_outline.gdshader")

## One material for every enemy shot. Its uniforms never vary per projectile, so
## rebuilding it per shot would only allocate, and distinct material resources
## split the 2D renderer's batches (same texture + same material batches into one
## draw). Built lazily so the shader is first touched when an enemy fires.
static var _enemy_rim: ShaderMaterial

var pierce_left: int = 0   # how many enemies it can pass through
var properties := {}       # scalable dictionary for future (bounce, chain, etc.)
var base_speed = 1050
var direction = Vector2.ZERO
var life_time = 3
## Seconds since the projectile entered the tree.
var age := 0.0
@export var damage: float = 0
## One random clip plays for every hit this projectile lands, on top of the
## source weapon's own hit sound. Empty plays nothing.
@export var hit_sounds: Array[AudioStream] = []

var event_manager: EventManager = null
# The weapon resource that fired this projectile (null for pickups/spawned by modifiers).
var source_weapon: Object = null
# The item effect whose own damage this projectile is (reflect), credited and crit-rolled
# as that item. Null for weapon shots.
var item_effect: BaseModifier = null
# The modifiers whose hits led to this shot (see DamageContext.causes).
var causes: Array[BaseModifier] = []
# groups to ignore (friendly fire)
var ignore_groups: Array = []
# Optional target (only used by homing behaviors)
var target: Node = null

func _ready():
    connect("body_entered", Callable(self, "_on_area_entered"))
    if base_speed > 10000:       
        var stretch = 1.0 + float(base_speed) / 500
        scale.x = scale.x * stretch # elongate along X axis
        return
    if base_speed > 800:       
        var stretch = 1.0 + float(base_speed) / 5000
        scale.x = scale.x * stretch # elongate along X axis
        return

func attachEventManager(em: Node):
    event_manager = em

## Gives the sprite a red rim so a hostile shot reads as hostile at a glance.
## `ProjectileWeapon.spawn_projectile` calls this when the shooter is in the
## `enemies` group. The final boss builds its coins by hand and never calls it,
## so the coin art stays untouched.
func set_enemy_outline() -> void:
    var sprite := get_node_or_null("Sprite2D") as Sprite2D
    if sprite == null:
        return
    if _enemy_rim == null:
        _enemy_rim = ShaderMaterial.new()
        _enemy_rim.shader = ENEMY_OUTLINE_SHADER
    sprite.material = _enemy_rim

func set_ignore_groups(groups: Array):
    ignore_groups = groups

func set_properties(dict: Dictionary) -> void:
    properties = dict.duplicate()
    pierce_left = properties.get("pierce", 0)

func _physics_process(delta):
    # A projectile that hits nothing is removed after `life_time` seconds. A counter here
    # replaces a Timer node per shot; it follows `Engine.time_scale` like the Timer did.
    age += delta
    if age >= life_time:
        queue_free()
        return
    if direction != Vector2.ZERO:
        global_position += direction * base_speed * delta

func set_direction(target_direction: Vector2):
    direction = target_direction.normalized()
    if not event_manager:
        print("Projectile.gd: no event_manager")
    rotation = direction.angle()

# ✅ new method for assigning a target (used by homing behaviors or effects)
func set_target(t: Node):
    target = t

func _on_area_entered(body):
    for group in ignore_groups:
        if body.is_in_group(group):
            return
    
    if has_meta("ignore_enemy") and get_meta("ignore_enemy"):
        var ignore_enemy: Node = get_meta("ignore_enemy")
        if body == ignore_enemy:
            print("Projectile ignoring enemy:", body.name)
            return
    if body.has_node("Health"):
        do_damage(body)
    else:
        print("Enemy has no Health node!")
    if pierce_left > 0:
        pierce_left -= 1
    else:
        # Let behaviors handle bounce / chain / etc.
        for child in get_children():
            if child.has_method("on_projectile_hit") and child.on_projectile_hit(body):
                return  # ✅ behavior decided what to do (bounce, chain, etc.)
        queue_free()

func do_damage(body):
    var ctx = DamageContext.new()
    ctx.source = self
    ctx.target = body
    ctx.base_amount = damage
    ctx.final_amount = damage
    ctx.weapon = source_weapon as BaseWeapon
    # The item may be removed while its shot is in flight.
    ctx.item_effect = item_effect if is_instance_valid(item_effect) else null
    ctx.causes = causes
    ctx.tags.append("projectile")
    SoundManager.play_random(hit_sounds, [], -20, 0)
    # Pickups and modifier-spawned projectiles have no source weapon.
    if ctx.weapon:
        ctx.weapon.play_hit_sound()
    elif hit_sounds.is_empty():
        BaseWeapon.play_default_hit_sound(false)
    # The shooter's bus is freed when the shooter dies, and this projectile can
    # still land after that. Hit without a bus rather than pass a freed object.
    var bus: EventManager = event_manager if is_instance_valid(event_manager) else null
    if Damage.deal(ctx, bus) and ctx.is_crit:
        if ctx.weapon:
            ctx.weapon.play_hit_sound_crit()
        else:
            BaseWeapon.play_default_hit_sound(true)
