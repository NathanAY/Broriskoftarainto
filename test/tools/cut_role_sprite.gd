extends SceneTree

## Dev-only tool: cuts one cell out of an evenly gridded, already transparent
## sprite sheet (the enemy-role sheets in `docs/plans/enemy_role/`), trims it to
## the creature and writes it to `src/Assets/enemies/`.
##
##     godot --headless --path . -s res://test/tools/cut_role_sprite.gd -- <sheet.png> <columns> <rows> <column> <row> <name>
##
## Output is capped at `MAX_WIDTH`: `Enemy._fit_sprite()` scales it to the scene's
## `art_width`, so source-size art only costs repo size.
## Not part of the game: nothing loads this script.

const OUT_DIR := "res://src/Assets/enemies/"
const MAX_WIDTH := 512


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 6:
		printerr("usage: <sheet.png> <columns> <rows> <column> <row> <name>")
		quit(1)
		return
	var sheet := Image.load_from_file(args[0])
	if sheet == null:
		printerr("cannot load ", args[0])
		quit(1)
		return
	sheet.convert(Image.FORMAT_RGBA8)
	var columns := int(args[1])
	var rows := int(args[2])
	var cell_w := sheet.get_width() / columns
	var cell_h := sheet.get_height() / rows
	var cell := sheet.get_region(Rect2i(int(args[3]) * cell_w, int(args[4]) * cell_h, cell_w, cell_h))
	var bounds := cell.get_used_rect()
	var sprite := cell.get_region(bounds)
	if sprite.get_width() > MAX_WIDTH:
		sprite.resize(MAX_WIDTH, roundi(float(sprite.get_height()) * MAX_WIDTH / sprite.get_width()), Image.INTERPOLATE_LANCZOS)
	var path: String = OUT_DIR + args[5] + ".png"
	print("wrote ", path, " ", sprite.get_size(), " ", sprite.save_png(path))
	quit()
