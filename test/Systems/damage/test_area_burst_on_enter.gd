# The death burst: the damage source behind an enemy that detonates when it
# dies. It is an optional child on the enemy scene, and it fires once, when
# the enemy dies.
#
# The blast is a group scan over "damageable", not a physics overlap: the enemy
# that died has just left the group, so the corpse is not a target and
# everything else standing in the radius is.
class_name AreaBurstOnEnterTest
extends GdUnitTestSuite

const ENEMY_SCENE := "res://src/Systems/enemies/Enemy.tscn"
const BURST_SCENE := "res://src/Systems/damage/AreaBurstOnEnter.tscn"
const TOADSTINKER_SCENE := "res://src/Systems/enemies/EnemyToadstinker.tscn"
const BURST_PACKED := "res://src/Scenes/particles/explosion_burst.tscn"

## Blast damage the burst deals.
const BLAST_DAMAGE := 25.0

var _root: Node2D = null


func after_test() -> void:
    if is_instance_valid(_root):
        _root.free()


## An enemy that carries a death burst.
func _spawn_bursting_enemy(blast_radius: float = 0.5) -> Enemy:
    _root = Node2D.new()
    _root.name = "World"
    add_child(_root)
    var enemy: Enemy = load(ENEMY_SCENE).instantiate()
    _root.add_child(enemy)
    var burst: AreaBurstOnEnter = load(BURST_SCENE).instantiate()
    burst.blast_radius = blast_radius
    burst.blast_damage = BLAST_DAMAGE
    enemy.add_child(burst)
    return enemy


func _kill(enemy: Enemy) -> void:
    var health := enemy.get_node("Health") as Health
    var ctx := DamageContext.new()
    ctx.source = enemy
    ctx.target = enemy
    ctx.base_amount = 1000.0
    ctx.final_amount = 1000.0
    ctx.tags.append("melee")
    health.apply_damage(ctx)


func test_the_burst_hits_a_damageable_inside_the_radius() -> void:
    var enemy := _spawn_bursting_enemy()
    var health := DamageableBody.spawn(_root, Vector2(50, 0))

    _kill(enemy)

    assert_float(health.current_health).override_failure_message(
        "the death burst did not hit a damageable standing inside its radius"
    ).is_equal(100.0 - BLAST_DAMAGE * Damage.enemy_damage_multiplier())


func test_the_burst_misses_a_damageable_outside_the_radius() -> void:
    var enemy := _spawn_bursting_enemy()
    var health := DamageableBody.spawn(_root, Vector2(2000, 0))

    _kill(enemy)

    assert_float(health.current_health).override_failure_message(
        "the death burst hit a damageable standing outside its radius"
    ).is_equal(100.0)


func test_the_burst_ignores_a_body_that_is_not_damageable() -> void:
    var enemy := _spawn_bursting_enemy()
    var health := DamageableBody.spawn(_root, Vector2(50, 0), 100.0, false)

    _kill(enemy)

    assert_float(health.current_health).override_failure_message(
        "the death burst hit a body that is not in the damageable group"
    ).is_equal(100.0)


func test_the_burst_fires_only_once() -> void:
    var enemy := _spawn_bursting_enemy()
    var health := DamageableBody.spawn(_root, Vector2(50, 0))

    _kill(enemy)
    var after_first := health.current_health

    # A duplicate death event must not blast a second time.
    var ctx := DamageContext.new()
    ctx.source = enemy
    ctx.target = enemy
    ctx.base_amount = 1000.0
    ctx.final_amount = 1000.0
    (enemy.get_node("EventManager") as EventManager).emit_event(
        "on_death", {"self": enemy, "damage_context": ctx})

    assert_float(health.current_health).is_equal(after_first)


func test_a_delayed_burst_waits_then_hits_and_draws_the_blast() -> void:
    var enemy := _spawn_bursting_enemy()
    var burst := enemy.get_node("AreaBurstOnEnter") as AreaBurstOnEnter
    burst.detonation_delay = 0.2
    var expected_radius := burst.get_radius_px()
    var health := DamageableBody.spawn(_root, Vector2(50, 0))

    _kill(enemy)
    await get_tree().process_frame

    assert_float(health.current_health).override_failure_message(
        "the delayed burst hit before its delay elapsed"
    ).is_equal(100.0)

    await get_tree().create_timer(0.4).timeout

    assert_float(health.current_health).override_failure_message(
        "the delayed burst never hit after its delay"
    ).is_equal(100.0 - BLAST_DAMAGE * Damage.enemy_damage_multiplier())
    var visuals := _root.get_children().filter(func(n): return n is ExplosionBurst)
    assert_int(visuals.size()).override_failure_message("no blast visual was drawn").is_equal(1)
    assert_float((visuals[0] as ExplosionBurst).radius).is_equal(expected_radius)


