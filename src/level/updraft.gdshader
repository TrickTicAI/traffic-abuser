shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

// Port mist flowing up the spillway sheets. The gust ribbons keep their
// original feathered edges. Both disappear close to the runner's eyes.
uniform bool streamers = false;
varying vec3 local_position;

void vertex() {
	local_position = VERTEX;
}

void fragment() {
	float height = streamers ? local_position.x * 0.65 + 7.8 : local_position.y;
	float across = streamers ? local_position.y : local_position.x * 4.0;
	float phase = height * 1.7 - TIME * 20.0 + 2.5 * sin(across * 3.0);
	float flow = pow(0.5 + 0.5 * sin(phase), 3.0);
	float fade = smoothstep(1.6, 5.0, length(VERTEX)) * (1.0 - smoothstep(10.0, 15.5, height));
	float mist = streamers ? COLOR.a * (0.55 + flow) : (0.075 + 0.18 * flow);
	ALBEDO = mix(vec3(0.14, 0.83, 1.0), vec3(0.78, 1.0, 1.0), flow);
	ALPHA = clamp(mist * fade, 0.0, 1.0);
}
