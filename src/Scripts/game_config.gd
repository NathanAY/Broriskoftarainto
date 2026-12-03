class_name GameConfig
## Reads `res://game_config.json`, the one file for hand-tuned game numbers.
## Parsed once per run; what each key means is in `docs/systems/game_config.md`.

const PATH: String = "res://game_config.json"

static var _data: Dictionary = {}
static var _loaded: bool = false


## One block of the file by dotted path, e.g. `section("items.generation")` or the
## top-level `section("economy")`. Empty when the file or any step of the path is
## missing, so callers keep their own defaults. The returned Dictionary is the live
## one, not a copy.
static func section(path: String) -> Dictionary:
    if not _loaded:
        _loaded = true
        var parsed = JSON.parse_string(FileAccess.get_file_as_string(PATH))
        if parsed is Dictionary:
            _data = parsed
        else:
            push_warning("GameConfig: %s is missing or is not valid JSON, using defaults" % PATH)
    var block = _data
    for step in path.split("."):
        if not block is Dictionary:
            return {}
        block = block.get(step, {})
    if block is Dictionary:
        return block
    return {}
