# ItemPickup.gd
extends Interactable

@export var item: Item

func _ready():
    super._ready()
    var menu = interaction_menu
    menu.get_node("Button").pressed.connect(_on_pickup)
    menu.get_node("Button2").pressed.connect(_on_destroy_and_heal)

func _populate_menu(menu: Control):
    # A dropped item offers only its two buttons; its stats and modifiers stay hidden.
    menu.get_node("Description").visible = false

    var pickup_button: Button = menu.get_node("Button")
    pickup_button.text = "'Enter' Pick up"

    var destroy_button: Button = menu.get_node("Button2")
    destroy_button.text = "'Tab' Destroy and heal"

func default_action():
    _on_pickup()

func cancel_action():
    _on_destroy_and_heal()

func _on_pickup():
    var character = get_tree().current_scene.get_node_or_null("Character")
    if character:
        var holder = character.get_node_or_null("ItemHolder")
        if holder:
            holder.add_item(item)
    queue_free()

func _on_destroy_and_heal():
    _heal_character_to_full()
    queue_free()
