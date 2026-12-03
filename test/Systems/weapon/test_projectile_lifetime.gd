## A projectile that hits nothing removes itself after `life_time` seconds.
class_name ProjectileLifetimeTest
extends GdUnitTestSuite


func _projectile_with_life(seconds: float) -> Projectile:
	var projectile := Projectile.new()
	projectile.life_time = seconds
	add_child(projectile)
	return projectile


## Frames are 1/60 s under the runner's fixed step, so the waits are derived from the
## lifetime under test rather than pinned to a balance number.
@warning_ignore("redundant_await")
func test_projectile_is_freed_only_after_its_life_time_has_passed() -> void:
	var projectile := _projectile_with_life(1.0)

	await get_tree().create_timer(0.5).timeout
	assert_bool(is_instance_valid(projectile) and not projectile.is_queued_for_deletion()).is_true()

	await get_tree().create_timer(0.7).timeout
	assert_bool(is_instance_valid(projectile) and not projectile.is_queued_for_deletion()).is_false()


func test_projectile_no_longer_owns_a_timer_node() -> void:
	var projectile := auto_free(_projectile_with_life(5.0)) as Projectile

	assert_array(projectile.find_children("*", "Timer", true, false)).is_empty()
