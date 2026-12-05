extends ItemDisplayPanel
class_name ShopItemCard

## Shop card: the shared `ItemDisplayPanel` header/body, plus a price plate and
## two action buttons. Display is set via set_item_display(); button wiring is
## done by ShopMenu so buy/lock and take/sell logic stays in one place.

const HOVER_BORDER := Color(0.976471, 0.729412, 0.313726, 1)
const WEAPON_BORDER := Color(0.905882, 0.494118, 0.156863, 1)
const LOCKED_BORDER := Color(0.360784, 0.690196, 0.909804, 1)
const HOVER_MODULATE := Color(1.06, 1.06, 1.06, 1)
const REST_MODULATE := Color(1, 1, 1, 1)
const UNAFFORDABLE_MODULATE := Color(0.55, 0.55, 0.6, 1)

const FADE_OUT_TIME := 0.15

## The bonus cards shown beside a weapon offer while it is hovered.
const SET_BONUSES_SCENE: PackedScene = preload("res://src/ui/WeaponSetBonuses.tscn")
const RARITY_BONUSES_SCENE: PackedScene = preload("res://src/ui/WeaponRarityBonuses.tscn")

@onready var price_plate: PanelContainer = $Margin/VBox/PricePlate
@onready var price_label: Label = $Margin/VBox/PricePlate/PriceLabel
@onready var primary_button: Button = $Margin/VBox/Buttons/PrimaryButton
@onready var secondary_button: Button = $Margin/VBox/Buttons/SecondaryButton

var price: int = 0
var money: float = 0.0
## The shop's stats-panel tooltip. Set by ShopMenu; a hovered stat line shows its hint here.
var stat_tooltip: TooltipUi = null

var _locked: bool = false
var _affordable: bool = true
var _hovered: bool = false
var _resolving: bool = false
var _set_bonuses: WeaponSetBonuses = null
var _rarity_bonuses: WeaponRarityBonuses = null
## The scene's name colour, restored when a rare offer is replaced by a common one.
var _default_name_color: Color = Color.WHITE


func _ready() -> void:
    super()
    _default_name_color = name_label.get_theme_color("font_color")
    mouse_entered.connect(func() -> void:
        _hovered = true
        _refresh_border()
        _show_bonus_panels())
    mouse_exited.connect(func() -> void:
        _hovered = false
        _refresh_border()
        _hide_bonus_panels())
    info_label.meta_hover_started.connect(_on_stat_line_hovered)
    info_label.meta_hover_ended.connect(_on_stat_line_left)
    # The bonus cards are siblings in the shop's CanvasLayer, so they have to be
    # freed with the offer they belong to.
    tree_exiting.connect(_free_bonus_panels)


## A stat line is a `[url]` link named after its stat. Hover shows the same hint
## the stats panel shows for that stat.
func _on_stat_line_hovered(stat: Variant) -> void:
    if stat_tooltip == null:
        return
    var stat_name := str(stat)
    stat_tooltip.show_text(ItemTooltip.stat_hint(stat_name, holder_stats), Stats.get_stat_icon(stat_name))


func _on_stat_line_left(_stat: Variant) -> void:
    if stat_tooltip != null:
        stat_tooltip.hide_tooltip()


## Card-specific alias so existing callers keep their vocabulary.
func set_item_display(p_item: Resource) -> void:
    set_resource(p_item)


func _on_resource_changed() -> void:
    _refresh_border()
    # Above common, the name wears the rarity colour as well as the border, so
    # the rarity still reads while the border shows hover or lock.
    if _is_rare():
        name_label.add_theme_color_override("font_color", BaseWeapon.RARITY_COLORS[item.rarity])
    else:
        name_label.add_theme_color_override("font_color", _default_name_color)
    if _hovered:
        _show_bonus_panels()
    else:
        _hide_bonus_panels()


func _is_rare() -> bool:
    return (item is BaseWeapon or item is Item) and item.rarity != BaseWeapon.Rarity.COMMON


## Price shown in the plate above the buttons. Purely visual; the label text
## on the buttons is owned by ShopMenu.
func set_price(value: int) -> void:
    price = value
    var noun := "coin" if value == 1 else "coins"
    price_label.text = "%d %s" % [value, noun]
    _refresh_price_hint()


## The player's current money. Only used to explain an unaffordable price.
func set_money(value: float) -> void:
    money = value
    _refresh_price_hint()


func set_locked(locked: bool) -> void:
    _locked = locked
    _refresh_border()


func set_affordable(affordable: bool) -> void:
    _affordable = affordable
    primary_button.disabled = not affordable
    _refresh_price_hint()
    _refresh_border()


## Fades the card out and frees it. Used when an offer is bought, taken or
## sold so the row does not snap shut.
func fade_out_and_free() -> void:
    _resolving = true
    _hide_bonus_panels()
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    var tween := create_tween()
    tween.tween_property(self, "modulate:a", 0.0, FADE_OUT_TIME)
    tween.tween_callback(queue_free)


## True once this card has been taken/sold/bought. The node is still alive
## during the fade-out tween, so callers that count "live" offers must not
## count a card that is already being resolved.
func is_resolving() -> bool:
    return _resolving


