extends BaseModifier
## The Artificer's signature. His weapons deal no damage of their own
## (`WeaponHolder.weapons_deal_no_damage`), so item effects are his only damage.
## Weapons still fire and still hit, so on_hit listeners (Spinning Shurikens, life
## leech) keep working. Character-only: it is never offered in the shop.


func attachEventManager(em: Node):
	_cache_holder(em)
	_set_holder_flag(true)


func detach() -> void:
	_set_holder_flag(false)
	super.detach()


func _set_holder_flag(on: bool) -> void:
	var weapon_holder := _weapon_holder()
	if weapon_holder:
		weapon_holder.weapons_deal_no_damage = on


func _weapon_holder() -> WeaponHolder:
	if not is_instance_valid(holder):
		return null
	return holder.get_node_or_null("WeaponHolder") as WeaponHolder
