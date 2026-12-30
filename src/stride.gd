## The runner's stride clock: one count of footsteps that the footstep sound
## (GameSounds) and the first-person hands (Hands) both read, so a foot is
## heard landing on the frame the opposite arm reaches the front of its swing.
##
## The player advances it once a physics tick (Player._integrate_forces);
## nothing else writes to it. `phase` counts footsteps as a real number and is
## a whole number at each footfall; `steps` is the number of footfalls so far.
## One stride (one swing of each arm) is two steps, so the hands' cycle is
## phase / 2. The cadence is the sound bible's (STEP_POINTS): 0.5 s a step at a
## walk, 0.28 s flat out.
##
## Not striding (in the air, sliding, or slower than MIN_SPEED) the clock
## stands still. Setting off from a stand the first step comes half a step
## later; after a landing, which is itself a footfall, a whole step later.
class_name Stride
extends RefCounted

const STEP_POINTS := [[1.0, 0.5], [6.0, 0.36], [16.0, 0.28]]   # speed over the surface (m/s) : seconds per step
const MIN_SPEED := 1.0               # slower than this over the surface is standing

var phase := 0.0                     # footsteps so far, a whole number at each footfall
var steps := 0                       # footfalls so far
var striding := false                # feet are running on a surface this tick
var rate := 0.0                      # steps per second now (0 when not striding)

var _resting := true
var _from_air := true

## One physics tick. `speed` is the horizontal speed relative to the surface.
func advance(on_ground: bool, sliding: bool, speed: float, dt: float) -> void:
	striding = on_ground and not sliding and speed >= MIN_SPEED
	if not striding:
		rate = 0.0
		_resting = true
		_from_air = not on_ground
		return
	if _resting:
		_resting = false
		phase = float(steps) + (0.0 if _from_air else 0.5)
	rate = 1.0 / interval(speed)
	phase += dt * rate
	if phase >= float(steps + 1):
		steps += 1

## Seconds between footsteps at a speed relative to the surface.
static func interval(speed: float) -> float:
	if speed <= float(STEP_POINTS[0][0]):
		return float(STEP_POINTS[0][1])
	for i in range(1, STEP_POINTS.size()):
		if speed <= float(STEP_POINTS[i][0]):
			var a: Array = STEP_POINTS[i - 1]
			var b: Array = STEP_POINTS[i]
			return lerpf(float(a[1]), float(b[1]), (speed - float(a[0])) / (float(b[0]) - float(a[0])))
	return float(STEP_POINTS[-1][1])
