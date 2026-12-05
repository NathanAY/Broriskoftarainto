extends PanelContainer
class_name WeaponSetBonuses

## The small card beside a weapon tooltip or shop offer: every set tier the
## weapon's classes have, reached tiers green and the rest muted. The class
## counts themselves live in the weapon header, so this card holds only the
## bonus lines.
##
## Each class is its own group, separated by the same `HSeparator` the weapon
## card uses between its header and body, so a two-tag weapon reads as two sets
## instead of one long list.

@onready var groups: VBoxContainer = $Margin/VBox/Groups


func _ready() -> void:
    add_theme_stylebox_override("panel", ItemDisplayPanel.make_panel_stylebox(ItemDisplayPanel.PANEL_BORDER))
    ItemDisplayPanel.set_mouse_ignore(self)
    # The group labels measure their text one layout pass after `show_for()`,
    # so the panel shrinks to the real content here rather than staying at the
    # previous card's height.
    groups.minimum_size_changed.connect(_fit_to_content)
    visible = false


func _fit_to_content() -> void:
    if visible:
        reset_size()


## Fills and shows the card for `weapon` at `counts`. Returns false and stays
## hidden when the weapon has no classes or no configured tiers.
func show_for(weapon: BaseWeapon, counts: Dictionary) -> bool:
    if weapon == null or not is_node_ready():
        return false
    _clear_groups()
    var added := 0
    for tag in weapon.classes:
        var rows := WeaponClasses.bonus_rows_for_class(str(tag), int(counts.get(tag, 0)))
        if rows.is_empty():
            continue
        if added > 0:
            groups.add_child(HSeparator.new())
        groups.add_child(_make_body(rows))
        added += 1
    visible = added > 0
    if visible:
        reset_size()
    return visible


## Every line currently shown, as BBCode, for callers and tests that read the
## card without walking its nodes.
func body_text() -> String:
    var parts := PackedStringArray()
    for child in groups.get_children():
        if child is RichTextLabel:
            parts.append((child as RichTextLabel).text)
    return "\n".join(parts)


func _clear_groups() -> void:
    for child in groups.get_children():
        groups.remove_child(child)
        child.free()


## One class's rows, styled exactly like the card's old single body: the same
## font sizes, wrapping and BBCode built by `ItemDisplayPanel`.
func _make_body(rows: Array) -> RichTextLabel:
    var label := RichTextLabel.new()
    label.bbcode_enabled = true
    label.fit_content = true
    label.scroll_active = false
    label.autowrap_mode = TextServer.AUTOWRAP_WORD
    label.custom_minimum_size = Vector2(170, 0)
    label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    label.add_theme_font_size_override("normal_font_size", 12)
    label.add_theme_font_size_override("bold_font_size", 12)
    label.add_theme_font_size_override("italics_font_size", 12)
    label.text = ItemDisplayPanel.build_bbcode(rows)
    label.minimum_size_changed.connect(_fit_to_content)
    return label
