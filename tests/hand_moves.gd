## Independent inventory for the mixer, rig proof and moment tests.
extends RefCounted

const RUNS := ["run", "surge1", "surge2", "surge3", "sprint"]
const STRIDES := ["jog"] + RUNS
const LOOPS := ["idle", "ride", "air", "reach", "fall", "slide"] + STRIDES
const OVERLAYS := ["slow_motion", "pulse_launcher", "truck_call", "shield", "coin_magnet", "freeze",
	"pickup", "coin", "streak", "near_miss", "checkpoint"]
const POWERS := ["air_dash", "spring_heels", "jet_burst", "grapple", "airbag", "stomp", "nitro",
	"slow_motion", "pulse_launcher", "truck_call", "shield", "coin_magnet", "freeze"]
const ACTIONS := ["jump", "coyote", "slide_jump", "double_jump", "land_soft", "land", "land_hard",
	"slide_in", "catch", "climb", "ledge_assist", "wall_kick_l", "wall_kick_r", "wall_kick_f", "bounce",
	"pickup", "coin", "streak", "near_miss", "checkpoint", "thrown", "save", "death", "finish1", "finish2", "finish3"] + POWERS

static func takes(moves: Array) -> Array:
	var out := []
	for move: String in moves:
		out.append_array([move, move + "_b", move + "_c"])
	return out
