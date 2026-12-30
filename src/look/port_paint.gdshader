// DressKit stores untextured, opaque port materials in each vertex.
shader_type spatial;
render_mode cull_disabled;

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = UV.x;
	METALLIC = UV.y;
}
