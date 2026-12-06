extends PanelContainer
class_name ItemDisplayPanel

## Base panel for any UI that displays an item / weapon / character resource:
## an icon + name header, a tone-colored body of stat rows, and nothing else.
##
## `ShopItemCard` and `TooltipUi` both extend this. It owns the parts that
## would otherwise be copy-pasted:
##   - the palette (positive / negative / neutral / muted / heading)
##   - turning `ItemTooltip.card_rows()` into BBCode
##   - building the icon for an Item or a BaseWeapon
##   - `set_mouse_ignore()` recursion
##
## Subclasses add their own chrome (price plate, buttons, hover following) and
## override `_on_resource_changed()` when they need to react to a new resource.

# --- shared palette ---------------------------------------------------------

const COLOR_POSITIVE := Color(0.478431, 0.870588, 0.478431, 1)
const COLOR_NEGATIVE := Color(0.952941, 0.443137, 0.443137, 1)
const COLOR_NEUTRAL := Color(0.784314, 0.803922, 0.847059, 1)
const COLOR_MUTED := Color(0.588235, 0.615686, 0.678431, 1)
const COLOR_HEADING := Color(1, 0.827451, 0.352941, 1)

const PANEL_BG := Color(0.14902, 0.160784, 0.196078, 1)
const PANEL_BORDER := Color(0.278431, 0.301961, 0.352941, 1)
const PANEL_SHADOW := Color(0, 0, 0, 0.298039)
const PANEL_RADIUS := 8

## Inline stat icon size in a body line. The source art is ~100-180px square,
## so the scale is set here rather than left at its natural size.
const STAT_ICON_PX := 20

@onready var icon_holder: CenterContainer = $Margin/VBox/Header/IconPlate/IconHolder
@onready var icon_plate: PanelContainer = $Margin/VBox/Header/IconPlate
@onready var name_label: Label = $Margin/VBox/Header/NameBox/NameLabel
@onready var type_badge: Label = $Margin/VBox/Header/NameBox/TypeBadge
## The weapon's class line, under the name and the "WEAPON" badge: "Firearm 3/4
## · Precision 1/2". Hidden for items and characters.
@onready var class_label: Label = $Margin/VBox/Header/NameBox/ClassLabel
@onready var info_scroll: ScrollContainer = $Margin/VBox/InfoScroll
@onready var info_label: RichTextLabel = $Margin/VBox/InfoScroll/InfoLabel
@onready var separator: HSeparator = $Margin/VBox/Separator

var item: Resource = null
var is_weapon: bool = false
## Whose stats a weapon's final "(16)" values use. Set by the shop for offers,
## which are not equipped and so carry no Stats of their own.
var holder_stats: Stats = null


func _ready() -> void:
    _apply_panel_style(PANEL_BORDER)
    # Stat lines are links only so hover can find them; they must not look like links.
    info_label.meta_underlined = false
    # Inline stat icons are source-resolution art minified to `STAT_ICON_PX`.
    # Without mipmapped sampling the ink outline aliases into noise at that size.
    info_label.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


## Turns the body into a content-hugging block instead of a scroll area.
## A ScrollContainer reports a zero minimum size on a scrolling axis, which
## collapses the body when the panel sizes itself to its content. Disabling
## scrolling makes it report the label's real height instead. Used by the
## tooltip; the card keeps its scrollable body because it has a fixed height.
func hug_body_content() -> void:
    info_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    info_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED


## Fills the header and body from a resource. Safe to call with `null` to clear.
func set_resource(resource: Resource) -> void:
    item = resource
    is_weapon = resource is BaseWeapon
    _clear_icon()
    type_badge.visible = is_weapon
    _update_class_label(resource)
    if resource == null:
        name_label.text = ""
        info_label.text = ""
        _on_resource_changed()
        return

    name_label.text = display_name(resource)
    icon_plate.visible = true
    separator.visible = true
    _add_icon(make_icon(resource, _icon_size()))
    refresh_body()
    _on_resource_changed()


## Puts the weapon's class line under the name, where it reads as part of the
## header rather than as another stat row. The counts come from the holder the
## weapon belongs to; a card with no holder (a preview) shows the tags alone.
func _update_class_label(resource: Resource) -> void:
    if class_label == null:
        return
    if not (resource is BaseWeapon):
        class_label.visible = false
        class_label.text = ""
        return
    var weapon: BaseWeapon = resource
    var holder := ItemTooltip.weapon_holder(weapon, holder_stats)
    var counts := holder.class_counts() if holder != null else {}
    class_label.text = WeaponClasses.header_text(weapon, counts, holder != null)
    class_label.visible = not class_label.text.is_empty()


