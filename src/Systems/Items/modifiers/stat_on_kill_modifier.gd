extends BaseModifier
class_name StatOnKillModifier

@export var display_name: String = "Stat On Kill"
@export var trigger_event: String = "on_kill"
@export var target_stat: String = "health"
@export var add_amount: float = 1.0

func get_tooltip_stats() -> String:
    var stat_label := target_stat.replace("_", " ")
    if not stat_label.is_empty():
        stat_label = stat_label.substr(0, 1).to_upper() + stat_label.substr(1)
    return "%s%% chance per kill to gain %s %s per stack" % [
        str(snappedf(proc_chance() * 100.0, 0.1)),
        ItemTooltip.format_stat_delta(target_stat, add_amount),
        stat_label]

## Chance per kill that the gain pays out (`stat_on_kill.proc_chance`). Stacks scale the gain, not the chance.
func proc_chance() -> float:
    return float(GameConfig.section("modifiers.stat_on_kill").get("proc_chance", 0.05))

## Generation-time hook (called by ItemFactory): roll a random stat from the
## Stats table so generated items cover different options (health on kill,
## movement_speed on kill, ...). The amount comes from the same
## `items.generation.stat_overrides` roll a stat item uses, so a base-0 economy
## or leach stat gets its configured value instead of a bare 1.0 (100%).
## Context: {"rng": RandomNumberGenerator, "stats": Dictionary}.
## Returns true when this instance was mutated (factory repacks it).
func randomize_for_generation(context: Dictionary) -> bool:
    var available: Dictionary = context.get("stats", {})
    if available.is_empty():
        return false
    var rng: RandomNumberGenerator = context.get("rng")
    var overrides: Dictionary = context.get(
        "stat_overrides",
        GameConfig.section("items.generation").get("stat_overrides", {}))
    var stat_names: Array = available.keys()
    var chosen: String = str(stat_names[rng.randi_range(0, stat_names.size() - 1)]) if rng != null else str(stat_names.pick_random())
    target_stat = chosen
    add_amount = ItemFactory.roll_stat_flat(chosen, float(available.get(chosen, 0.0)), rng, overrides)
    return true

## Suffix so generated items with different stats are distinguishable
## (e.g. "Stat On Kill Modifier (movement_speed)").
func get_generation_suffix() -> String:
    if target_stat.is_empty():
        return ""
    return " (%s)" % target_stat

func attachEventManager(em: Node):
    _cache_holder(em)
    event_manager.subscribe(trigger_event, Callable(self, "_on_event"))

func _on_event(_event: Dictionary):
    if not stats:
        return
    if not stats.stats.has(target_stat):
        return
    if randf() >= proc_chance():
        return
    var total = add_amount * _active_stacks()
    stats.set_base_stat(target_stat, float(stats.stats.get(target_stat)) + total)
    RunHistory.record(holder, display_name, target_stat, total)
