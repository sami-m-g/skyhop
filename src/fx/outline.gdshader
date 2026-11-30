shader_type canvas_item;
// High-contrast outline for sprites, with an optional white flash (same uniforms as
// flash.gdshader) so one material can serve both features on the player.

uniform bool outline_enabled = true;
uniform vec4 outline_color : source_color = vec4(1.0, 0.92, 0.2, 1.0);
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
// Atlas cell size in texels (e.g. 24x24); 0 = no clamping (plain textures).
uniform vec2 cell_texels = vec2(0.0);

varying vec4 modulate_color;

void vertex() {
	modulate_color = COLOR;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (outline_enabled && c.a < 0.5) {
		vec2 px = TEXTURE_PIXEL_SIZE;
		// Sprites are AtlasTexture frames on a packed sheet: keep the neighbour samples
		// inside the current grid cell so adjacent frames never bleed into the outline.
		vec2 lo = vec2(0.0);
		vec2 hi = vec2(1.0);
		if (cell_texels.x > 0.0 && cell_texels.y > 0.0) {
			vec2 cell = cell_texels * px;
			vec2 origin = floor(UV / cell) * cell;
			lo = origin + px * 0.5;
			hi = origin + cell - px * 0.5;
		}
		float n = texture(TEXTURE, clamp(UV + vec2(px.x, 0.0), lo, hi)).a
			+ texture(TEXTURE, clamp(UV - vec2(px.x, 0.0), lo, hi)).a
			+ texture(TEXTURE, clamp(UV + vec2(0.0, px.y), lo, hi)).a
			+ texture(TEXTURE, clamp(UV - vec2(0.0, px.y), lo, hi)).a;
		if (n > 0.0) {
			c = outline_color;
		}
	}
	c.rgb = mix(c.rgb, flash_color.rgb, flash_amount * flash_color.a * c.a);
	COLOR = c * modulate_color;
}