## Rebuilds only the stat body, e.g. after the holder's stats changed.
func refresh_body() -> void:
    if item == null:
        return
    info_label.text = build_bbcode(ItemTooltip.card_rows(item, holder_stats), item)


## Override in subclasses to react to a new resource (borders, badges...).
## Called at the end of set_resource(), including for `null`.
func _on_resource_changed() -> void:
    pass


## The square the icon is built for. The base size matches the shop card's
## 64px plate; a subclass with a larger plate overrides this so its art is not
## stranded in the corner.
func _icon_size() -> Vector2:
    return ItemIconGenerator.BASE_SIZE


# --- static helpers ---------------------------------------------------------

## Human-readable name for a resource. Item resources carry raw ids like
## "Buff projectile_speed_multiplier", so they are humanized.
static func display_name(resource: Resource) -> String:
    if resource == null:
        return ""
    # CharacterData spells it `display_name`; without this branch the generic
    # check below fails and the header renders the .tres path.
    if resource is CharacterData:
        return str((resource as CharacterData).display_name)
    if "name" in resource:
        return ItemTooltip.humanize_effect_name(str(resource.name))
    return str(resource)


## Builds the icon Control for an Item, a BaseWeapon or a CharacterData.
## Falls back to the default weapon sprite / default modifier icon.
## `icon_size` is the square the art fills: a caller whose plate is a different
## size (the compact `IconCard` tile) passes its own so the art is not stranded
## in the corner of a larger box.
static func make_icon(resource: Resource, icon_size: Vector2 = ItemIconGenerator.BASE_SIZE) -> Control:
    if resource is CharacterData:
        # The character's portrait is the same layered body + face stack the
        # in-world rig draws, never one baked `_icon.png`.
        return CharacterSprites.make_icon(resource as CharacterData, icon_size)
    if resource is BaseWeapon:
        return _make_weapon_icon(resource as BaseWeapon, icon_size)
    if resource is Item:
        return ItemIconGenerator.generate_icon(resource as Item, icon_size)
    var container := Control.new()
    container.custom_minimum_size = icon_size
    return container


## A square icon holder holding one texture, centred and aspect-preserved.
## `plate_size` must match the plate it is dropped into, otherwise the holder's
## minimum size grows the plate past its intended scale. Not named `size`
## because that would shadow `Control.size`.
static func make_texture_icon(texture: Texture2D, plate_size: Vector2 = ItemIconGenerator.BASE_SIZE) -> Control:
    var container := Control.new()
    container.custom_minimum_size = plate_size
    var rect := ItemIconGenerator.make_icon_rect(texture)
    rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    container.add_child(rect)
    return container


static func _make_weapon_icon(weapon: BaseWeapon, icon_size: Vector2 = ItemIconGenerator.BASE_SIZE) -> Control:
    var texture: Texture2D = weapon.sprite if weapon.sprite else load("res://src/Assets/weapons/_default.png")
    return make_texture_icon(texture, icon_size)


## Renders card rows as BBCode. The name row is skipped because it is already
## in the header. Resources with no structured rows (e.g. CharacterData) fall
## back to the flat tooltip lines so nothing renders blank.
static func build_bbcode(rows: Array, resource: Resource = null) -> String:
    var parts := PackedStringArray()
    for row in rows:
        var typed: ItemCardRow = row
        if typed.kind == ItemCardRow.Kind.NAME:
            continue
        parts.append(_row_bbcode(typed))
    if parts.is_empty() and resource != null:
        return "\n".join(ItemTooltip.tooltip_lines(resource))
    return "\n".join(parts)


static func _row_bbcode(row: ItemCardRow) -> String:
    match row.kind:
        ItemCardRow.Kind.FLAVOR:
            return "[i][color=#%s]%s[/color][/i]" % [COLOR_MUTED.to_html(false), row.text]
        ItemCardRow.Kind.EFFECT:
            return "[color=#%s]%s[/color]" % [effect_tone_color(row.tone).to_html(false), row.text]
        _:
            var body := "[color=#%s]%s[/color]" % [tone_color(row.tone).to_html(false), _display_with_icon(row)]
            # A stat line links to its stat so hovering it can show that stat's hint.
            if row.kind == ItemCardRow.Kind.STAT and not row.stat_name.is_empty():
                return "[url=%s]%s[/url]" % [row.stat_name, body]
            return body


