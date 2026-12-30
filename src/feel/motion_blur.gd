## Motion blur at speed (setting motion_blur): the picture is smeared toward
## the middle of the view, more the farther a point is from it, so the world
## rushing past the edges streaks while the middle (the next roof, the
## landing) stays sharp. One screen-space pass over the 3D picture, under the
## speed lines and the HUD: a canvas shader that reads the screen and averages
## TAPS samples along the line to the middle, each pixel's samples shifted by
## a little noise so the steps between them read as grain, not copies. It runs
## on both renderers (Forward+ in the download build, Compatibility on the
## web; both checked on a screen capture) and costs nothing at rest: at 0 it
## is hidden, and nothing reads the screen.
##
## Looks only; Feel sets `intensity` (0..1) every drawn frame from the speed
## over the road (Feel.motion_blur_intensity).
class_name MotionBlur
extends ColorRect

const TAPS := 8                       # samples along the line to the middle
const LENGTH := 0.07                  # at full intensity, a point at the corner is smeared over this share of its way to the middle
const CLEAR := 0.32                   # within this share of the way from the middle to the corner nothing is blurred...
const FULL := 0.85                    # ...and from here out the blur is at its full length

const SHADER := """
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float amount = 0.0;
uniform float clear_from = 0.32;
uniform float full_at = 0.85;
uniform int taps = 8;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 to_mid = vec2(0.5) - uv;
	// How far out the point is: 0 in the middle, 1 at a corner.
	float out_share = length(to_mid) / length(vec2(0.5));
	float k = amount * smoothstep(clear_from, full_at, out_share);
	vec4 sum = texture(screen, uv);
	if (k > 0.0005) {
		// A different start per pixel (interleaved gradient noise) turns the
		// steps between the samples into a fine grain instead of copies.
		float j = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		sum = vec4(0.0);
		for (int i = 0; i < taps; i++) {
			sum += texture(screen, uv + to_mid * k * (float(i) + j) / float(taps));
		}
		sum /= float(taps);
	}
	COLOR = vec4(sum.rgb, 1.0);
}
"""

static var _shader: Shader = null

var intensity := 0.0:                 # 0..1; set by Feel
	set(v):
		intensity = clampf(v, 0.0, 1.0)
		var on := intensity > 0.01
		if visible != on:
			visible = on
		if on:
			(material as ShaderMaterial).set_shader_parameter("amount", LENGTH * intensity)

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color.WHITE
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("clear_from", CLEAR)
	m.set_shader_parameter("full_at", FULL)
	m.set_shader_parameter("taps", TAPS)
	material = m
	visible = false

## The smear at the screen's corner now, as a share of the way to the middle (0 when off).
func corner_smear() -> float:
	return LENGTH * intensity if visible else 0.0
