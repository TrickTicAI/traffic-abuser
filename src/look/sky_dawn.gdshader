// World 2's sky: a desert dawn, drawn without a picture. The colours are the
// approved sky picture's (art/inputs/w2-sky-b.png): blue-violet overhead,
// through lavender and pink to peach at the horizon, a gold glow where the
// sun is about to rise, and a few long thin clouds lit from below.
shader_type sky;

uniform float energy = 1.0;
uniform float sun_turn = 0.0;        // where the glow is: radians from -z, turning toward +x
uniform float sun_up = 0.085;        // the sun's disc: radians above the horizon
uniform float sun_size = 0.028;      // its radius, radians (larger than life)
uniform float sun_bright = 1.7;      // just over the glow threshold: the one thing in the sky that blooms
uniform vec3 zenith : source_color = vec3(0.43, 0.49, 0.79);
uniform vec3 high : source_color = vec3(0.56, 0.55, 0.82);
uniform vec3 mid : source_color = vec3(0.72, 0.59, 0.75);
uniform vec3 low : source_color = vec3(0.88, 0.61, 0.65);
uniform vec3 rim : source_color = vec3(0.99, 0.66, 0.49);
uniform vec3 glow : source_color = vec3(1.0, 0.84, 0.36);
uniform vec3 below : source_color = vec3(0.66, 0.47, 0.6);
uniform vec3 cloud_far : source_color = vec3(1.0, 0.62, 0.6);
uniform vec3 cloud_near : source_color = vec3(1.0, 0.78, 0.42);
uniform float clouds = 0.55;         // how much of the cloud streaks shows (0 none)

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Value noise that repeats every `wrap` cells along x, so the sky has no seam behind the runner.
float noise(vec2 p, float wrap) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float x0 = mod(i.x, wrap);
	float x1 = mod(i.x + 1.0, wrap);
	return mix(mix(hash(vec2(x0, i.y)), hash(vec2(x1, i.y)), f.x), mix(hash(vec2(x0, i.y + 1.0)), hash(vec2(x1, i.y + 1.0)), f.x), f.y);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float az = mod(atan(d.x, -d.z) - sun_turn + PI, TAU) - PI;      // -PI..PI from the glow
	float el = asin(clamp(d.y, -1.0, 1.0)) / (PI * 0.5);            // 0 at the horizon, 1 overhead
	float t = clamp(el, 0.0, 1.0);
	vec3 c = mix(rim, low, smoothstep(0.0, 0.1, t));
	c = mix(c, mid, smoothstep(0.07, 0.26, t));
	c = mix(c, high, smoothstep(0.22, 0.48, t));
	c = mix(c, zenith, smoothstep(0.42, 0.85, t));
	// The glow: wide and low, with a hotter heart where the sun will come up.
	float wide = exp(-az * az / 0.72) * exp(-t / 0.13);
	float heart = exp(-az * az / 0.05) * exp(-t / 0.05);
	c = mix(c, glow, clamp(wide * 0.85, 0.0, 1.0));
	c += vec3(1.0, 0.9, 0.62) * heart * 0.35;
	// The sun itself, just clear of the far rim, behind the clouds.
	vec3 to_sun = vec3(sin(sun_turn) * cos(sun_up), sin(sun_up), -cos(sun_turn) * cos(sun_up));
	float off = acos(clamp(dot(d, to_sun), -1.0, 1.0));
	c += vec3(1.0, 0.78, 0.5) * exp(-off * off / 0.01) * 0.3;
	c = mix(c, vec3(1.0, 0.94, 0.74) * sun_bright, 1.0 - smoothstep(sun_size * 0.82, sun_size, off));
	// Long thin clouds between 9 and 50 degrees up, slanting a little, lit pink far from the sun and gold near it.
	float turn = (az + PI) / TAU;                                   // 0..1 round the horizon
	vec2 q = vec2(turn * 14.0, (t + turn * 0.16) * 30.0);
	float n = noise(q, 14.0) * 0.62 + noise(q * vec2(2.0, 2.6) + 7.3, 28.0) * 0.38;
	float streak = smoothstep(0.6, 0.82, n) * smoothstep(0.09, 0.17, t) * (1.0 - smoothstep(0.38, 0.58, t));
	vec3 lit = mix(cloud_far, cloud_near, exp(-az * az / 1.6));
	c = mix(c, lit, streak * clouds);
	// Under the horizon: haze, for whatever the ground does not cover.
	c = mix(c, below, smoothstep(0.0, -0.06, el));
	COLOR = c * energy;
}
