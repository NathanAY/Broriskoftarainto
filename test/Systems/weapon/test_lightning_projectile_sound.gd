## The lightning projectile carries its own hit sounds (it is spawned by modifiers,
## so there is no source weapon to supply one) and queues one per landed hit.
class_name LightningProjectileSoundTest
extends GdUnitTestSuite

const LIGHTNING := "res://src/Systems/weapon/LightningProjectile.tscn"


func before_test() -> void:
    SoundTestSupport.release_all_players()


func test_scene_has_every_cut_clip() -> void:
    var projectile: Projectile = load(LIGHTNING).instantiate()
    var clips := 0
    for file in DirAccess.get_files_at("res://src/Assets/sounds/lightning"):
        if file.ends_with(".wav"):
            clips += 1
    assert_int(projectile.hit_sounds.size()).is_equal(clips)
    projectile.free()


func test_a_hit_queues_one_of_its_sounds() -> void:
    var runner := scene_runner("res://test/TestScene.tscn")
    var test_scene := runner.scene()
    get_tree().current_scene = test_scene
    var character: Character = test_scene.get_node("Character")

    var projectile: Projectile = load(LIGHTNING).instantiate()
    projectile.damage = 1.0
    SoundManager.sounds_to_play.clear()

    projectile.do_damage(character)

    assert_int(SoundManager.sounds_to_play.size()).is_equal(1)
    assert_bool(projectile.hit_sounds.has(SoundManager.sounds_to_play[0][SoundManager.SOUND])).is_true()
    SoundManager.sounds_to_play.clear()
    projectile.free()
    test_scene.free()


func test_projectile_without_hit_sounds_stays_silent() -> void:
    var runner := scene_runner("res://test/TestScene.tscn")
    var test_scene := runner.scene()
    get_tree().current_scene = test_scene
    var character: Character = test_scene.get_node("Character")

    var projectile := Projectile.new()
    projectile.damage = 1.0
    SoundManager.sounds_to_play.clear()

    projectile.do_damage(character)

    assert_int(SoundManager.sounds_to_play.size()).is_equal(0)
    projectile.free()
    test_scene.free()
