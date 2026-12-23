shader_type canvas_item;
render_mode unshaded;
// Low mist over floor tiles only; drawn under every actor and warning.

uniform sampler2D cloud_noise : filter_linear, repeat_enable;
uniform sampler2D floor_mask : filter_nearest, repeat_disable;
uniform vec2 map_size;
uniform float drift_time = 0.0;
uniform float strength = 0.14;
uniform vec3 tint = vec3(0.56, 0.78, 0.84);
varying vec2 world_pixel;

void vertex() {
	world_pixel = VERTEX;
}

void fragment() {
	// Snap to the 2x art pixels so the mist sits with the tileset.
	vec2 uv = floor(world_pixel / 2.0) * 2.0 / 380.0;
	float broad = texture(cloud_noise, uv + drift_time * vec2(0.012, 0.003)).r;
	float detail = texture(cloud_noise, uv * 2.3 - drift_time * vec2(0.009, -0.005)).r;
	float cloud = smoothstep(0.42, 0.78, broad * 0.65 + detail * 0.35);
	COLOR = vec4(tint, cloud * strength * texture(floor_mask, world_pixel / map_size).r);
}
