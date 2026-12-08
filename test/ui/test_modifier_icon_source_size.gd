class_name ModifierIconSourceSizeTest
extends GdUnitTestSuite

## Modifier icons are source-resolution art: the PNG keeps its authored size and
## `ItemIconGenerator` scales it onto whatever plate the UI draws. These pin both
## halves - the file stays large, and the draw path minifies it with mipmaps -
## because a big file drawn without mipmaps aliases exactly like the first 96px
## portal bake did.

const POISON_ITEM := "res://src/Resources/items/PoisonHit.tres"
const POISON_ICON := "res://src/Assets/modifiers/poisonmodifier.png"
## The largest plate a stat icon is drawn in (`docs/visual_style.md`). A stat
## icon is cropped tight, so it is smaller than `MODIFIER_ICON`; what it must keep
## is more pixels than this, or there is nothing left to minify.
const PLATE: Vector2 = Vector2(64, 64)


func test_modifier_icon_keeps_its_source_resolution() -> void:
	var texture: Texture2D = load(POISON_ICON)
	assert_object(texture).is_not_null()
	assert_int(texture.get_width()).override_failure_message(
		"the poison icon was baked down to the drawn canvas; it is meant to keep "
		+ "its source resolution and be scaled by AssetSizes"
	).is_greater_equal(int(AssetSizes.MODIFIER_ICON))


## A stat icon is drawn the same way as a modifier icon, so it gets the same
## source-resolution art and the same mipmapped sampling on every plate it is put in.
func test_stat_icon_keeps_source_resolution_and_is_mipmapped_on_the_plate() -> void:
	var texture := Stats.get_stat_icon("coin_gain")
	assert_int(texture.get_width()).override_failure_message(
		"the stat icon was baked down to its drawn size; it is meant to be "
		+ "minified from source art onto the plate"
	).is_greater(int(PLATE.x))
	var plate := ItemDisplayPanel.make_texture_icon(texture, PLATE)
	var rect := plate.get_child(0) as TextureRect
	assert_object(rect).is_not_null()
	assert_int(rect.texture_filter).override_failure_message(
		"a stat icon on a plate is minified, so it needs mipmapped sampling"
	).is_equal(CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS)
	plate.free()


## A card body draws its inline stat icons through a `RichTextLabel`, which uses
## the canvas item's own filter. It needs the same mipmapped sampling as a plate,
## or a source-resolution icon aliases down to `STAT_ICON_PX`.
func test_card_body_samples_inline_icons_with_mipmaps() -> void:
	var tooltip = load("res://src/ui/TooltipUi.tscn").instantiate()
	add_child(tooltip)
	assert_int(tooltip.info_label.texture_filter).is_equal(CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS)
	tooltip.free()


func test_source_resolution_icon_is_minified_onto_the_plate() -> void:
	var icon := ItemIconGenerator.generate_icon(load(POISON_ITEM), PLATE)
	# One effect scene, so one icon - and no stat icons on this item.
	assert_int(icon.get_child_count()).is_equal(1)
	var rect := icon.get_child(0) as TextureRect
	assert_object(rect).is_not_null()
	assert_vector(icon.custom_minimum_size).is_equal(PLATE)
	assert_int(rect.texture_filter).override_failure_message(
		"a minified source icon needs mipmapped sampling, or it shimmers on the plate"
	).is_equal(CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS)
	icon.free()
