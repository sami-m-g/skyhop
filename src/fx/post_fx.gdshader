// Skyhop full-screen grade (PostFx). Multiplies the frame below it, so it never reads
// the screen texture: one quad, a few ALU ops, safe for the web/Compatibility renderer.
//   tint         per-theme colour grade (multiply)
//   vignette     tinted corner darkening (plum by day, indigo at dusk)
//   light        soft top-left key light (the art's light direction)
//   scanlines    optional, very light CRT rows (one per game pixel row); 0 = off
shader_type canvas_item;
render_mode blend_mul, unshaded;

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 vignette_color : source_color = vec3(0.45, 0.32, 0.55);
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.35;
uniform float vignette_inner : hint_range(0.0, 1.5) = 0.55;
uniform float vignette_outer : hint_range(0.0, 2.0) = 1.15;
uniform float light_strength : hint_range(0.0, 0.5) = 0.06;
uniform float scanlines : hint_range(0.0, 0.5) = 0.0;
uniform vec2 game_size = vec2(384.0, 216.0);

void fragment() {
	vec2 d = (UV - 0.5) * vec2(game_size.x / game_size.y, 1.0);
	float v = smoothstep(vignette_inner, vignette_outer, length(d) * 1.6);
	vec3 col = tint * mix(vec3(1.0), vignette_color, v * vignette_strength);
	col *= 1.0 - light_strength * clamp(UV.x * 0.6 + UV.y * 0.4, 0.0, 1.0);
	if (scanlines > 0.0) {
		float row = fract(UV.y * game_size.y);
		col *= 1.0 - scanlines * smoothstep(0.55, 0.85, row);
	}
	COLOR = vec4(col, 1.0);
}
