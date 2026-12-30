// Fixed lights and paint on static port meshes share a WebGL draw.
shader_type spatial;
render_mode cull_disabled;

varying vec3 glow;

void vertex() {
	glow = CUSTOM0.rgb;
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = UV.x;
	METALLIC = UV.y;
	EMISSION = glow;
}
