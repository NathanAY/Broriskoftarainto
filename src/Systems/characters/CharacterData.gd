extends Resource
class_name CharacterData

# Display name for UI
@export var display_name: String = "Unnamed"
@export var description: String = ""

# Optional base stats to set when this character is selected. Overrides defaults in Stats.gd. Should be a dictionary matching Stats.add_modifier format, e.g. {"health": {"flat": 20}, "attack_speed": {"percent": 0.1}}
#
# This is the archetype's own stat block: the values that differ from the
# default Stats (health, damage, movement_speed, armor...). Every key is a plain
# stat; the damage pipeline reads armor straight from Stats, and crit from the weapon.
@export var base_stats: Dictionary = {}

# Everything that changes this character, as a flat list of two entry kinds
# applied in order by CharacterInitializer:
#
#   Dictionary  - a value. Passed to Stats.add_modifier as-is, e.g.
#                 {"attack_speed": {"percent": 0.2}}
#   PackedScene - a behavior. A modifier scene (Systems/Items/modifiers/*.tscn)
#                 instantiated and wired to the character, e.g.
#                 FlatRegenModifier.tscn.
#
# Adding a brand new behavior to a character needs no code: drop that
# modifier's scene into this list.
@export var modifiers: Array = []

# Starting items for the character
@export var starting_items: Array[Item] = []

# Starting weapons equipped on spawn (e.g. Fist for the Brawler)
@export var starting_weapons: Array[BaseWeapon] = []

# The character is a stack of layered sprites, not one baked image. All parts
# share the body canvas (150x150 today) and are drawn bottom to top:
#
#   body (a blank body with no face)
#   +-- eyes
#   +-- mouth
#
# A character that leaves `body` empty gets the shared
# `src/Assets/character/potato.png`. Pointing two characters at the same texture
# is how a part is reused; the face overlays are what make them look different.
# `CharacterSprites` is the one place the order and fallback are implemented.
@export var body: Texture2D
@export var eyes: Texture2D
@export var mouth: Texture2D
# Legs and shadow sit where the potato body ends. A body that reaches lower
# (the Tycoon's) moves them down by this many canvas pixels, or it hides them.
@export var feet_offset_y: float = 0.0
# Scales the whole figure (body and face) when its art is drawn larger than the
# potato's. Legs and shadow keep their size.
@export var body_scale: float = 1.0
# Scales the eyes and mouth on top of the body. A face is drawn at its texture's
# size relative to the body's, so a face authored at the body's own resolution
# (the Artificer's) is sized here, in the same way `body_scale` sizes the body.
@export var face_scale: float = 1.0
# Multiplies the shared legs art: the black outline stays black, the fill takes
# the colour. Set it to the body colour.
@export var legs_tint: Color = Color.WHITE
