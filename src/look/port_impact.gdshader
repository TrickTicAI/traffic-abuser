// The first 32 instances strike sparks. The rest carry a softer dust ring
// or a rising smoke plume. Positions are in world metres, quads in eye space.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;

uniform float age;
uniform int kind;
varying vec4 tint;
varying float soft;

void vertex() {
	float i = float(INSTANCE_ID);
	float a = i * 2.39996;
	vec2 ray = vec2(cos(a), sin(a));
	float seed = fract(i * 0.75488);
	float t = max(0.0, age - 0.09 * seed);
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 p;
	vec2 corner = UV - 0.5;
	if (i < 32.0 || kind == 3) {
		soft = 0.0;
		vec3 v = vec3(ray.x, 0.35 + fract(i * 0.56984), ray.y) * (5.0 + seed * 9.0);
		if (kind == 2) { v *= 1.55; }
		p = centre + v * t - vec3(0.0, 13.0 * t * t, 0.0);
		vec2 dir = normalize((VIEW_MATRIX * vec4(v - vec3(0.0, 26.0 * t, 0.0), 0.0)).xy + 0.0001);
		VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		VERTEX.xy += dir * (0.35 + seed * 0.6) * corner.y + vec2(-dir.y, dir.x) * 0.067 * corner.x;
		tint = vec4(7.0, 1.4 + seed, 0.14, (1.0 - smoothstep(0.12, 0.56, t)) * step(0.001, t));
	} else {
		soft = 1.0;
		bool dust = kind == 0;
		float life = dust ? 1.1 : (kind == 1 ? 3.6 : 2.4);
		float u = clamp((age - seed * life * 0.38) / (life * 0.62), 0.0, 1.0);
		float spread = dust ? 1.0 + 4.6 * u : (kind == 2 ? 5.0 : 1.4) * (0.3 + u);
		p = centre + vec3(ray.x * spread + u, (dust ? 1.3 : 9.0) * u, ray.y * spread);
		VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		VERTEX.xy += corner * (1.4 + 4.0 * u + seed);
		vec3 ash = dust ? vec3(0.54, 0.35, 0.19) : vec3(0.048, 0.044, 0.06);
		if (kind == 2) { ash += vec3(4.0, 0.75, 0.07) * (1.0 - smoothstep(0.0, 0.48, u)); }
		tint = vec4(ash, 0.65 * smoothstep(0.0, 0.13, u) * (1.0 - u));
	}
}

void fragment() {
	vec2 r = UV * 2.0 - 1.0;
	float feather = 1.0 - smoothstep(0.0, 1.0, dot(r, r));
	ALBEDO = tint.rgb;
	ALPHA = tint.a * mix(sqrt(feather), feather * feather, soft);
}
