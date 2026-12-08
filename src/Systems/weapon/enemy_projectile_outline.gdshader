shader_type canvas_item;
render_mode unshaded;

// A red rim drawn around the alpha silhouette of a projectile sprite. The
// player and every ranged enemy share Projectile.tscn, so without this an
// enemy shot is indistinguishable from the player's own. `Projectile.set_enemy_outline()`
// assigns one shared material built from this shader; player shots keep the
// plain texture, and the final boss's coins build their own projectile so they
// never get it.
uniform vec4 outline_color : source_color = vec4(0.92, 0.13, 0.10, 1.0);
// Thickness in source-texture pixels. The projectile is drawn at a small root
// scale (~0.2), so 8 texels reads as roughly 1.5-2 pixels of rim on screen.
uniform float outline_width = 8.0;
// Alpha below this counts as "outside" the art, at or above it as the art. The
// shot art is a solid ring inside a soft glow; 0.4 puts the rim on the ring's
// visible edge instead of out at the faint end of the glow.
uniform float edge_threshold = 0.4;

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	vec2 offset = TEXTURE_PIXEL_SIZE * outline_width;

	float neighbours = 0.0;
	neighbours = max(neighbours, texture(TEXTURE, UV + vec2(offset.x, 0.0)).a);
	neighbours = max(neighbours, texture(TEXTURE, UV - vec2(offset.x, 0.0)).a);
	neighbours = max(neighbours, texture(TEXTURE, UV + vec2(0.0, offset.y)).a);
	neighbours = max(neighbours, texture(TEXTURE, UV - vec2(0.0, offset.y)).a);
	neighbours = max(neighbours, texture(TEXTURE, UV + vec2(offset.x, offset.y)).a);
	neighbours = max(neighbours, texture(TEXTURE, UV + vec2(offset.x, -offset.y)).a);
	neighbours = max(neighbours, texture(TEXTURE, UV + vec2(-offset.x, offset.y)).a);
	neighbours = max(neighbours, texture(TEXTURE, UV + vec2(-offset.x, -offset.y)).a);

	if (base.a < edge_threshold && neighbours >= edge_threshold) {
		COLOR = outline_color;
	} else {
		COLOR = base;
	}
}
