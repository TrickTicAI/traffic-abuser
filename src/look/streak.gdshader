// A light's reflection in the wet road: a streak on the road between the
// point under the light and the eye, drawn where a mirror would show the
// light and stretched toward the eye as a rough wet surface does.
//
// Mesh: four vertices per light, all at the point of the road under it;
// NORMAL = the road's up, UV = the corner (0..1), UV2.x = the light's height
// above the road, UV2.y = its strength, COLOR = its colour.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float width = 1.0;           // metres across at the light's foot
uniform float strength = 1.0;
uniform float far = 260.0;           // gone beyond this distance

varying float fade;
varying vec3 at;

void vertex() {
	vec3 foot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 eye = CAMERA_POSITION_WORLD - foot;
	float e = dot(eye, n);
	vec3 along = eye - n * e;
	float dist = max(length(along), 0.001);
	vec3 axis = along / dist;
	float h = max(UV2.x, 0.1);
	float ee = max(e, 0.3);
	float mirror = dist * h / (h + ee);
	float half_len = clamp(mirror * 0.48 + h * 0.25, 0.6, 24.0);
	float w = width * (0.48 + min(dist, 110.0) * 0.006);
	vec3 p = foot + axis * (mirror + (UV.y * 2.0 - 1.0) * half_len) + cross(n, axis) * (UV.x * 2.0 - 1.0) * w + n * 0.035;
	// Strong at a grazing view, weak looking down on it; nothing from below the road.
	float graze = 1.0 - ee / sqrt(ee * ee + dist * dist);
	// ...and nothing from near the road's own level, where the streak would lie across the whole view.
	fade = UV2.y * strength * smoothstep(0.05, 0.75, graze) * (1.0 - smoothstep(far * 0.45, far, dist)) * smoothstep(0.8, 2.6, e);
	at = p;
	// All four corners have the same fade. Collapse fully faded streaks
	// before rasterization, especially those projected from the upper road.
	VERTEX = fade == 0.0 ? vec3(0.0, 0.0, -1.0) : (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(n, 0.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	// The projected quad can span a bend, a missing deck or even open
	// sky. Require an opaque receiver on the plane under the light.
	// Compare height, not distance along a grazing view ray.
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, mix(CLIP_SPACE_FAR, 1.0, depth), 1.0);
	float gap = abs(dot(hit.xyz / hit.w - VERTEX, NORMAL));
	float contact = 1.0 - smoothstep(0.065, 0.15, gap);
	float x = UV.x * 2.0 - 1.0;
	float y = UV.y * 2.0 - 1.0;
	// Brightest in the middle and toward the light's end, thinning out toward the eye.
	float a = exp(-x * x * 6.0) * (1.0 - y * y) * (1.0 - y * y) * mix(1.0, 0.55, UV.y);
	// Broken up softly, as on a rough wet surface.
	a *= 0.55 + 0.45 * noise(at.xz * 2.3);
	ALBEDO = COLOR.rgb * a * fade * contact;
}
