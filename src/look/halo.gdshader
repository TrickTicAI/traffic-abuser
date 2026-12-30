// A lamp's halo or light shaft (the kit's fx_* and beam_* parts): the model
// carries the colour and the falloff in its vertex colours. Drawn additive
// and unlit, so many of them cost little and need no sorting.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float energy = 1.0;

void fragment() {
	ALBEDO = COLOR.rgb * COLOR.a * energy;
}
