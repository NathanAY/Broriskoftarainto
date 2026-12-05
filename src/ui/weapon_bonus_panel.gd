extends PanelContainer
class_name WeaponBonusPanel

## Shared shell for the companion cards beside a weapon tooltip or shop offer.
## A titled panel holding one or more BBCode bodies, sized to its content. The
## set-bonus and rarity-bonus cards differ only in which rows they build, so the
## layout, styling and content fitting live here once.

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


## Every line currently shown, as BBCode, for callers and tests that read the
## card without walking its nodes.
func body_text() -> String:
    var parts := PackedStringArray()
    for child in groups.get_children():
        if child is RichTextLabel:
            parts.append((child as RichTextLabel).text)
    return "\n".join(parts)


## Replaces the panel's bodies with `bodies` (one Array of `ItemCardRow` each),
## separated by the same `HSeparator` the weapon card uses between its header and
## body. Returns whether the panel is now visible.
func _show_bodies(bodies: Array) -> bool:
    _clear_groups()
    var added := 0
    for rows in bodies:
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


func _clear_groups() -> void:
    for child in groups.get_children():
        groups.remove_child(child)
        child.free()


## One body of rows, styled exactly like the weapon card: the same font sizes,
## wrapping and BBCode built by `ItemDisplayPanel`.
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
