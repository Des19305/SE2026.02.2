shader_type canvas_item;
render_mode unshaded;

uniform sampler2D cloud_noise : filter_linear, repeat_enable;
uniform sampler2D room_shade : filter_linear, repeat_disable;
uniform vec2 map_size;
uniform float reveal_weight = 1.0;
uniform float drift_time = 0.0;
uniform vec3 mist_dark = vec3(0.09, 0.13, 0.17);
uniform vec3 mist_light = vec3(0.36, 0.43, 0.47);
varying vec2 world_pixel;

void vertex() {
	world_pixel = VERTEX;
}

void fragment() {
	// Two counter-moving layers of the same seamless noise texture.
	vec2 uv = world_pixel / 520.0;
	float broad = texture(cloud_noise, uv + drift_time * vec2(0.008, 0.004)).r;
	float detail = texture(cloud_noise, uv * 1.8 - drift_time * vec2(0.006, 0.009)).r;
	float cloud = smoothstep(0.24, 0.76, broad * 0.72 + detail * 0.28);
	// At floor-overview scale, soften the cloud contrast so the layout reads clearly.
	float distant = smoothstep(1.0, 3.0, max(fwidth(world_pixel.x), fwidth(world_pixel.y)));
	cloud = mix(cloud, 0.5, distant * 0.68);

	// The distance fields describe the union of all explored rooms and passages.
	vec3 fields = texture(room_shade, world_pixel / map_size).rgb;
	vec2 outside = max(max(-world_pixel, world_pixel - map_size), vec2(0.0));
	vec2 distance = fields.rg * 128.0 + length(outside);
	// Allow for bilinear filtering at tile corners so fog never enters a clear tile.
	vec2 edges = smoothstep(vec2(14.0), vec2(64.0 + 44.0 * broad), distance);
	float edge = mix(edges.x, edges.y, reveal_weight);
	float shade = fields.b;
	vec3 mist = mix(mist_dark, mist_light, cloud);
	mist *= mix(1.0, 0.87, smoothstep(0.82, 1.0, shade));
	float density = mix(0.48, 0.82, cloud) * shade * mix(1.0, 0.82, distant);
	COLOR = vec4(mist, density * edge);
}
