extends Node2D

## Dev-only fixture: the tree sprout effect, so it can be judged without waiting
## for a tree roll in a run (see `run_scene_shot.bat`).
##
## A sprout is started every [constant STRIDE_FRAMES] frames along a row, so a
## shot holds one at every stage, oldest on the right: roots creeping, leaves
## spiralling in, the burst, and a tree popping up. Pass the frame count:
##
##     run_scene_shot.bat res://test/tools/tree_sprout_preview.tscn res://scene_shot.png 80
##
## Not part of the game: nothing loads this scene.

const TREE_SCENE: PackedScene = preload("res://src/Systems/enemies/EnemyTree.tscn")
const COUNT := 6
const STRIDE_FRAMES := 20
const SPACING := 240.0
## Roughly the arena floor, so the colours are judged against what they sit on.
const FLOOR := Color(0.72, 0.62, 0.45)

var _frame := 0


func _ready() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = FLOOR
	backdrop.size = get_viewport_rect().size
	add_child(backdrop)


func _process(_delta: float) -> void:
	if _frame % STRIDE_FRAMES == 0 and _frame / STRIDE_FRAMES < COUNT:
		var index := _frame / STRIDE_FRAMES
		var at := Vector2(get_viewport_rect().size.x * 0.5 + (2.5 - index) * SPACING, 480.0)
		var sprout := TreeSprout.play(self, at, 1.0, 70.0)
		sprout.sprouted.connect(_grow_tree)
	_frame += 1


func _grow_tree(at: Vector2) -> void:
	var tree := TREE_SCENE.instantiate() as Enemy
	tree.position = at
	add_child(tree)
	TreeSprout.grow_in(tree)