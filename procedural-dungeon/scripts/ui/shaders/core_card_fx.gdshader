shader_type canvas_item;
render_mode blend_add, unshaded;
// Light passing over a core card: a diagonal shine and a white flash.

uniform vec2 card_size = vec2(240.0, 320.0);
/// Position of the shine band, outside 0..1 when there is none.
uniform float shine = -1.0;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec3 color : source_color = vec3(1.0);

void fragment() {
	// Whole art pixels of 4x4, like the stones under it.
	vec2 at = floor(UV * card_size / 4.0) * 4.0;
	float along = (at.x + at.y * 0.45) / (card_size.x + card_size.y * 0.45);
	float band = 1.0 - smoothstep(0.0, 0.11, abs(along - shine));
	COLOR = vec4(mix(color, vec3(1.0), 0.35) * (floor(band * 4.0) * 0.09 + flash), 1.0);
}
