extends SceneTree

## Dev-only tool: crops every stat and modifier icon to its artwork, so the PNG has
## (almost) no empty margin around the sprite.
##
## Run it from the repo root, then reimport:
##
##     godot --headless --path . -s res://test/tools/crop_icons.gd
##     godot --headless --path . --import
##
## It only removes transparent pixels: the artwork is never resampled or scaled, so
## no detail is lost (`docs/visual_style.md`, "Source-size art, scaled in-scene").
## The result stays square, because the UI draws icons on square plates. A wide icon
## therefore keeps some empty space above and below, and that is all that remains.
## Running it again on a cropped file changes nothing.
##
## Not part of the game: nothing loads this script.

const FOLDERS := ["res://src/Assets/stats/", "res://src/Assets/modifiers/"]
## Transparent margin kept around the artwork, in source pixels. It is what stops a
## mipmap level bleeding the outline into the edge, so do not take it to zero.
const PAD := 4
## A pixel more opaque than this counts as artwork. A faint halo left by a
## background remover must not decide where the crop edge goes.
const ALPHA_LEVEL := 0.1


func _init() -> void:
	for folder in FOLDERS:
		for file in DirAccess.get_files_at(folder):
			if file.get_extension() != "png":
				continue
			var path: String = folder + file
			var img := Image.load_from_file(ProjectSettings.globalize_path(path))
			if img == null:
				printerr("crop_icons: cannot read ", path)
				quit(1)
				return
			var cropped := crop_square(img)
			cropped.save_png(ProjectSettings.globalize_path(path))
			print("%s %s -> %s" % [path, img.get_size(), cropped.get_size()])
	quit(0)


## The artwork on a square canvas with `PAD` of margin, nothing scaled.
static func crop_square(img: Image) -> Image:
	var used := _art_rect(img)
	var art := img.get_region(used)
	var side := maxi(art.get_width(), art.get_height()) + 2 * PAD
	var canvas := Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
	canvas.blit_rect(art, Rect2i(Vector2i.ZERO, art.get_size()), (Vector2i(side, side) - art.get_size()) / 2)
	return canvas


static func _art_rect(img: Image) -> Rect2i:
	var lo := img.get_size()
	var hi := Vector2i(-1, -1)
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a > ALPHA_LEVEL:
				lo = lo.min(Vector2i(x, y))
				hi = hi.max(Vector2i(x, y))
	if hi.x < 0:
		return Rect2i(Vector2i.ZERO, img.get_size())
	return Rect2i(lo, hi - lo + Vector2i.ONE)
