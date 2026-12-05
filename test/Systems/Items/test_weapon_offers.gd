## Shop weapon offers favour what the player already carries: a held copy
## weighs more, a weapon sharing a class with a held one weighs a little more,
## and a held weapon's offer can take a combinable copy's rarity.
class_name WeaponOffersTest
extends GdUnitTestSuite

const FACTORY_SCENE := "res://src/Systems/Items/ItemFactory.tscn"
const PISTOL := "res://src/Resources/weapons/Pistol.tres"
const DEATH_AURA := "res://src/Resources/weapons/DeathAura.tres"
const SEED: int = 20261205
const BATCH: int = 400


func _factory() -> ItemFactory:
	var factory: ItemFactory = load(FACTORY_SCENE).instantiate()
	add_child(factory)
	factory.rng.seed = SEED
	return factory


func _holder() -> WeaponHolder:
	return auto_free(WeaponHolder.new())


## A held weapon instance at `rarity`. The holder only reads `weapons` for the
## weighting, so it needs no Stats or tree to count as held.
func _held(resource_path: String, rarity: int = BaseWeapon.Rarity.COMMON) -> BaseWeapon:
	var weapon: BaseWeapon = (load(resource_path) as BaseWeapon).duplicate()
	weapon.rarity = rarity as BaseWeapon.Rarity
	return weapon


## Every offer `BATCH` draws makes, keyed by weapon name.
func _offer_counts(factory: ItemFactory, holder: WeaponHolder) -> Dictionary:
	var counts := {}
	for i in BATCH:
		var weapon := factory.get_random_weapon(holder)
		assert_object(weapon).is_not_null()
		if weapon == null:
			continue
		counts[weapon.name] = counts.get(weapon.name, 0) + 1
	return counts


func test_a_held_weapon_is_offered_more_often_and_unheld_ones_still_appear() -> void:
	var factory := _factory()
	var holder := _holder()
	holder.weapons.append(_held(PISTOL))

	var counts := _offer_counts(factory, holder)

	# Pistol is the only held weapon, so it carries the per-copy and per-class
	# weight; DeathAura shares no class with it.
	assert_int(counts.get("Pistol", 0)).is_greater(counts.get("DeathAura", 0))
	assert_int(counts.get("DeathAura", 0)).is_greater(0)
	collect_orphan_node_details()


func test_a_class_neighbour_is_likelier_than_an_unrelated_weapon() -> void:
	var factory := _factory()
	var holder := _holder()
	holder.weapons.append(_held(PISTOL))

	var counts := _offer_counts(factory, holder)

	# SMG shares Firearm with the Pistol, Fist shares Precision; DeathAura
	# shares nothing, so it keeps the base weight.
	assert_int(counts.get("SMG", 0)).is_greater(counts.get("DeathAura", 0))
	assert_int(counts.get("Fist", 0)).is_greater(counts.get("DeathAura", 0))
	collect_orphan_node_details()


func test_a_held_offer_takes_a_combinable_copy_rarity() -> void:
	var factory := _factory()
	factory.weapon_offer_config["match_rarity_chance"] = 1.0
	var holder := _holder()
	holder.weapons.append(_held(PISTOL, BaseWeapon.Rarity.UNCOMMON))

	var saw_pistol := false
	for i in BATCH:
		var weapon := factory.get_random_weapon(holder)
		if weapon == null or weapon.name != "Pistol":
			continue
		saw_pistol = true
		assert_int(weapon.rarity).is_equal(BaseWeapon.Rarity.UNCOMMON)
	assert_bool(saw_pistol).is_true()
	collect_orphan_node_details()


func test_a_legendary_copy_does_not_match_because_it_cannot_combine() -> void:
	var factory := _factory()
	factory.weapon_offer_config["match_rarity_chance"] = 1.0
	var holder := _holder()
	holder.weapons.append(_held(PISTOL, BaseWeapon.Rarity.LEGENDARY))

	# There is no combinable copy, so the rarity is still a plain roll and must
	# not be pinned to the held legendary one.
	var seen := {}
	for i in BATCH:
		var weapon := factory.get_random_weapon(holder)
		if weapon == null or weapon.name != "Pistol":
			continue
		seen[weapon.rarity] = true
	assert_int(seen.size()).is_greater(1)
	collect_orphan_node_details()


func test_a_holder_that_refuses_melee_weapons_is_never_offered_one() -> void:
	var factory := _factory()
	var holder := _holder()
	holder.ranged_only = true

	var saw_weapon := false
	for i in BATCH:
		var weapon := factory.get_random_weapon(holder)
		if weapon == null:
			continue
		saw_weapon = true
		assert_bool(weapon is ProjectileWeapon).override_failure_message(
			"a ranged-only holder was offered %s" % weapon.name).is_true()
	assert_bool(saw_weapon).is_true()
	collect_orphan_node_details()
