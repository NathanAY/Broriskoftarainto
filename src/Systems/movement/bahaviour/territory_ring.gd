# The faint ground ring of a territorial enemy, so the player can read its
# danger zone. A child of the enemy, drawn under it.
extends Node2D
class_name TerritoryRing

var radius: float = 300.0:
	set(value):
		radius = value
		queue_redraw()
var color: Color = Color(1, 0.8, 0.3, 0.25):
	set(value):
		color = value
		queue_redraw()


func _init() -> void:
	z_index = -1


func _draw() -> void:
	draw_circle(Vector2.ZERO, radius, Color(color, color.a * 0.25))
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 96, color, 4.0)