## A value row with its stat icon between the number and the name:
## "+1.5 [Melee Damage icon] Melee Damage". Rows without an icon fall back to
## their plain display text.
static func _display_with_icon(row: ItemCardRow) -> String:
    var shown := row.value_bbcode if not row.value_bbcode.is_empty() else row.value
    var icon := inline_icon(row.icon)
    if icon.is_empty():
        return row.to_display(shown)
    if shown.is_empty():
        return icon + row.to_display(shown)
    return "%s%s %s" % [shown, icon, row.label]


## A stat icon as inline BBCode, or "" for no icon. Shared with the weapon
## scaling text so its percentages carry the same icons stat rows do.
static func inline_icon(icon: Texture2D) -> String:
    if icon == null or icon.resource_path.is_empty():
        return ""
    return "[img=%dx%d]%s[/img]" % [STAT_ICON_PX, STAT_ICON_PX, icon.resource_path]


## Gold is the *neutral* effect colour, so a plain effect line keeps the
## heading gold while a modifier that declares itself a COST (life drain, ...)
## overrides it with the tone colour. Same split as `tone_color`, but with gold
## standing in for neutral.
static func effect_tone_color(tone: int) -> Color:
    if tone == ItemCardRow.Tone.NEUTRAL:
        return COLOR_HEADING
    return tone_color(tone)


static func tone_color(tone: int) -> Color:
    match tone:
        ItemCardRow.Tone.POSITIVE:
            return COLOR_POSITIVE
        ItemCardRow.Tone.NEGATIVE:
            return COLOR_NEGATIVE
        ItemCardRow.Tone.MUTED:
            return COLOR_MUTED
        _:
            return COLOR_NEUTRAL


## Places `panel` beside `anchor` (a card's global rect), to the right when it
## fits and to the left otherwise, clamped inside the viewport. Shared by the
## tooltip and the shop offer card so their set-bonus cards sit the same way.
static func place_beside(panel: Control, anchor: Rect2) -> void:
    if panel == null:
        return
    var viewport_size := panel.get_viewport_rect().size
    var gap := 16.0
    var pos := anchor.position + Vector2(anchor.size.x + gap, 0.0)
    if pos.x + panel.size.x > viewport_size.x:
        pos.x = anchor.position.x - panel.size.x - gap
    pos.x = maxf(pos.x, 0.0)
    pos.y = clampf(pos.y, 0.0, maxf(viewport_size.y - panel.size.y, 0.0))
    panel.global_position = pos


## Places `panel` under `above`, flipping it above when it would run off the
## bottom. Used by the second companion card (rarity bonuses) so the two never
## cover each other.
static func place_below(panel: Control, above: Rect2) -> void:
    if panel == null:
        return
    var viewport_size := panel.get_viewport_rect().size
    var gap := 8.0
    var pos := Vector2(above.position.x, above.position.y + above.size.y + gap)
    if pos.y + panel.size.y > viewport_size.y:
        pos.y = above.position.y - panel.size.y - gap
    pos.x = maxf(pos.x, 0.0)
    pos.y = maxf(pos.y, 0.0)
    panel.global_position = pos


## Makes a node tree click-through so the row that owns the tooltip keeps
## receiving the hover.
static func set_mouse_ignore(node: Node) -> void:
    if node is Control:
        (node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
    for child in node.get_children():
        set_mouse_ignore(child)


# --- panel styling ----------------------------------------------------------

## The shared card look: dark fill, 2px border, rounded corners and a drop
## shadow. Exposed as a static so panels that are not ItemDisplayPanel
## subclasses (the compact character grid card) stay in the same visual kit.
static func make_panel_stylebox(border_color: Color) -> StyleBoxFlat:
    var box := StyleBoxFlat.new()
    box.bg_color = PANEL_BG
    box.set_border_width_all(2)
    box.border_color = border_color
    box.set_corner_radius_all(PANEL_RADIUS)
    box.shadow_color = PANEL_SHADOW
    box.shadow_size = 6
    return box


func _apply_panel_style(border_color: Color) -> void:
    add_theme_stylebox_override("panel", make_panel_stylebox(border_color))


# --- icon plumbing ----------------------------------------------------------

func _add_icon(icon: Control) -> void:
    if icon == null:
        return
    set_mouse_ignore(icon)
    icon_holder.add_child(icon)


func _clear_icon() -> void:
    if not is_node_ready():
        return
    # Freed immediately, not queued: `queue_free()` leaves the old icon in the
    # tree for the rest of the frame, so switching resources twice in a row
    # would stack icons in the plate. Nothing connects to an icon, so there is
    # no callback mid-free to worry about.
    for child in icon_holder.get_children():
        child.free()
