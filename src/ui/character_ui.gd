# CharacterUI.gd
extends Control

@onready var items_container: GridContainer = $VBoxContainer/WeaponsAndItemsContainer/LeftContainer/LeftHBox/ItemsScroll/ItemsMargin/ItemsList
@onready var stats_tabs: TabContainer = $VBoxContainer/WeaponsAndItemsContainer/StatsContainer/StatsTabs
@onready var stats_container: VBoxContainer = $VBoxContainer/WeaponsAndItemsContainer/StatsContainer/StatsTabs/Stats/StatsList
@onready var modifiers_container: VBoxContainer = $VBoxContainer/WeaponsAndItemsContainer/StatsContainer/StatsTabs/Modifiers/ModifiersList
@onready var history_container: VBoxContainer = $"VBoxContainer/WeaponsAndItemsContainer/StatsContainer/StatsTabs/Run history/HistoryList"
@onready var weapons_container: GridContainer = $VBoxContainer/WeaponsAndItemsContainer/LeftContainer/LeftHBox/WeaponsScroll/WeaponsMargin/WeaponsList
@onready var weapons_label: Label = $VBoxContainer/WeaponsAndItemsContainer/LeftContainer/LeftHBox/WeaponsLabel
@onready var back_button: Button = $VBoxContainer/Footer/Close
@onready var tooltip: TooltipUi = $Tooltip

## Items and weapons are the same tile the character select grid uses, at the
## compact scale every gear grid shares.
const ICON_CARD_SCENE: PackedScene = preload("res://src/ui/IconCard.tscn")

var character: Character
var stats_node: Stats = null
var item_holder: ItemHolder = null
var weapon_holder: WeaponHolder = null
var value_labels: Dictionary = {}  # stat_name -> Label


func _ready() -> void:
    character = GlobalGameState.current_character
    if not character:
        push_error("CharacterUI: No character assigned! Set the 'character' export or call set_character(character).")
        return

    back_button.pressed.connect(_on_back_pressed)
    # Item and weapon events fire before every effect node is wired in some paths,
    # so the list is also rebuilt whenever the tab is opened.
    stats_tabs.tab_changed.connect(func(_tab: int): _update_modifiers())
    stats_tabs.tab_changed.connect(func(_tab: int): RunHistory.populate(history_container, character))
    RunHistory.populate(history_container, character)
    stats_node = character.get_node_or_null("Stats")
    item_holder = character.get_node_or_null("ItemHolder")
    weapon_holder = character.get_node_or_null("WeaponHolder")
    var em: EventManager = character.get_node_or_null("EventManager")

    # Setup stats UI and listeners
    if stats_node:
        _update_stats()
        if stats_node.has_signal("stat_changed"):
            stats_node.connect("stat_changed", Callable(self, "_on_stat_changed"))
        # also subscribe to character event manager if present (emits on_stat_changes)
        if em:
            em.subscribe("on_stat_changes", Callable(self, "_on_stat_changed_event"))

    # Setup items UI and listeners
    if item_holder:
        _update_items()
        if em:
            em.subscribe("on_item_added", Callable(self, "_on_item_added"))
            em.subscribe("on_item_removed", Callable(self, "_on_item_removed"))
    _update_modifiers()
    if weapon_holder:
        _update_weapons()
        em.subscribe("on_weapon_changes", Callable(self, "_on_weapon_changed"))


# --- utilities ---------------------------------------------------------------

func _clear_container(container: Node) -> void:
    # safe way to remove all children
    for child in container.get_children():
        child.queue_free()

# --- stats UI ---------------------------------------------------------------

