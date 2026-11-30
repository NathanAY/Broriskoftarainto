extends SceneTree

## Dev-only tool: cuts the fruit trees out of the four generated sheets in
## `docs/plans/images/trees/` into `src/Assets/trees/tree_01.png` .. `tree_16.png`.
##
## Run it from the repo root:
##
##     godot --headless --path . -s res://test/tools/extract_tree_sprites.gd
##
## Each sheet is a 2x2 grid with the background already removed, so a tree is cut
## from its quadrant and trimmed. Quadrants rather than connected components,
## because the willow's dangling fruits are not attached to the rest of the tree.
## Each tree is scaled so its longer side is `MAX_SIDE`: `Enemy._fit_sprite()`
## fits it to `art_width` in game, so the file only needs enough pixels to stay
## sharp under the camera zoom.
##
## Not part of the game: nothing loads this script.

const SHEETS := [
	"res://docs/plans/images/trees/trees_1_source.png",
	"res://docs/plans/images/trees/trees_2_source.png",
	"res://docs/plans/images/trees/trees_3_source.png",
	"res://docs/plans/images/trees/trees_4_source.png",
]
const OUT := "res://src/Assets/trees/tree_%02d.png"
const MAX_SIDE := 256
## A pixel at least this opaque counts as art when trimming.
const SOLID_ALPHA := 0.06


func _init() -> void:
	var index := 1
	for path: String in SHEETS:
		var sheet := Image.load_from_file(ProjectSettings.globalize_path(path))
		sheet.convert(Image.FORMAT_RGBA8)
		var half := Vector2i(sheet.get_width() / 2, sheet.get_height() / 2)
		for cell_y in 2:
			for cell_x in 2:
				var cell := sheet.get_region(Rect2i(Vector2i(cell_x, cell_y) * half, half))
				var tree := cell.get_region(_solid_rect(cell))
				var fit := float(MAX_SIDE) / maxi(tree.get_width(), tree.get_height())
				tree.resize(roundi(tree.get_width() * fit), roundi(tree.get_height() * fit), Image.INTERPOLATE_LANCZOS)
				_save(tree, OUT % index)
				index += 1
	quit()


func _save(image: Image, path: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	image.save_png(ProjectSettings.globalize_path(path))
	print("wrote %s (%dx%d)" % [path, image.get_width(), image.get_height()])


## The bounding box of every pixel at least `SOLID_ALPHA` opaque.
func _solid_rect(image: Image) -> Rect2i:
	var lo := Vector2i(image.get_width(), image.get_height())
	var hi := Vector2i(-1, -1)
	for y in image.get_height():
		for x in image.get_width():
			if image.get_pixel(x, y).a >= SOLID_ALPHA:
				lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
				hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
	return Rect2i(lo, hi - lo + Vector2i.ONE)
