// World 1's sky: the approved night-sky picture wrapped round the horizon
// (mirrored, so there is no seam), its glow kept low, dark above and below.
shader_type sky;

uniform sampler2D picture : source_color, filter_linear, repeat_enable;
uniform float energy = 1.0;
uniform float reach = 0.62;          // the picture's top row sits at this fraction of the way to the zenith
uniform float horizon = 0.9;         // the picture's row at the horizon (its lowest rows are a hotter glow than the scene wants)
uniform float low = 0.6;             // < 1 keeps the glow near the horizon
uniform vec3 below : source_color = vec3(0.012, 0.016, 0.03);

uniform sampler2D skyline : source_color, filter_linear_mipmap, repeat_enable;
uniform bool harbour = false;

void sky() {
	vec3 d = normalize(EYEDIR);
	float azimuth = atan(d.x, -d.z) / PI;
	float u = abs(azimuth);
	float el = asin(clamp(d.y, -1.0, 1.0)) / (PI * 0.5);
	float v = 1.0 - pow(clamp(el / reach, 0.0, 1.0), low);
	vec3 c = texture(picture, vec2(u * 0.96 + 0.02, clamp(v, 0.02, horizon))).rgb;
	// Under the horizon: the glow dies away into the dark.
	c = mix(c, below, smoothstep(0.0, -0.08, el));
	if (harbour) {
		float band = 0.93 - el / 0.25;
		vec4 port = texture(skyline, vec2(azimuth * 2.0 + 0.455, clamp(band, 0.002, 0.998)));
		float opacity = (1.0 - smoothstep(0.95, 1.0, band)) * smoothstep(0.0, 0.04, band);
		c = mix(c, port.rgb * vec3(0.90, 0.90, 1.05) + vec3(0.028, 0.016, 0.055), opacity * port.a * 0.88);
	}
	COLOR = c * energy;
}
