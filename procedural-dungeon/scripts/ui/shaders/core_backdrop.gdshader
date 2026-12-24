shader_type canvas_item;
render_mode unshaded;
// Eases the frozen game behind the core cards out of focus instead of cutting
// to a flat dark sheet. At amount 0 the picture is untouched.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tint : source_color = vec3(0.055, 0.038, 0.032);

void fragment() {
	// A slight push-in gives the pause some depth.
	vec2 uv = (SCREEN_UV - 0.5) * (1.0 - 0.035 * amount) + 0.5;
	vec3 color = textureLod(screen_texture, uv, amount * 2.6).rgb;
	color = mix(color, vec3(dot(color, vec3(0.3, 0.59, 0.11))), amount * 0.45);
	float edge = smoothstep(0.25, 0.85, distance(SCREEN_UV, vec2(0.5)));
	color = mix(color, tint, amount * mix(0.66, 0.94, edge));
	COLOR = vec4(color, 1.0);
}