## The delay is telegraphed: a fuse burns while the player can still step out,
## and leaves with the blast.
func test_a_delayed_burst_shows_a_fuse_until_it_detonates() -> void:
    var enemy := _spawn_bursting_enemy()
    var burst := enemy.get_node("AreaBurstOnEnter") as AreaBurstOnEnter
    burst.detonation_delay = 0.2

    _kill(enemy)
    await get_tree().process_frame

    var fuses := _fuses()
    assert_int(fuses.size()).override_failure_message("the delay was not telegraphed").is_equal(1)
    var fuse := fuses[0] as DetonationFuse
    assert_float(fuse.duration).is_equal(burst.detonation_delay)

    await get_tree().create_timer(0.4).timeout
    await get_tree().process_frame

    assert_int(_fuses().size()).override_failure_message(
        "the fuse outlived the blast"
    ).is_equal(0)


## The Toadstinker's blast is mixed louder than an item's `Explosion`. Its burst
## names its own config section, so raising it leaves every other blast alone.
func test_the_toadstinker_blast_is_louder_than_an_item_explosion() -> void:
    SoundTestSupport.release_all_players()
    SoundManager.sounds_to_play.clear()
    _root = Node2D.new()
    _root.name = "World"
    add_child(_root)
    var toad: Enemy = load(TOADSTINKER_SCENE).instantiate()
    _root.add_child(toad)
    (toad.get_node("AreaBurstOnEnter") as AreaBurstOnEnter).detonation_delay = 0.0

    _kill(toad)

    var blasts := SoundManager.sounds_to_play.filter(
        func(e): return ExplosionBurst.BLAST_SOUNDS.has(e[SoundManager.SOUND]))
    assert_int(blasts.size()).override_failure_message("the Toadstinker queued no blast sound").is_equal(1)
    var toad_db: float = blasts[0][SoundManager.VOLUME]
    SoundManager.sounds_to_play.clear()

    var item_burst: ExplosionBurst = load(BURST_PACKED).instantiate()
    _root.add_child(item_burst)
    var item_db: float = SoundManager.sounds_to_play[0][SoundManager.VOLUME]
    SoundManager.sounds_to_play.clear()

    assert_float(toad_db).override_failure_message(
        "the Toadstinker's blast is no louder than an item explosion").is_greater(item_db)


func test_an_instant_burst_shows_no_fuse() -> void:
    var enemy := _spawn_bursting_enemy()

    _kill(enemy)
    await get_tree().process_frame

    assert_int(_fuses().size()).is_equal(0)


## The real danger path: the shipped Toadstinker delays its blast past its own
## death animation, so the corpse (and its event bus, the only attacker
## `Damage.deal` could read) is gone by the time it goes off. The blast must still
## land at the same halved strength an instant one does - scaling itself, since
## there is no attacker left to key off.
func test_a_burst_that_outlives_its_corpse_still_lands_the_scaled_damage() -> void:
    var enemy := _spawn_bursting_enemy()
    var burst := enemy.get_node("AreaBurstOnEnter") as AreaBurstOnEnter
    # Longer than the enemy's ~0.7s death animation, so the corpse is freed first.
    burst.detonation_delay = 1.2
    var health := DamageableBody.spawn(_root, Vector2(50, 0))

    _kill(enemy)
    await get_tree().create_timer(1.6).timeout

    assert_bool(is_instance_valid(enemy)).override_failure_message(
        "the corpse outlived the delay, so this is not the path the Toadstinker takes").is_false()
    assert_float(health.current_health).override_failure_message(
        "a blast after its corpse was freed landed at full strength"
    ).is_equal(100.0 - BLAST_DAMAGE * Damage.enemy_damage_multiplier())


func _fuses() -> Array[Node]:
    # find_children's type filter does not match script class names.
    return _root.find_children("*", "", true, false).filter(
        func(n: Node) -> bool: return n is DetonationFuse and not n.is_queued_for_deletion())
