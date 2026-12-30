// A lamp that pulses: the lights that mark a kicker's lip, a gap's far rim and
// its landing apron (LevelGapMarks). Unshaded and bright, so it reads at night
// and against a dawn sky alike; `phase` staggers lamps into a chase.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 color : source_color = vec4(1.0, 0.6, 0.1, 1.0);
uniform float energy = 3.0;
uniform float rate = 1.2;      // pulses per second (0: steady)
uniform float phase = 0.0;     // radians
uniform float low = 0.45;      // the dimmest point of a pulse, of the brightest

void fragment() {
	float p = rate <= 0.0 ? 1.0 : low + (1.0 - low) * (0.5 + 0.5 * sin(TIME * rate * 6.2831853 + phase));
	ALBEDO = color.rgb * energy * p;
}
