## Shuffle each move independently. Keep the bags across retries and avoid
## consuming the simulation's RNG (a bot must drive the same course either way).
extends RefCounted

const SUFFIXES := ["", "_b", "_c"]
const CROSSFADE := 0.13
var _rng := RandomNumberGenerator.new()
var _bags := {}
var _last := {}
var _playing := {}

func pick(move: String) -> String:
	var bag: Array = _bags.get(move, [])
	if bag.is_empty():
		bag = SUFFIXES.duplicate()
		_bags[move] = bag
	var i := _rng.randi_range(0, bag.size() - 1)
	if move + String(bag[i]) == _last.get(move, ""):
		# A repeated choice is possible only at the start of a fresh bag.
		i = (i + _rng.randi_range(1, bag.size() - 1)) % bag.size()
	var take := move + String(bag.pop_at(i))
	_last[move] = take
	return take

func reset_loops() -> void:
	_playing.clear()

## Resolve the visible loops once per draw. A loop changes on re-entry or
## wrap. Sample both takes at the same phase while the outgoing one fades.
## Applying the pose again at a different FOV must never draw another take.
func mix(parts: Array, clips: Dictionary, dt: float) -> Array:
	var next := {}
	var layers := []
	for part: Array in parts:
		var move: String = part[0]
		var time: float = part[1]
		var weight: float = part[2]
		if move == "kill_switch_hold":
			layers.append(part)
			continue
		var playing: Dictionary = _playing.get(move, {})
		if playing.is_empty():
			playing = {"take": pick(move), "fade": 1.0, "time": time}
		elif float(playing.time) - time > (clips[move] as Animation).length * 0.5:
			playing.previous = playing.take
			playing.take = pick(move)
			playing.fade = 0.0
		playing.time = time
		next[move] = playing
		if playing.fade < 1.0:
			playing.fade = minf(1.0, playing.fade + dt / CROSSFADE)
			var x: float = playing.fade
			var share := smoothstep(0.0, 1.0, x)
			if share < 1.0:
				layers.append([playing.previous, time, weight * (1.0 - share)])
			weight *= share
		if weight > 0.0:
			layers.append([playing.take, time, weight])
	_playing = next
	return layers
