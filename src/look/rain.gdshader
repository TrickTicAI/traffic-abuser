// Rain round the camera with no simulation: every streak has a fixed place
// in a box, falls with TIME and wraps round the camera. A streak is as long
// as the rain travels across the view in one exposure, so standing still it
// is a short drop and at speed a long slanted line coming at the runner.
//
// Mesh: four vertices per streak at its place in the box; UV = the corner.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, fog_disabled;

uniform vec3 box = vec3(30.0, 16.0, 30.0);
uniform vec3 fall = vec3(1.5, -19.0, 0.5);        // the rain's velocity in the world
uniform vec3 apparent = vec3(1.5, -19.0, 0.5);    // ...and as the camera sees it (minus the camera's own)
uniform float exposure = 0.014;                    // seconds
uniform float width = 0.006;
uniform vec4 colour : source_color = vec4(0.62, 0.7, 0.85, 0.3);

varying float fade;

void vertex() {
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 p = VERTEX + fall * TIME;
	p = mod(p - cam, box) - box * 0.5 + cam;
	vec3 streak = apparent * exposure;
	vec3 to_eye = normalize(cam - p);
	vec3 side = normalize(cross(streak, to_eye) + vec3(0.0001));
	vec3 w = p - streak * UV.y + side * (UV.x - 0.5) * width * (1.0 + length(p - cam) * 0.25);
	float d = length(p - cam);
	// Nothing in the face, nothing at the box's edge (so the wrap never shows).
	fade = smoothstep(1.5, 4.0, d) * smoothstep(box.x * 0.5, box.x * 0.34, d) * colour.a;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
}

void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	ALBEDO = colour.rgb * fade * (1.0 - x * x) * sin(UV.y * PI);
}
