shader_type canvas_item;
render_mode unshaded;
// Slow lava behind the walls: dark crust with glowing veins. Kept dimmer than
// attack warnings, and cooling to the void colour at the edge of the map.

uniform sampler2D cloud_noise : filter_linear, repeat_enable;
uniform sampler2D lava_mask : filter_nearest, repeat_disable;
uniform vec2 map_size;
uniform float drift_time = 0.0;
uniform vec3 void_color : source_color = vec3(0.086, 0.043, 0.055);
const float EDGE_PIXELS = 128.0;
varying vec2 world_pixel;

void vertex() {
	world_pixel = VERTEX;
}

void fragment() {
	// Snap to the 2x art pixels so the lava sits with the tileset.
	vec2 uv = floor(world_pixel / 2.0) * 2.0 / 420.0;
	float warp = texture(cloud_noise, uv * 0.7 + drift_time * vec2(0.004, 0.006)).r;
	float flow = texture(cloud_noise, uv * 1.6 + warp * 0.35 - drift_time * vec2(0.006, 0.002)).r;
	float vein = 1.0 - abs(flow * 2.0 - 1.0);
	float heat = smoothstep(0.76, 1.0, vein) * smoothstep(0.36, 0.66, warp);
	vec2 to_edge = min(world_pixel, map_size - world_pixel);
	float inside = clamp(min(to_edge.x, to_edge.y) / EDGE_PIXELS, 0.0, 1.0);
	heat *= inside;
	// Four flat steps, like the pixel art around it.
	heat = floor(heat * 4.0 + 0.5) / 4.0;
	vec3 crust = mix(void_color, vec3(0.105, 0.042, 0.048), inside);
	vec3 color = mix(crust, vec3(0.40, 0.09, 0.05), smoothstep(0.0, 0.5, heat));
	color = mix(color, vec3(0.74, 0.31, 0.09), smoothstep(0.5, 1.0, heat));
	COLOR = vec4(color, texture(lava_mask, world_pixel / map_size).r);
}