## Shows both companion cards for a hovered weapon offer.
func _show_bonus_panels() -> void:
    _show_set_bonuses()
    _show_rarity_bonuses()


func _hide_bonus_panels() -> void:
    _hide_set_bonuses()
    _hide_rarity_bonuses()


## Shows the full set-bonus card beside a weapon offer while it is hovered.
## Non-weapon offers hide it.
func _show_set_bonuses() -> void:
    if not (item is BaseWeapon):
        _hide_set_bonuses()
        return
    var weapon: BaseWeapon = item
    var holder := ItemTooltip.weapon_holder(weapon, holder_stats)
    var counts := holder.class_counts() if holder != null else {}
    var panel := _ensure_set_bonuses()
    if panel != null and panel.show_for(weapon, counts):
        ItemDisplayPanel.place_beside(panel, get_global_rect())


## Shows the rarity-trait card, under the set-bonus card when both are visible.
func _show_rarity_bonuses() -> void:
    if not (item is BaseWeapon):
        _hide_rarity_bonuses()
        return
    var panel := _ensure_rarity_bonuses()
    if panel != null and panel.show_for(item as BaseWeapon):
        _position_rarity_bonuses()


func _hide_set_bonuses() -> void:
    if _set_bonuses != null and is_instance_valid(_set_bonuses):
        _set_bonuses.visible = false


func _hide_rarity_bonuses() -> void:
    if _rarity_bonuses != null and is_instance_valid(_rarity_bonuses):
        _rarity_bonuses.visible = false


## Built lazily on the first weapon hover: a shop card is instantiated while its
## own row is still setting up children, where adding a sibling is rejected.
func _ensure_set_bonuses() -> WeaponSetBonuses:
    if _set_bonuses != null and is_instance_valid(_set_bonuses):
        return _set_bonuses
    var overlay := _overlay_parent()
    if overlay == null:
        return null
    _set_bonuses = SET_BONUSES_SCENE.instantiate()
    _set_bonuses.name = "WeaponSetBonuses"
    overlay.add_child(_set_bonuses)
    # The set card grows after its text is measured, so the rarity card below it
    # has to follow that change rather than stay where it was first placed.
    _set_bonuses.minimum_size_changed.connect(_position_rarity_bonuses)
    return _set_bonuses


func _ensure_rarity_bonuses() -> WeaponRarityBonuses:
    if _rarity_bonuses != null and is_instance_valid(_rarity_bonuses):
        return _rarity_bonuses
    var overlay := _overlay_parent()
    if overlay == null:
        return null
    _rarity_bonuses = RARITY_BONUSES_SCENE.instantiate()
    _rarity_bonuses.name = "WeaponRarityBonuses"
    overlay.add_child(_rarity_bonuses)
    _rarity_bonuses.minimum_size_changed.connect(_position_rarity_bonuses)
    return _rarity_bonuses


## The rarity card sits under the set-bonus card, or beside the offer when the
## weapon has no set tiers. `place_below` flips it above rather than off screen.
func _position_rarity_bonuses() -> void:
    if _rarity_bonuses == null or not is_instance_valid(_rarity_bonuses) or not _rarity_bonuses.visible:
        return
    if _set_bonuses != null and is_instance_valid(_set_bonuses) and _set_bonuses.visible:
        ItemDisplayPanel.place_below(_rarity_bonuses, _set_bonuses.get_global_rect())
    else:
        ItemDisplayPanel.place_beside(_rarity_bonuses, get_global_rect())


## The first CanvasLayer above this card (the ShopMenu), so the card floats over
## the offer row instead of taking a slot in it.
func _overlay_parent() -> Node:
    var node := get_parent()
    while node != null:
        if node is CanvasLayer:
            return node
        node = node.get_parent()
    return get_tree().current_scene if get_tree() != null else null


func _free_bonus_panels() -> void:
    _free_set_bonuses()
    _free_rarity_bonuses()


func _free_set_bonuses() -> void:
    if _set_bonuses != null and is_instance_valid(_set_bonuses):
        _set_bonuses.queue_free()
    _set_bonuses = null


func _free_rarity_bonuses() -> void:
    if _rarity_bonuses != null and is_instance_valid(_rarity_bonuses):
        _rarity_bonuses.queue_free()
    _rarity_bonuses = null


func _refresh_price_hint() -> void:
    if price <= 0:
        price_label.tooltip_text = ""
    elif _affordable:
        price_label.tooltip_text = "Costs %d money." % price
    else:
        price_label.tooltip_text = "Costs %d money, you only have %d." % [price, int(money)]


func _refresh_border() -> void:
    var color := PANEL_BORDER
    if _locked:
        color = LOCKED_BORDER
    elif _hovered:
        color = HOVER_BORDER
    elif _is_rare():
        color = BaseWeapon.RARITY_COLORS[item.rarity]
    elif is_weapon:
        color = WEAPON_BORDER
    _apply_panel_style(color)

    if not _affordable:
        modulate = UNAFFORDABLE_MODULATE
    elif _hovered:
        modulate = HOVER_MODULATE
    else:
        modulate = REST_MODULATE
