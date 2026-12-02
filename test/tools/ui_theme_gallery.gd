extends Control

## Every type variation in the project theme, drawn with an example, plus the
## plain controls the theme styles by default. The variation list is read from
## `game_theme.tres`, so a variation added there shows up here with no edit.
## Run it with F6 on this scene, or render it:
##   .\run_scene_shot.bat res://test/tools/ui_theme_gallery.tscn res://ui_gallery.png

const THEME_PATH := "res://src/ui/theme/game_theme.tres"
const SAMPLE_TEXT := "The quick brown fox 0123456789"

const STATS := {"health": 10.0, "damage": 1.1, "armor": 100.0, "critical_chance_increase": 0.1,"movement_speed": 1.0}
const ITEMS := ["ArmorPlate", "CritGlass", "Knockback", "LifeDrain", "PoisonHit", "RegenPassive"]
const WEAPONS := ["Fist", "Pistol", "Shotgun", "DeathAura", "Thorns"]
const CHARACTER_DIR := "res://src/Assets/character"


var _tooltip: TooltipUi


func _ready() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.118824, 0.129412, 0.160784, 1)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(scroll)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 16)
	scroll.add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)

	# Above the scroll area, so a hint is never covered by the page.
	var tooltip_layer := CanvasLayer.new()
	tooltip_layer.layer = 10
	add_child(tooltip_layer)
	_tooltip = load("res://src/ui/TooltipUi.tscn").instantiate()
	tooltip_layer.add_child(_tooltip)

	var theme: Theme = load(THEME_PATH)
	_section(root, "Type variations (from game_theme.tres)")
	for variation in theme.get_type_list():
		var base := theme.get_type_variation_base(variation)
		if base != "":
			root.add_child(_variation_row(variation, base))

	_section(root, "Default controls (no variation)")
	root.add_child(_default_controls())

	_section(root, "Stat rows")
	root.add_child(_stat_rows())
	_section(root, "Item tiles (compact, as in the character menu and shop)")
	_fill_icon_cards(_attached_flow(root))
	_section(root, "Weapon tiles (one per rarity, then an empty slot)")
	_fill_weapon_tiles(_attached_flow(root))
	_section(root, "Shop item cards")
	_fill_shop_cards(_attached_flow(root))
	_section(root, "Character portraits (select screen tiles, then the detail panel)")
	_fill_character_portraits(root)


## Hover text naming what an element is and how a scene gets it, shown with the
## game's own `TooltipUi`. Godot's built-in `tooltip_text` is not used: with
## `embed_subwindows` off it opens as a separate OS window, which never appeared.
## Labels and the like ignore the mouse by default, which would swallow the hover.
## Text hints carry an icon like the game's stat hints do; without a specific one
## they get the shared default stat art.
func _tip(control: Control, text: String, icon: Texture2D = null) -> void:
	var hint_icon := icon if icon != null else Stats.get_stat_icon("")
	_hover(control, func() -> void: _tooltip.show_text(text, hint_icon))


## Resource tiles show the full item / weapon / character tooltip, exactly as
## `tooltip.bind_to_row()` does in the character menu and the select screen.
func _tip_resource(control: Control, resource: Resource) -> void:
	_hover(control, func() -> void: _tooltip.show_for(resource))


func _hover(control: Control, on_enter: Callable) -> void:
	if control.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		control.mouse_filter = Control.MOUSE_FILTER_STOP
	control.mouse_entered.connect(on_enter)
	control.mouse_exited.connect(_tooltip.hide_tooltip)


func _section(parent: Control, title: String) -> void:
	var label := Label.new()
	label.text = title
	label.theme_type_variation = &"TitleLabel"
	_tip(label, "Section heading: a Label using the TitleLabel variation.")
	parent.add_child(label)


func _variation_row(variation: StringName, base: StringName) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)

	var name_label := Label.new()
	name_label.text = "%s  (%s)" % [variation, base]
	name_label.custom_minimum_size.x = 280
	row.add_child(name_label)

	var sample: Control
	match base:
		&"Label":
			sample = Label.new()
			sample.text = SAMPLE_TEXT
		&"PanelContainer":
			sample = PanelContainer.new()
			var inner := Label.new()
			inner.text = "Panel content"
			sample.add_child(inner)
		&"Button":
			sample = Button.new()
			sample.text = "Button"
		_:
			sample = Label.new()
			sample.text = "(no example for base type %s)" % base
	sample.theme_type_variation = variation
	var hint := "%s: a %s type variation.\nSet theme_type_variation = &\"%s\" on a %s." % [variation, base, variation, base]
	_tip(name_label, hint)
	_tip(sample, hint)
	row.add_child(sample)
	return row


