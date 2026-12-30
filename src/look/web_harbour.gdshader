// Reflect the same skyline that wraps the night sky, without a second
// camera or a screen copy. Ripples stay anchored to the water in metres.
shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform sampler2D skyline : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 ray = normalize(world - CAMERA_POSITION_WORLD);
	float u = atan(ray.x, -ray.z) * (2.0 / PI) + 0.455;
	float depth = max(-ray.y, 0.0);
	// Reuse the asphalt grain at two scales. Sampling the skyline with
	// gradients from the undistorted reflection keeps distant lights crisp.
	vec2 drift = vec2(0.003, 0.009) * TIME;
	float a = texture(grain, world.xz * vec2(0.004, 0.024) + drift).r;
	float b = texture(grain, world.zx * vec2(0.011, 0.003) - drift.yx).r;
	float ripple = clamp((a - b) * 17.0, -1.0, 1.0);
	vec2 uv = vec2(u, 0.91 - depth * 1.35);
	vec2 wave = vec2(u + ripple * 0.004, clamp(uv.y + ripple * 0.097, 0.02, 0.96));
	vec4 light = textureGrad(skyline, wave, dFdx(uv) * 2.5, dFdy(uv) * 2.5);
	float reflection = (1.0 - smoothstep(0.08, 0.54, depth)) * (0.26 + 0.12 * ripple);
	ALBEDO = vec3(0.016, 0.024, 0.062) + vec3(0.78, 0.83, 1.0) * light.rgb * light.a * reflection;
}
