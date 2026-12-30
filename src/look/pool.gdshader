// The pool of light a lamp throws on its road: a strip of the road's own
// surface, with UV = metres from the point under the lamp. Additive and
// unlit: it stands in for a real light on all but the few lamps near the
// runner.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform float radius = 13.0;
uniform float strength = 0.16;

void fragment() {
	float r = clamp(length(UV) / radius, 0.0, 1.0);
	float a = 1.0 - r * r;
	ALBEDO = COLOR.rgb * a * a * strength;
}