func _default_controls() -> Control:
	var grid := HFlowContainer.new()
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 12)

	var label := Label.new()
	label.text = "Label"
	grid.add_child(label)

	var button := Button.new()
	button.text = "Button"
	grid.add_child(button)

	var disabled := Button.new()
	disabled.text = "Disabled"
	disabled.disabled = true
	grid.add_child(disabled)

	var check := CheckBox.new()
	check.text = "CheckBox"
	grid.add_child(check)

	var line := LineEdit.new()
	line.placeholder_text = "LineEdit"
	line.custom_minimum_size.x = 160
	grid.add_child(line)

	var slider := HSlider.new()
	slider.custom_minimum_size.x = 160
	slider.value = 40
	grid.add_child(slider)

	var bar := ProgressBar.new()
	bar.custom_minimum_size.x = 160
	bar.value = 60
	grid.add_child(bar)

	var option := OptionButton.new()
	option.add_item("OptionButton")
	grid.add_child(option)

	var rich := RichTextLabel.new()
	rich.bbcode_enabled = true
	rich.fit_content = true
	rich.custom_minimum_size.x = 220
	rich.text = "RichText [b]bold[/b] [i]italic[/i]"
	grid.add_child(rich)

	var panel := PanelContainer.new()
	var panel_label := Label.new()
	panel_label.text = "PanelContainer"
	panel.add_child(panel_label)
	grid.add_child(panel)

	# Each plain control is named after its own class, since the theme styles
	# them by class and no variation is involved.
	for control in grid.get_children():
		var kind := "Button (disabled)" if control == disabled else control.get_class()
		_tip(control, "%s: default theme style, no variation set." % kind)
	return grid


## Widgets fill themselves in `_ready()` and `set_display()` does nothing before
## that, so every container is attached to the tree first and filled second.
func _attached_flow(parent: Control) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 12)
	flow.add_theme_constant_override("v_separation", 12)
	parent.add_child(flow)
	return flow


## The rows the character menu and the shop stats panel build, minus the live
## Stats node: icon plus the tone-coloured "Name: value" line.
func _stat_rows() -> Control:
	var column := VBoxContainer.new()
	for stat_name in STATS:
		var row := HBoxContainer.new()
		var icon := ItemIconGenerator.make_icon_rect(Stats.get_stat_icon(stat_name))
		icon.custom_minimum_size = Vector2(24, 24)
		row.add_child(icon)
		var label := Label.new()
		ItemTooltip.show_stat_row(label, str(stat_name).capitalize(), stat_name, STATS[stat_name])
		row.add_child(label)
		# The same hint and icon the character menu binds to its stat rows.
		var hint := ItemTooltip.stat_hint(stat_name)
		_tip(row, hint if not hint.is_empty() else "Stat row: %s" % stat_name, Stats.get_stat_icon(stat_name))
		column.add_child(row)
	return column


func _fill_icon_cards(flow: Control) -> void:
	for resource_name in ITEMS:
		var card: IconCard = load("res://src/ui/IconCard.tscn").instantiate()
		card.apply_scale(IconCard.COMPACT_SCALE)
		flow.add_child(card)
		var item: Resource = load("res://src/Resources/items/%s.tres" % resource_name)
		card.set_display(item)
		_tip_resource(card, item)


func _fill_weapon_tiles(flow: Control) -> void:
	for i in WEAPONS.size():
		var weapon: BaseWeapon = load("res://src/Resources/weapons/%s.tres" % WEAPONS[i]).duplicate(true)
		weapon.rarity = i as BaseWeapon.Rarity
		var card: IconCard = load("res://src/ui/IconCard.tscn").instantiate()
		card.apply_scale(IconCard.COMPACT_SCALE)
		flow.add_child(card)
		card.set_display(weapon)
		_tip_resource(card, weapon)
	var empty := IconCard.make_empty_slot(IconCard.COMPACT_SCALE)
	# The slot ignores the mouse in the game; here it must not, to show its hint.
	empty.mouse_filter = Control.MOUSE_FILTER_PASS
	_tip(empty, "Empty weapon slot: IconCard.make_empty_slot")
	flow.add_child(empty)


func _fill_shop_cards(flow: Control) -> void:
	var offers: Array[Resource] = [
		load("res://src/Resources/items/Knockback.tres"),
		load("res://src/Resources/items/PoisonHit.tres"),
		load("res://src/Resources/weapons/Shotgun.tres").duplicate(true),
	]
	for offer in offers:
		var card: ShopItemCard = load("res://src/Scenes/menu/ShopItemCard.tscn").instantiate()
		flow.add_child(card)
		card.set_item_display(offer)
		card.set_price(18)
		card.get_node("Margin/VBox/Buttons/PrimaryButton").text = "Buy (18)"
		card.get_node("Margin/VBox/Buttons/SecondaryButton").text = "Lock"
		_tip(card, "ShopItemCard: CardPanel + NameLabel + BadgeLabel + PricePlatePanel + PriceLabel.")


func _fill_character_portraits(parent: Control) -> void:
	var flow := _attached_flow(parent)
	var first: CharacterData = null
	for path in _character_paths(CHARACTER_DIR):
		var data: CharacterData = load(path)
		if data == null:
			continue
		var card: CharacterCard = load("res://src/Scenes/menu/CharacterCard.tscn").instantiate()
		flow.add_child(card)
		card.set_character_display(path, data)
		_tip_resource(card, data)
		if first == null:
			first = data
	if first != null:
		var detail: CharacterDetailPanel = load("res://src/ui/CharacterDetailPanel.tscn").instantiate()
		detail.custom_minimum_size.x = 420
		detail.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		parent.add_child(detail)
		detail.set_character_display(first)
		# The panel is click-through in the game; _tip makes it hoverable here.
		_tip(detail, "CharacterDetailPanel: shown above the select grid for the chosen character.")


func _character_paths(dir_path: String) -> Array[String]:
	var found: Array[String] = []
	for file_name in DirAccess.get_files_at(dir_path):
		if file_name.ends_with(".tres"):
			found.append(dir_path.path_join(file_name))
	for sub_dir in DirAccess.get_directories_at(dir_path):
		found.append_array(_character_paths(dir_path.path_join(sub_dir)))
	return found
