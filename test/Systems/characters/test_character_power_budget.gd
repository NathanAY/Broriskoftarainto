# Structural checks on every character's starting kit.
#
# The old WB_solo / EHP bands were removed: a single number per character cannot
# see what makes a character play differently (the Miner's mine disabling his
# weapons, the Soldier's slowness drawing more hits). Character balance is judged
# by playtesting; see docs/systems/balance.md §5.
class_name CharacterPowerBudgetTest
extends GdUnitTestSuite

const CHARACTERS_DIR := "res://src/Assets/character"


func test_every_character_starts_armed() -> void:
	for path in _character_paths():
		var data: CharacterData = load(path)
		assert_bool(data.starting_weapons.size() >= 1).override_failure_message(
			"%s starts with no weapon" % data.display_name).is_true()


# ---------------- no two characters are the same kit ----------------

func test_characters_have_distinct_kits() -> void:
	var seen := {}
	for path in _character_paths():
		var data: CharacterData = load(path)
		var signature := _signature(data)
		assert_bool(seen.has(signature)).override_failure_message(
			"%s has the same kit as %s" % [data.display_name, seen.get(signature, "")]).is_false()
		seen[signature] = data.display_name


# ---------------- helpers ----------------

func _character_paths() -> PackedStringArray:
	var paths := PackedStringArray()
	_collect(CHARACTERS_DIR, paths)
	return paths


func _collect(dir_path: String, out: PackedStringArray) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		var full := dir_path.path_join(entry)
		if dir.current_is_dir():
			if not entry.begins_with("."):
				_collect(full, out)
		elif entry.ends_with(".tres"):
			out.append(full)
		entry = dir.get_next()
	dir.list_dir_end()


func _signature(data: CharacterData) -> String:
	var parts := PackedStringArray()
	var keys: Array = data.base_stats.keys()
	keys.sort()
	for key in keys:
		parts.append("%s=%s" % [key, str(data.base_stats[key])])
	for weapon in data.starting_weapons:
		parts.append("weapon=%s" % weapon.name)
	for item in data.starting_items:
		parts.append("item=%s" % item.name)
	for mod in data.modifiers:
		if mod is Dictionary:
			var mod_keys: Array = mod.keys()
			mod_keys.sort()
			for key in mod_keys:
				parts.append("mod=%s:%s" % [key, str(mod[key])])
	return "|".join(parts)
