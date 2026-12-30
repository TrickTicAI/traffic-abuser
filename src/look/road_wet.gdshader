// Wet asphalt for a road built by Road (vertex colours: dark slabs, pale
// paint): the approved asphalt picture laid over the world, dark and glossy
// when wet with shallow puddles, and paint that catches the light so the
// lane lines read at night.
shader_type spatial;

uniform sampler2D asphalt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wet : hint_range(0.0, 1.0) = 1.0;
uniform float paint_glow = 0.16;
uniform vec3 tint : source_color = vec3(0.62, 0.66, 0.78);

varying vec3 world;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float tone = max(COLOR.r, COLOR.g);
	float paint = smoothstep(0.34, 0.6, tone);
	vec3 tex = texture(asphalt, world.xz * 0.13).rgb;
	// The slabs' alternating tone (the road's own speed cue) survives the picture.
	float slab = clamp(tone / 0.17, 0.8, 1.3);
	float puddle = wet * smoothstep(0.52, 0.74, noise(world.xz * 0.11) * 0.7 + noise(world.xz * 0.37) * 0.3) * (1.0 - paint);
	vec3 road = tex * tint * slab * mix(1.0, 0.4, wet) * mix(1.0, 0.55, puddle);
	vec3 line = vec3(0.86, 0.86, 0.8) * mix(1.0, 0.8, wet);
	ALBEDO = mix(road, line, paint);
	// Not a mirror: at a grazing view a smoother road turns into a sheet of sky. The lights'
	// reflections are drawn as streaks instead (streak.gdshader).
	ROUGHNESS = mix(mix(0.9, 0.52, wet), 0.22, puddle);
	SPECULAR = mix(0.5, 0.3, wet);
	EMISSION = line * paint * paint_glow;
}