func _update_stats() -> void:
    _clear_container(stats_container)
    value_labels.clear()
    if not stats_node:
        return

    if not stats_node.stats:
        return

    # Base stats plus modifier-only ones (armor), which are not in the base keys.
    for stat_name in stats_node.display_stat_names():
        var hbox = HBoxContainer.new()

        # Add Icon
        var icon_texture: Texture2D = Stats.get_stat_icon(stat_name)
        var icon_rect = TextureRect.new()
        icon_rect.texture = icon_texture
        icon_rect.custom_minimum_size = Vector2(24, 24)
        icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
        icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
        hbox.add_child(icon_rect)

        # Add Value Label
        var value_label = Label.new()
        var name_label = str(stat_name).capitalize()

        var val = stats_node.get_stat(stat_name)
        ItemTooltip.show_stat_row(value_label, name_label, stat_name, val)
        value_label.name = "value_" + str(stat_name)
        hbox.add_child(value_label)

        tooltip.bind_to_row_text(hbox, ItemTooltip.stat_hint(stat_name, stats_node), icon_texture)

        stats_container.add_child(hbox)

        value_labels[stat_name] = value_label


# Called when Stats emits its signal (stat_changed(stat_name, new_value))
func _on_stat_changed(event) -> void:
    var stat_name: String = event["stat_name"]
    var new_value: float = event["final_value"]
    var lbl = value_labels.get(stat_name, null)
    if lbl and stats_node.display_stat_names().has(stat_name):
        ItemTooltip.show_stat_row(lbl, str(stat_name).capitalize(), stat_name, new_value)
    else:
        # A row that is hidden at 0 (armor) appears and disappears with its
        # value, so it can only be added or removed by a full rebuild.
        _update_stats()

# Called when EventManager emits on_stat_changes(stat_name, value)
# LocalEventManager.callv passes positional args, so this function signature matches
func _on_stat_changed_event(event) -> void:
    _on_stat_changed(event)

# --- weapon UI ---------------------------------------------------------------

func _update_weapons() -> void:
    _fill_cards(weapons_container, weapon_holder.weapons if weapon_holder else [])
    if weapon_holder:
        weapons_label.text = weapon_holder.slots_title()
        for i in weapon_holder.free_slots():
            weapons_container.add_child(IconCard.make_empty_slot(IconCard.COMPACT_SCALE))

# Called when weapons emits its signal (weapon_changed(weapon_name, new_value))
func _on_weapon_changed(event) -> void:
    print("Character_ui, _on_weapon_changed", event)
    _update_weapons()
    _update_modifiers()


# --- items UI ---------------------------------------------------------------

func _update_items() -> void:
    _fill_cards(items_container, item_holder.items if item_holder else [])

# --- shared grid tiles ------------------------------------------------------

## One `IconCard` per resource in `container`, each wired to the shared tooltip.
## Items and weapons are the same tile, so both grids share this rather than
## growing a second hand-built cell.
func _fill_cards(container: Container, resources: Array) -> void:
    _clear_container(container)
    for resource in resources:
        _add_card(container, resource)


func _add_card(container: Container, resource: Resource) -> IconCard:
    var card: IconCard = ICON_CARD_SCENE.instantiate()
    # Scaled before the tree so the very first layout is already the compact one.
    card.apply_scale(IconCard.COMPACT_SCALE)
    container.add_child(card)
    card.set_display(resource)
    # Bound to the card rather than to a bare icon: the opaque tile is what makes
    # the whole cell hoverable, and its art is made click-through by set_icon.
    tooltip.bind_to_row(card, resource)
    return card

func _on_item_added(event: Dictionary) -> void:
    var entity = event.get("hold_owner")
    var item = event.get("item")
    # entity is the owner of the item; only update UI if it's the current character
    if entity != character:
        return
    _add_card(items_container, item)
    _update_modifiers()

func _on_item_removed(event: Dictionary) -> void:
    var entity = event.get("hold_owner")
    var _item = event.get("item")
    if entity != character:
        return
    _update_items()
    _update_modifiers()

# --- modifiers tab ----------------------------------------------------------

func _update_modifiers() -> void:
    ModifierSummary.populate(modifiers_container, character)


func _on_back_pressed():
    visible = false
    get_parent().get_node("Control").visible = true
