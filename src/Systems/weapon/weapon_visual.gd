# The node that stands in for an equipped weapon in the scene tree.
#
# A weapon is a Resource, so it can never be a child itself - this is the one
# node per weapon that makes it visible, selectable and inspectable while the
# game runs. It is a Sprite2D because the holder positions, rotates and flips it
# to orbit the holder, and because every weapon script already works through
# `BaseWeapon.sprite_node`, which points here.
extends Sprite2D
class_name WeaponVisual

## The equipped weapon instance this node draws. Assigned by WeaponHolder.
@export var weapon: BaseWeapon

## The orbit slot this node was last placed on, in the holder's local space.
## A recoil kick offsets `position` from here and eases back to it; the holder
## writes this every time it lays the orbit out, so the kick has a fixed home.
var base_position: Vector2 = Vector2.ZERO
