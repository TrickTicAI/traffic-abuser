// The runner's gloves (src/hands/hands.gd). Lit by the scene like anything
// else, with two additions:
//  - depth: each vertex is projected from its view-space point moved toward
//    the eye by depth_scale. Along the same ray it lands on the same pixel,
//    and the whole mesh scales alike, so the picture and its interpolation are
//    unchanged; only its depth is nearer than any wall or truck the body can be
//    against. That works with either depth convention (Forward+ and
//    Compatibility). Never nearer than min_depth, beyond the 0.05 m near plane.
//  - a floor of light: a little of the albedo and a faint rim are emitted, so
//    the gloves read against a night sky without looking lit from inside.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform vec4 albedo : source_color = vec4(0.2, 0.2, 0.2, 1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.8;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float depth_scale = 0.5;
uniform float min_depth = 0.06;
uniform float min_light = 0.10;
uniform vec3 rim_color : source_color = vec3(0.55, 0.62, 0.75);
uniform float rim_strength = 0.22;

void vertex() {
	vec3 view = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float s = clamp(max(depth_scale, min_depth / max(-view.z, 0.0001)), 0.0, 1.0);
	POSITION = PROJECTION_MATRIX * vec4(view * s, 1.0);
}

void fragment() {
	ALBEDO = albedo.rgb;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = albedo.rgb * min_light + rim_color * rim * rim_strength;
}
