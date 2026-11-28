extends SceneTree

## Dev-only tool: cuts single icons out of the generated icon sheets in
## `docs/plans/images/icons/` and writes each one into the stat or modifier folder
## under the name the game looks it up by.
##
## Run it from the repo root:
##
##     godot --headless --path . -s res://test/tools/extract_item_icons.gd
##
## The icons are written at the sheet's own resolution, never scaled: the game
## scales them down at draw time with mipmaps (see `ItemIconGenerator.make_icon_rect`),
## which is how the enemy sprites are handled. Every icon gets the same square
## canvas, so one icon's artwork is not drawn bigger than another's on screen.
##
## The sheets have a transparent background and no grid to speak of: the icons sit
## on rows that are not equal bands. So the artwork is segmented instead. The
## sheet is coarsened into blocks, the blocks that hold artwork are grouped into
## connected blobs, the blobs are read into rows (split at the largest vertical
## gaps, since the row count is known) and each row into columns from left to
## right. A CELLS entry names a (sheet, row, column) position in that reading order.
##
## Not part of the game: nothing loads this script.

const SHEET_DIR := "res://docs/plans/images/icons/"
## Side of the square canvas every icon is written on, in sheet pixels. Artwork
## larger than this gets a bigger canvas instead of being scaled.
const CANVAS := 192
## Transparent margin around the artwork, so mipmaps do not bleed the edge.
const PAD := 8
## Sheet pixels per block when segmenting. Coarse on purpose: it joins the thin
## parts of one icon (a key's teeth, a sword's guard) into one blob.
const BLOCK := 4
## Blocks closer than this many blocks join one blob. Without it a chart's bars
## split off from its arrow, and an icon with a gap in its outline counts twice.
const MERGE_BLOCKS := 2
## A pixel more opaque than this counts as artwork.
const ALPHA_LEVEL := 0.5
## A blob smaller than this many blocks is a speck (a sparkle), not an icon.
const MIN_BLOCKS := 40

## Rows on each sheet that the tool reads, by sheet number. Counted from the sheet by eye.
const ROW_COUNTS := {1: 6, 2: 6, 3: 5, 5: 6, 6: 7, 9: 6}

## [sheet, row, column, output paths]. Row and column are 1-based, in reading
## order. Stat icons go to `stats/<stat_key>.png`; a modifier icon goes to
## `modifiers/<scene basename lowercased>.png`. A stat a modifier publishes gets
## its art under both names, as `docs/visual_style.md` requires.
const CELLS := [
	[1, 2, 1, ["res://src/Assets/modifiers/reflectprojectilesmodifier.png"]],
	[1, 2, 2, ["res://src/Assets/modifiers/plusdamagetohealthytargetmodifier.png"]],
	[1, 4, 5, ["res://src/Assets/modifiers/gildededgemodifier.png"]],
	[1, 5, 4, ["res://src/Assets/modifiers/homingmodifier.png"]],
	[1, 6, 2, ["res://src/Assets/modifiers/firesalemodifier.png"]],
	[1, 6, 7, ["res://src/Assets/modifiers/minerminemodifier.png"]],
	[2, 2, 4, ["res://src/Assets/stats/free_rerolls.png"]],
	[2, 4, 1, ["res://src/Assets/modifiers/emergencyhealmodifier.png"]],
	[3, 2, 3, ["res://src/Assets/stats/credit_limit.png", "res://src/Assets/modifiers/creditlinemodifier.png"]],
	[3, 3, 1, ["res://src/Assets/modifiers/regularcustomermodifier.png"]],
	[3, 3, 3, ["res://src/Assets/modifiers/taxcollectormodifier.png"]],
	[3, 3, 4, ["res://src/Assets/stats/stock_investment.png"]],
	[3, 5, 3, ["res://src/Assets/stats/interest_rate.png"]],
	[3, 5, 4, ["res://src/Assets/stats/resale_value.png"]],
	[5, 1, 2, ["res://src/Assets/stats/coin_gain.png"]],
	[5, 2, 6, ["res://src/Assets/modifiers/marketrallymodifier.png"]],
	[5, 3, 1, ["res://src/Assets/modifiers/bountymarkmodifier.png"]],
	[5, 5, 2, ["res://src/Assets/modifiers/insurancepolicymodifier.png"]],
	[5, 6, 1, ["res://src/Assets/stats/shop_discount.png"]],
	[6, 1, 3, ["res://src/Assets/stats/projectile_chain.png", "res://src/Assets/modifiers/chainmodifier.png"]],
	[9, 2, 1, ["res://src/Assets/modifiers/statonkillmodifier.png"]],
]


