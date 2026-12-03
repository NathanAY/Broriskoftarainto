extends Interactable
class_name ItemSacrificeAltar

@export var altar_item: Item
var sacrifice_cost: int = 1
var sacrifice_count: int = 0

func add_item(item: Item):
    altar_item = item
    _update_menu_text()

func _ready():
    super._ready()
    interaction_menu.get_node("Button2").pressed.connect(_on_destroy_and_heal)

func _populate_menu(menu: Control):
    # The altar offers only its two buttons; the offering, cost and reward stay hidden.
    menu.get_node("Description").visible = false

    var sacrifice_button: Button = menu.get_node("Button")
    sacrifice_button.text = "'Enter' Sacrifice"

    var destroy_button: Button = menu.get_node("Button2")
    destroy_button.text = "'Tab' Destroy and heal"

func _update_menu_text():
    if interaction_menu:
        _populate_menu(interaction_menu)

func default_action():
    var character = get_tree().current_scene.get_node_or_null("Character")
    if not character:
        return
    var holder: ItemHolder = character.get_node_or_null("ItemHolder")
    if not holder:
        return
    if holder.items.size() < sacrifice_cost:
        push_warning("Not enough items to sacrifice!")
        return
    for i in range(sacrifice_cost):
        var random_item = holder.items.pick_random()
        holder.remove_item(random_item)
    holder.add_item(altar_item)
    sacrifice_count += 1
    sacrifice_cost = sacrifice_count + 1

func cancel_action():
    _on_destroy_and_heal()

func _on_destroy_and_heal():
    _heal_character_to_full()
    queue_free()
