shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never;

// The same night suit under any sky. Pale green edges and ice-blue cloth
// keep the silhouette separate from the red and amber warning lights.
uniform float fade : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float light = 0.5 + 0.5 * dot(NORMAL, normalize(vec3(-0.5, 0.9, 0.3)));
	float weave = smoothstep(0.0, 0.19, COLOR.b);
	float tape = smoothstep(0.45, 0.85, COLOR.r - COLOR.b);
	vec3 shell = mix(vec3(0.01, 0.07, 0.21), vec3(0.20, 0.80, 1.0), weave);
	vec3 rim = vec3(0.28, 1.0, 0.88);
	ALBEDO = mix(shell * (0.46 + light) + rim * edge * 1.6, vec3(1.75, 0.75, 0.16), tape);
	ALPHA = fade * (0.4 + 0.28 * edge + 0.31 * tape);
}