func _init() -> void:
	var sheets := {}
	for sheet in ROW_COUNTS:
		var path := ProjectSettings.globalize_path(SHEET_DIR + "icon_sheet_%d.png" % sheet)
		var img := Image.load_from_file(path)
		if img == null:
			printerr("extract_item_icons: cannot read ", path)
			quit(1)
			return
		var rows := _rows(_blobs(img), ROW_COUNTS[sheet])
		var sizes := []
		for row in rows:
			sizes.append(row.size())
		print("sheet %d: row sizes %s" % [sheet, sizes])
		sheets[sheet] = {"image": img, "rows": rows}

	for cell in CELLS:
		var sheet: Dictionary = sheets[cell[0]]
		var rows: Array = sheet["rows"]
		var row_index: int = cell[1] - 1
		var col_index: int = cell[2] - 1
		if row_index >= rows.size() or col_index >= rows[row_index].size():
			printerr("extract_item_icons: sheet %d has no row %d column %d" % [cell[0], cell[1], cell[2]])
			quit(1)
			return
		var art := _cut(sheet["image"], rows[row_index][col_index])
		for out in cell[3]:
			art.save_png(ProjectSettings.globalize_path(out))
			print("wrote ", out)
	quit(0)


## Every blob of artwork on the sheet, as a pixel rectangle.
func _blobs(img: Image) -> Array[Rect2i]:
	var w := int(img.get_width() / float(BLOCK))
	var h := int(img.get_height() / float(BLOCK))
	var filled := PackedByteArray()
	filled.resize(w * h)
	for by in h:
		for bx in w:
			filled[by * w + bx] = 1 if _has_art(img, bx * BLOCK, by * BLOCK) else 0

	var seen := PackedByteArray()
	seen.resize(w * h)
	var found: Array[Rect2i] = []
	for start in filled.size():
		if filled[start] == 0 or seen[start] == 1:
			continue
		var stack := [start]
		seen[start] = 1
		var count := 0
		var lo := Vector2i(w, h)
		var hi := Vector2i(-1, -1)
		while not stack.is_empty():
			var cur: int = stack.pop_back()
			count += 1
			var cell := Vector2i(cur % w, floori(cur / float(w)))
			lo = lo.min(cell)
			hi = hi.max(cell)
			for dy in range(-MERGE_BLOCKS, MERGE_BLOCKS + 1):
				for dx in range(-MERGE_BLOCKS, MERGE_BLOCKS + 1):
					var next := cell + Vector2i(dx, dy)
					if next.x < 0 or next.y < 0 or next.x >= w or next.y >= h:
						continue
					var idx := next.y * w + next.x
					if filled[idx] == 1 and seen[idx] == 0:
						seen[idx] = 1
						stack.append(idx)
		if count >= MIN_BLOCKS:
			found.append(Rect2i(lo * BLOCK, (hi - lo + Vector2i.ONE) * BLOCK))
	return found


func _has_art(img: Image, x: int, y: int) -> bool:
	for py in range(y, y + BLOCK):
		for px in range(x, x + BLOCK):
			if img.get_pixel(px, py).a > ALPHA_LEVEL:
				return true
	return false


## Groups blobs into rows: the row breaks are the (row_count - 1) largest vertical
## gaps between neighbouring blobs. Each row is then sorted left to right.
func _rows(blobs: Array[Rect2i], row_count: int) -> Array:
	var by_y := blobs.duplicate()
	by_y.sort_custom(func(a: Rect2i, b: Rect2i) -> bool: return a.get_center().y < b.get_center().y)

	var gaps := []
	for i in range(1, by_y.size()):
		gaps.append([by_y[i].get_center().y - by_y[i - 1].get_center().y, i])
	gaps.sort_custom(func(a, b): return a[0] > b[0])
	var breaks := []
	for k in range(row_count - 1):
		breaks.append(gaps[k][1])

	var rows := []
	var row := []
	for i in by_y.size():
		if breaks.has(i):
			rows.append(row)
			row = []
		row.append(by_y[i])
	rows.append(row)
	for r in rows:
		r.sort_custom(func(a: Rect2i, b: Rect2i) -> bool: return a.get_center().x < b.get_center().x)
	return rows


## One blob on a square canvas at the sheet's own resolution: the artwork is
## trimmed to its own pixels and centred, and nothing is scaled.
func _cut(img: Image, blob: Rect2i) -> Image:
	var region := blob.grow(BLOCK).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var art := img.get_region(region)
	art = art.get_region(art.get_used_rect())
	var side := maxi(CANVAS, maxi(art.get_width(), art.get_height()) + 2 * PAD)
	var canvas := Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
	canvas.blit_rect(art, Rect2i(Vector2i.ZERO, art.get_size()), (Vector2i(side, side) - art.get_size()) / 2)
	return canvas
