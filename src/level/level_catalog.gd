## The vocabulary a level may use: vehicle kinds, flow behaviours, hazard
## types, event triggers and actions, surfaces, difficulties, and the movement
## numbers the reach rules are worked out from. The builder refuses a word that
## is not here, so a level cannot name something the game does not know.
##
## Units everywhere in the level system: metres, seconds, metres per second.
## `s` is distance along the road's driving line; `side` is metres to the
## right of it; lanes are numbered from the left starting at 1 (L1 is the
## left lane). A vehicle's place is where its front bumper is.
class_name LevelCatalog
extends RefCounted

const FORMAT := 1
const LANE_WIDTH := 3.6

## Movement numbers used by the reach rules (the design notes,
## "Movement specification"). tests/level asserts the derived jump results
## against the table's own "Jump result" row.
const RUN_SPEED := 10.0
const FLOW_SPEED_STEP := 0.75
const JUMP_SPEED := 9.2
const DOUBLE_JUMP_SPEED := 8.5
const GRAVITY_UP := 22.0
const GRAVITY_DOWN := 30.0
const STAND_HEIGHT := 1.8
const SLIDE_HEIGHT := 1.0
const CAPSULE_RADIUS := 0.34

## Vehicle kinds. `length` and `width` are the body and `top` is the height of
## the main roof above the road. `tops` lists every surface a runner can stand
## on as [from, to, height, width, optional right offset]. The offset defaults
## to zero for a centred roof. `from` and `to` are metres ahead of the
## vehicle's middle (negative is behind it). The surfaces of one vehicle are
## joined: a runner gets from one to the next without leaving the vehicle.
## They are the tops of the hulls that collide (assets/models/<model>.hull.json;
## tests/level/test_catalog.gd holds them to it). A kind with `cargo: true`
## carries the model's strapped cargo and counts its tops; the others are spawned empty. `built: false` means the model
## does not exist yet: a level may use it, and the validator says so.
const VEHICLES := {
	"van": {"length": 7.0, "width": 2.5, "top": 3.2, "tops": [[-3.5, 1.6, 3.2, 2.5], [1.6, 2.9, 2.5, 2.24]], "built": true,
		"role": "the standard platform"},
	"carrier": {"length": 18.0, "width": 2.6, "top": 3.8, "tops": [[-3.5, 9.0, 3.8, 2.6], [-6.25, -3.5, 3.25, 2.6], [-9.05, -6.25, 1.95, 2.6]], "built": true,
		"role": "a moving ramp: lower deck 1.2 m at the back, upper deck 3.8 m"},
	"tanker": {"length": 13.0, "width": 2.6, "top": 3.47, "tops": [[-6.1, 3.5, 3.47, 0.7], [4.0, 5.9, 2.9, 2.24]], "built": true,
		"role": "narrow footing"},
	"fuel_tanker": {"length": 13.0, "width": 2.6, "top": 3.47, "tops": [[-6.1, 3.5, 3.47, 0.7], [4.0, 5.9, 2.9, 2.24]], "built": true,
		"model": "tanker", "explodes": true, "role": "explodes 2 s after it is wrecked"},
	"flatbed": {"length": 14.0, "width": 2.6, "top": 1.4, "tops": [[-7.0, 4.04, 1.4, 2.6], [4.4, 6.4, 2.9, 2.24]], "built": true,
		"role": "low platform: an empty 11 m deck behind a cab"},
	"flatbed_crates": {"length": 14.0, "width": 2.6, "top": 4.0, "cargo": true, "model": "flatbed", "empty": "flatbed",
		"tops": [[-7.0, -5.55, 1.4, 2.6], [-5.55, -4.25, 2.7, 1.3], [-4.15, 4.1, 4.0, 1.3], [4.4, 6.4, 2.9, 2.24]], "built": true,
		"role": "a flatbed loaded with a row of crates 4.0 m high; they spill when it wrecks, and a load_spill makes it shed them (it is then a `flatbed`)"},
	"sweeper": {"length": 5.0, "width": 2.3, "top": 2.2, "tops": [[-2.34, 1.84, 2.2, 2.1]], "built": true,
		"role": "slow moving obstacle"},
	# The bed is not a hull shape: it moves (LevelDump; tops are the cab and the
	# floor lowered, rear first; `bed` is its hinge, ahead of the middle, and size).
	"dump_truck": {"length": 9.0, "width": 2.6, "top": 3.1,
		"tops": [[-4.5, -2.5, 1.7, 2.4], [-2.5, -0.5, 1.7, 2.4], [-0.5, 1.5, 1.7, 2.4], [1.5, 4.5, 3.1, 2.3]], "built": true,
		"bed": {"hinge": -4.5, "floor": 1.7, "length": 6.0, "width": 2.4, "pad": 2.0},
		"role": "a cab roof that never moves and a bed hinged at its rear: tipped (the tip behaviour) it is a ramp on wheels, kicked (kick) it throws what stands on its front 2 m pad"},
	# The road train of World 2 (assets/models/double.hull.json): a cab-over tractor
	# 2.94 m, then two box trailers with flat 4.0 m roofs and a 1.28 m hitch gap
	# between them. One rigid body in the game (the art's yaw parts are not used).
	"double_trailer": {"length": 24.0, "width": 2.74, "top": 4.0, "model": "double",
		"tops": [[9.63, 10.85, 2.94, 2.24], [-0.81, 9.0, 4.0, 2.38], [-11.9, -2.09, 4.0, 2.38]], "built": true,
		"role": "a road train: two 10 m box trailers with flat 4.0 m roofs, a 1.28 m hitch gap between them, a low cab in front"},
	# Narrow strips beside the three raised fittings remain at saloon height.
	"bus": {"length": 14.9, "width": 2.47, "top": 3.1, "built": true,
		"tops": [[2.65, 6.42, 3.1, 2.35], [-7.39, -2.51, 3.1, 2.35],
			[-2.51, 2.65, 3.1, 0.405, -0.9725], [-2.51, 2.65, 3.1, 0.405, 0.9725],
			[0.66, 2.65, 3.39, 1.54], [0.26, 0.66, 3.1, 2.35], [-0.91, 0.26, 3.44, 1.54],
			[-1.32, -0.91, 3.1, 2.35], [-2.51, -1.32, 3.44, 1.54]],
		"role": "a long roof with a battery and two air conditioners to step over"},
	# Allow for the boom overhanging both bumpers. Only the left of the cab is exposed.
	"crane_truck": {"length": 17.0, "width": 2.76, "top": 3.6, "built": true,
		"tops": [[-8.06, 8.45, 3.6, 1.68, 0.54], [3.48, 4.85, 2.77, 0.78, -0.73]],
		"role": "a fixed, narrow bridge along the stowed boom"},
	# Reach samples the continuous deck at six midpoints, then the steeper lip.
	"ramp_truck": {"length": 13.0, "width": 2.5, "top": 4.12, "model": "ramp", "built": true,
		"tops": [[-6.46, -4.85, 1.42, 2.36], [-4.85, -3.25, 1.85, 2.36], [-3.25, -1.64, 2.28, 2.36],
			[-1.64, -0.03, 2.72, 2.36], [-0.03, 1.57, 3.15, 2.36], [1.57, 3.18, 3.58, 2.36],
			[3.18, 3.98, 3.96, 2.36]],
		"role": "fixed ramp from 1.2 m to a 4.12 m lip, without a boost pad"},
	"boost_truck": {"length": 9.0, "width": 2.6, "top": 3.4, "tops": [[-4.4, 2.13, 3.4, 2.34]], "built": true,
		"model": "boost", "pad": [-4.2, 1.93, 2.12], "pad_speed": 6.0,
		"role": "a roof pad that adds 6 m/s forward on a landing; a cab 2.4 m long and lower than the roof in front"},
	# Not a vehicle: a falling container once it has landed (falling_container). The plan
	# keeps it as a stopped wreck in its lane, so traffic stops behind it and a runner can
	# stand on it; the hazard builds the body.
	# Not a vehicle: a girder a drop hazard landed across a lane (LevelAbove), one per lane.
	"girder": {"length": 0.87, "width": 3.6, "top": 1.04, "tops": [[-0.435, 0.435, 1.04, 3.6]], "built": false,
		"prop": true, "role": "a landed girder: a low safe obstacle that stays"},
	"container": {"length": 12.0, "width": 2.44, "top": 2.6, "tops": [[-6.0, 6.0, 2.6, 2.44]], "built": false,
		"prop": true, "role": "a landed container: a safe obstacle that stays"},
	# Not a vehicle: a boulder a chute left in its lane (falling_object, LevelRocks). Deadly to
	# touch: the route search counts standing on it as death; traffic goes round it (go_round).
	"boulder": {"length": 3.0, "width": 3.0, "top": 3.0, "tops": [[-1.5, 1.5, 3.0, 3.0]], "built": false,
		"prop": true, "deadly": true, "role": "a landed boulder: a deadly obstacle that stays"},
	# Fixtures: things that never move, that the plan carries in its list of
	# vehicles so the route search, the reach rules and a section's start can use
	# them as a place to stand (b.fixture(id, kind, lane, front_at)). `under` is
	# the height of the solid underside: a jump has to clear the slab between
	# `under` and `top`. `skirt` is the lower edge of what hangs from it (sign
	# housings, a striped valance): a rider carried in on a roof whose head is
	# above that is thrown off. Vehicles pass under both.
	"toll_canopy": {"length": 12.0, "width": 13.2, "top": 4.9, "tops": [[-6.0, 6.0, 4.9, 13.2]], "built": true,
		"fixture": true, "under": 4.5, "skirt": 4.1, "role": "the roof over the toll booths of a three-lane road: safe on top, solid below"},
	# A fixed structure below the road: its top is negative (metres under the road surface).
	"ledge": {"length": 70.0, "width": 8.0, "top": -8.0, "tops": [[-35.0, 35.0, -8.0, 8.0]], "built": true,
		"fixture": true, "under": -9.0, "model": "w2_ledge",
		"role": "an old road deck on the gorge wall 8 m below the road (2-6 Devil's Draft): the Leap lands on it; its origin is the middle, the upstream edge 35 m back"},
	# What a broadside leaves across the road (LevelOncoming): the truck lying
	# square across every lane, carried by the plan as one fixed slab per lane,
	# solid from the road up. The deck is a carrier's upper deck, the tail its ramp.
	"broadside_deck": {"length": 2.6, "width": 3.6, "top": 3.85, "tops": [[-1.3, 1.3, 3.85, 3.6]], "built": true,
		"fixture": true, "under": 0.0, "unseen": true, "role": "one lane's width of a truck lying across the road: its deck"},
	"broadside_tail": {"length": 2.6, "width": 3.6, "top": 1.95, "tops": [[-1.3, 1.3, 1.95, 3.6]], "built": true,
		"fixture": true, "under": 0.0, "unseen": true, "role": "one lane's width of a truck lying across the road: its low end"},
}

## A fuel tanker's blast (the maintainer's ruling, the design notes): from its
## strobe to the blast, the distances from the tank's centre it kills, throws and
## wrecks vehicles within, and the throw's speed at the kill radius and at the throw radius.
const BLAST := {"fuse": 2.0, "kill": 5.0, "throw": 15.0, "wreck": 8.0, "throw_near": 18.0, "throw_far": 6.0}

const SURFACES := ["asphalt", "ice", "metal_grating"]

## Flow behaviours. Every behaviour may also carry a selector: `only` (a list
## of vehicle numbers in the flow) or `every` and `offset` (every n-th vehicle).
## "hold lane" is what a vehicle does when no behaviour applies.
const BEHAVIOURS := {
	"weave": {"required": ["lanes", "period"], "optional": {"phase": 0.0, "stagger": 0.0},
		"about": "swap between two lanes: lanes[0] for half a period, lanes[1] for the other half"},
	"brake_wave": {"required": ["start", "to_speed", "hold"], "optional": {"stagger": 0.4, "repeat": 0.0, "from": -1.0, "until": -1.0},
		"about": "from `start` seconds the front vehicle slows to `to_speed` for `hold` seconds; each one behind follows `stagger` seconds later; with `from`/`until` only vehicles between those distances take part"},
	"speed_zone": {"required": ["from", "to", "speed"], "optional": {},
		"about": "drive at `speed` between two distances along the road"},
	"swerve": {"required": ["at", "to_lane"], "optional": {"back_at": -1.0, "warn": 1.0},
		"about": "change to `to_lane` on passing `at`; return to the old lane on passing `back_at`; with `warn`, signal that long first and move quickly (LevelSideways)"},
	"lane_change": {"required": ["at", "to_lane", "warn"], "optional": {}, "about": "signal `warn` s, then change to `to_lane` as the front reaches `at` (LevelSideways)"},
	"cut_in": {"required": ["at", "to_lane", "warn"], "optional": {}, "about": "signal `warn` s, then a sharp change into `to_lane` (a lane in 1 s) as the front reaches `at` (LevelSideways)"},
	"swerve_round": {"required": ["at", "side", "warn"], "optional": {}, "about": "signal `warn` s, then out one lane to `side` and back 20 m later, round something in its lane (LevelSideways)"},
	"off_map": {"required": ["at", "side", "warn"], "optional": {}, "about": "signal `warn` s, then on a straight leave the road from the outer lane over the `side` edge and fall off the map (LevelSideways)"},
	"go_round": {"required": [], "optional": {"lanes": []},
		"about": "a rock or a wreck in its lane ahead: pull out to a neighbouring lane with room (only `lanes` when given) and come back past it; with no room, stop short of it (LevelRocks)"},
	"leave_slots": {"required": ["from", "room"], "optional": {"to": -1.0},
		"about": "from `from` (until `to`) each selected vehicle (.every(n, offset)) holds back so `room` metres stay free between it and the one ahead: a slot a merging vehicle takes (LevelTaper)"},
	"merge": {"required": ["taper"], "optional": {},
		"about": "a vehicle in a lane a lane_taper closes looks for a slot in the taper's `into` lane, signals 1.2 s and moves over in 1.0 s; with no slot it brakes and stands before the lane's end (LevelTaper)"},
	"take_ramp": {"required": ["ramp"], "optional": {"speed": -1.0},
		"about": "line up with a ramp of the road 80 m before it and hit it at `speed`"},
	"wreck_at": {"required": ["at"], "optional": {"warn": 1.2},
		"about": "the driver is lost on passing `at`: the vehicle becomes a wreck, after `warn` seconds of hazard lights"},
	"slide_wide": {"required": ["at"], "optional": {"warn": 2.0, "dir": 0}, "about": "the vehicle signals from `warn` s before its front reaches `at` and there loses the bend: it slides off the road to `dir` (+1 right, -1 left, 0 the outside of the arc) and is gone (LevelSlide)"},
	"leaves": {"required": [], "optional": {"mode": "swerve_off", "side": "out", "exit": ""}, "about": "after HOLD_TIME s of carrying the runner the vehicle signals LEAVE_SIGNAL s and leaves by `mode`: swerve_off (side out|left|right), exit (exit id), brake, tip or road_end; in a level that says b.rules(\"build3\") (LevelHold)"},

	"tip": {"required": ["at", "lower"], "optional": {"angle": 30.0, "raise": 1.5, "drop": 2.0, "strobe": 0.8, "strobe_easy": 1.2},
		"about": "a dump truck's bed (LevelDump): on passing `at` the cab strobes amber for `strobe` seconds (`strobe_easy` on Easy), then the bed lifts to `angle` degrees in `raise` seconds and stays up, a ramp to run up; on passing `lower` it comes down in `drop` seconds. A truck already past `at` when it appears has its bed up"},
	"kick": {"required": ["lines"], "optional": {"angle": 35.0, "raise": 0.3, "raise_brutal": -1.0, "lines_brutal": [], "hold": 1.5, "drop": 2.0, "strobe": 0.8, "strobe_easy": 1.2},
		"about": "a dump truck's bed kicks at each distance in `lines`: `strobe` seconds of amber (`strobe_easy` on Easy), then up to `angle` degrees in `raise` seconds at a steady rate (`raise_brutal` on Brutal when set), stopping dead, which throws whatever stands on its front 2 m pad; it holds `hold` seconds and comes down in `drop` seconds (LevelDump)"},
	"take_exit": {"required": ["exit"], "optional": {"signal": 200.0},
		"about": "leave the road by one of its exits; indicators blink from `signal` metres before it"},
	"queue": {"required": ["at"], "optional": {"signal": "", "gap": 2.0, "brake": 4.0, "accel": 3.0, "to_speed": 22.0, "stagger": 0.2, "commit": 8.0,
			"catch": 0.0, "catch_kind": "flatbed", "catch_brake": 6.0},
		"about": "stop with the front at the stop line `at`, `gap` metres behind the vehicle ahead, braking at `brake` m/s2; with `signal` (a booth_lamps hazard) go on its green for this lane: the front one accelerates at `accel` to `to_speed`, each next one `stagger` seconds later, and on amber one more than `commit` metres short stops. Without a signal the queue never moves (see LevelQueue). With a `spillway_leaf` as the signal a vehicle passes only while it is green and it can be off the leaf before it rises; `catch` (metres from the leaf's free end to their front; a size) stops the flow's empty `catch_kind` vehicles there through one rise: the catchers (LevelLeaf)"},
}
const SELECTOR_KEYS := ["only", "every", "offset"]

## Hazard types. `params` lists what a level may set, with defaults.
## `effect` is how the plan treats a runner who does nothing:
##   roof_sweep  kills a standing runner whose head is above `clearance`
##   lane_kill   kills a runner in its lanes while it is active
##   lane_block  wrecks vehicles that reach it in its lanes; safe to stand on
##   push        moves the runner, never kills by itself
##   blast       sets off one fuel tanker (LevelFire): its blast kills, throws and wrecks
##   front       a fire front that runs up the road (LevelFire): kills what it catches
##   rock        a boulder (LevelRocks): kills and wrecks what it lands on, throws within 5 m, leaves a deadly rock
##   none        no effect in the plan (the game still builds it)
## `needs` is the input that answers it, for the warning rule: a `forced_move`
## (change lane, leave the truck) needs 1.0 s of warning, anything else 0.6 s.
## `built: false` types are in the design's hazard kit but not in the game yet.
const HAZARDS := {
	"low_gantry": {"effect": "roof_sweep", "needs": "slide", "timed": false, "built": true,
		"params": {"clearance": 4.6, "sight": 160.0},
		"about": "a fixed beam across the lanes; slide under it or ride a lower roof"},
	"barrier_arm": {"effect": "roof_sweep", "needs": "pause", "timed": true, "built": true,
		"params": {"clearance": 4.2, "sight": 120.0},
		"about": "an arm that drops across the lanes on a cycle"},
	"lane_taper": {"effect": "none", "needs": "pause", "timed": false, "built": true,
		"params": {"to": 0.0, "into": 0, "until": 0.0, "mark": "hatch"},
		"about": "a lane of the road ends: it narrows from `at` to `to` and is gone from there (until `until`; 0: to the end of the road). Its traffic merges into lane `into` (flow behaviour merge) or leaves by an exit. `mark` draws it: hatch (paint and cones), cones, wall (a concrete barrier on the lane line) or none (another hazard walls it). See LevelTaper"},
	"retaining_wall": {"effect": "none", "needs": "jump", "timed": false, "built": true,
		"params": {"to": 0.0, "side": "both", "offset": 0.9, "height": 30.0, "panel": 8.0, "chevrons": true, "chevrons_to": 0.0},
		"about": "concrete panels (8 m, 0.5 m joints, `height` tall) beside its lanes from `at` to `to`, their face `offset` metres outside the outer lane edge on the left, the right or both: a face to wall-kick off (the player's own kick), never deadly, never throwing. `chevrons` paints the kick chevrons on them (up to `chevrons_to` along the road when that is above 0). See LevelPanels"},
	"route_board": {"effect": "none", "needs": "pause", "timed": false, "built": true,
		"params": {"art": "arm", "side": "left", "offset": 0.9, "height": 12.0, "yaw": 60.0, "follows": ""},
		"about": "look only: a picture on a retaining wall `offset` metres outside its lanes on `side`, its middle `height` up, turned `yaw` degrees out from the wall toward the runner: art \"arm\" (a barrier arm between two walls: get low under it, or kick up over it), \"low\" (the low cue with a stop lamp) or \"patch\" (a teach panel's touch plate: the jump key, ON CONTACT, a rebound arrow). With `follows` (a hazard id) its lamps flash while that hazard warns or is down. See hazards/route_board.gd"},
	"roadblock": {"effect": "lane_block", "needs": "forced_move", "timed": false, "built": true,
		"params": {"sight": 200.0, "height": 2.4, "depth": 0.8},
		"about": "a wall across some lanes, `depth` metres along the road; vehicles that hit it wreck and pile up; its top is safe to stand on"},
	"traffic_stop": {"effect": "none", "needs": "pause", "timed": false, "built": true,
		"params": {"gap": 1.5, "brake": 7.0},
		"about": "a place the traffic in its lanes stops at (a roadblock, a closed lane): each driver brakes at `brake` m/s2 to stand `gap` metres short of it, the ones behind stop behind the one ahead, and they stay stopped while it is on"},
	"load_spill": {"effect": "none", "needs": "forced_move", "timed": true, "built": true,
		"params": {"ahead": 25.0, "within": 80.0, "swerve_to": 0, "back": 1, "length": 30.0, "side_kick": 0.0},
		"about": "a truck sheds its load: fired by an event, the nearest loaded flatbed in its lanes whose rear is `ahead` to `within` metres ahead of the runner flashes for the warning time, then its crates slide off the back. An optional signed `side_kick` (m/s, right is positive) tosses one marked rear crate sideways. The crates settle in the lane (`length` metres of it); the drivers behind go round by lane `swerve_to` when it has room and come back to their lane after the load (`back` 0: they stay), and with no lane to go to (0) or no room they stop short of the load and stay"},
	"runaway": {"effect": "none", "needs": "forced_move", "timed": true, "self_fired": true, "built": true,
		"params": {"flow": "", "reach": 2, "throw": 8.0},
		"about": "a vehicle that does not brake: once switched on, the front vehicle of `flow` sounds its horn for the warning time and then rams the last vehicle of the queue stopped ahead of it; the last `reach` queued vehicles are wrecked and a runner on them is thrown forward at `throw` m/s"},
	"booth_lamps": {"effect": "none", "needs": "pause", "timed": true, "built": true,
		"params": {"amber": 1.0, "booth": 2.0, "boom": 14.0, "bar_height": 5.0, "sight": 300.0},
		"about": "signals over its lanes that go green in turns on the plan clock: lane i of n is green for `active` seconds from phase + i x period / n, then amber for `amber`, then red (LevelQueue.lamp). A flow's queue behaviour obeys them. The game shows a lamp at each booth, a lamp bar `booth` metres on at `bar_height`, and a breakaway boom `boom` metres past the stop line"},
	"rock_pile": {"effect": "lane_block", "needs": "forced_move", "timed": false, "built": true,
		"params": {"height": 4.0, "depth": 30.0, "sight": 320.0},
		"about": "a rockslide across its lanes (level 2-7): its face at `at`, `depth` metres along the road, `height` tall, deadly to touch; vehicles that reach it wreck (put a traffic_stop in front of it and they queue). The w2_rock_pile_a/_b models over a deadly box"},
	"climb_sign": {"effect": "none", "needs": "jump", "timed": false, "built": true,
		"params": {"reach": 40.0, "sight": 400.0},
		"about": "an amber up-arrow and lamp on the rock face under a terrace's inner edge (lanes[0] a lane of that terrace), above a kick line of the climbing dumps below (level 2-7, LevelClimb); the lamp flashes while a dump within `reach` m strobes or kicks. The w2_climb_sign model"},
	"head_on": {"effect": "none", "needs": "forced_move", "timed": true, "built": true,
		"params": {"to_lane": 2, "jink": 0.8, "stop": 14.0, "sight": 120.0},
		"about": "fired by an event: the nearest oncoming vehicle in its lane that is still `warn` seconds short of the crossover at `at` sounds its horn and flashes its lights, misses the cone line there, moves into `to_lane` over `jink` seconds and runs the wrong way down it until it hits the first vehicle it meets. Your traffic in that lane that can still stop does, `stop` metres before the crossover, and stays stopped (LevelOncoming)"},
	"wreck_pile": {"effect": "none", "needs": "forced_move", "timed": false, "built": true,
		"params": {"count": 3, "sight": 160.0},
		"about": "`count` still wrecks in its lane from the start (an earlier crash), the front one's bumper at `at`; their tops are safe, and traffic in the lane stops 3 m behind them and stays (LevelOncoming)"},
	"broadside": {"effect": "none", "needs": "forced_move", "timed": true, "built": true,
		"params": {"kind": "carrier", "lane": 1, "approach": 18.0, "from": 1330.0, "slide": 2.5, "sight": 135.0},
		"about": "fired by an event: an oncoming `kind` comes down `lane` at `approach` m/s, horn sounding for `warn` seconds, turns at `from` and slides to a stand square across every lane with its near face at `at`, within `slide` seconds; from then it is a fixed place to stand. Traffic in the hazard's lanes stops 3 m short of it from the horn on (LevelOncoming)"},
	"crate_spill": {"effect": "push", "needs": "jump", "timed": false, "built": true,
		"params": {"count": 12, "length": 18.0, "sight": 80.0},
		"about": "loose crates across lanes; safe to hop, they push you"},
	"rubble_wall": {"effect": "lane_block", "needs": "forced_move", "timed": false, "built": true,
		"params": {"height": 8.0, "depth": 6.0, "needle_lane": 1, "needle_width": 4.4, "needle_height": 6.0, "spur": 30.0, "sight": 300.0},
		"about": "deadly rock across its lanes and both shoulders, `height` tall and `depth` along the road; vehicles that reach it wreck. Lane `needle_lane` (not one of its lanes; 0 for none) passes through the needle, `needle_width` wide and `needle_height` high, whose rock ceiling stops a jump and does not kill. A safe spur, 3.5 m tall, runs `spur` metres back from the face along the needle's edge, so a wreck is not thrown into the needle"},
	"falling_container": {"effect": "lane_kill", "needs": "forced_move", "timed": true, "built": true,
		"params": {"length": 12.0, "sight": 120.0, "stays": 0.0},
		"about": "a shadow, then a container lands on the lane and wrecks what is under it; with stays 1 the plan keeps the lane shut behind it (the drivers behind stop short of it from the warning on)"},
	"falling_object": {"effect": "rock", "needs": "forced_move", "timed": true, "built": true,
		"params": {"size": 3.0, "rattle": 1.0, "target": "", "ahead": 0.0, "roll": 0.0, "stays": 1, "sight": 120.0},
		"about": "a boulder (LevelRocks). The warning is release to impact: `rattle` s of pebbles and dust at the cliff, then the fall; from the release a lit ring and shadow sit on the target. A chute lands on lanes[0] at `at`; with `target` (a plan vehicle id, flow#k) it is latched to that one vehicle and leads it (`target` \"runner\": the roof the runner is on when an event fires it, or with `ahead` the first vehicle that far ahead in the runner's lane); with `roll` (m/s) it lands on the right shoulder at `at` and rolls left across every lane. `size` m across. A direct hit kills and wrecks, the impact throws within 5 m; a chute's rock stays in its lane (`stays`), a latched one on its wreck"},
	"lane_board": {"effect": "none", "needs": "pause", "timed": false, "built": true,
		"params": {"signs": [], "sight": 260.0},
		"about": "a lane diagram over the road: one sign per lane (`signs`, lane 1 first): \"go\" an arrow straight on, \"up\" an arrow up and over (a ramp), \"shut\" a red cross; it lights while the runner is within `sight` metres before it and touches nothing"},
	"ramp_wreck": {"effect": "none", "needs": "jump", "timed": false, "built": true,
		"params": {"length": 20.0, "height": 5.5, "sight": 200.0},
		"about": "a wrecked carrier lying on rocks in lanes[0]: its rear on the road at `at`, its deck rising `height` m over `length` m along the road; safe to run up, never in the plan's way (place it where no traffic drives)"},
	"swinging_hammer": {"effect": "push", "needs": "pause", "timed": true, "built": false,
		"params": {"sight": 120.0}, "about": "timed sweep across lanes that throws the runner"},
	"laser_gate": {"effect": "lane_kill", "needs": "pause", "timed": true, "built": false,
		"params": {"sight": 150.0, "length": 1.0}, "about": "timed beams across the road"},
	"crusher_press": {"effect": "lane_kill", "needs": "pause", "timed": true, "built": false,
		"params": {"sight": 100.0, "length": 8.0}, "about": "closes on a lane on a beat"},
	"flame_jet": {"effect": "lane_kill", "needs": "pause", "timed": true, "built": false,
		"params": {"sight": 100.0, "length": 6.0}, "about": "timed burst from the roadside or the road"},
	"steam_jet": {"effect": "none", "needs": "jump", "timed": true, "built": true,
		"params": {"throw": 14.0, "height": 14.0, "radius": 1.2, "sight": 120.0},
		"about": "a steam vent in the road of lanes[0] at `at` (level 2-8): every `period` s it bursts for `active` s, hissing with a glowing crack for `warn` s before. A burst throws a runner inside its column (`radius` m, `height` m up) straight up at `throw` m/s; it never kills and never touches the traffic. The w2_jet model (fx_glow, fx_jet, fx_spray)"},
	# A band without a cycle blows all the time (self_fired: it needs no event).
	"wind_gust": {"effect": "push", "needs": "jump", "timed": true, "self_fired": true, "built": true,
		"params": {"to": 0.0, "dir": "right", "push": 15.5, "sight": 300.0},
		"about": "a gust band (LevelWind): sand streams across the road from `at` to `to` over its lanes; inside it a runner in the air is pushed at `push` m/s2 (about 4.7 m over a base jump) the way `dir` says (right, left, or forward along the road: a tailwind), a runner on a roof not at all. Without a cycle it always blows; with one it blows `active` s of each period, its sand curtain rising `warn` s before. The plan, the route search and the bot know the drift; it never kills"},
	"dust_pocket": {"effect": "none", "needs": "jump", "timed": false, "built": true,
		"params": {"to": 0.0, "see": 70.0, "lamps": 120.0},
		"about": "thick blown dust from `at` to `to` (LevelWind's bands make it): while the runner is inside, the air closes in to `see` metres; truck lamps, lane arrows and the sand of gust bands stay visible to `lamps` metres. Looks only: the plan and the bot read state, not the view"},
	"ice_roof": {"effect": "none", "needs": "jump", "timed": false, "built": false,
		"params": {}, "about": "low friction footing on a flow's roofs"},
	"magnet_crane": {"effect": "none", "needs": "forced_move", "timed": true, "built": false,
		"params": {"sight": 150.0}, "about": "lifts a vehicle off the road and carries it"},
	"drone": {"effect": "push", "needs": "jump", "timed": false, "built": false,
		"params": {"sight": 80.0}, "about": "follows and fires a slow shot that throws"},
	"power_cut": {"effect": "none", "needs": "forced_move", "timed": true, "built": false,
		"params": {"length": 120.0, "sight": 100.0}, "about": "vehicles in a zone lose drive for a few seconds"},
	"moving_road": {"effect": "none", "needs": "pause", "timed": true, "built": false,
		"params": {"length": 30.0, "sight": 150.0}, "about": "bridge leaves, conveyors, turntables"},
	# Hazards from above and the side: effect "above" is LevelAbove's
	# (src/level/hazards/above.gd: the plan, routes, validator, map and bot read it there).
	"laser": {"effect": "above", "needs": "forced_move", "timed": true, "built": true,
		"params": {"height": 4.0, "thick": 0.4, "mode": "pulse", "side": "right", "arc": 35.0, "passes": 1, "road": "", "sight": 150.0},
		"about": "a beam across its lanes, its underside `height` m above the road and `thick` m tall, on for each active time of its cycle after `warn` s of charge-up (flash, aim line, hum): `mode` pulse stands across at `at`, sweep turns about a post on `side` through `arc` degrees each way for `passes` sweeps per active time. Kills a rider it meets (hop a low one, slide under a high one); cuts a vehicle whose body it meets: the roof is gone from the cut. `road` \"<upper id>\" stands it over that upper road (.lanes() then that road's lanes, `height` above its deck, posts on its shoulders); \"\" is the main road (LevelAbove)"},
	"drop": {"effect": "above", "needs": "forced_move", "timed": true, "built": true,
		"params": {"object": "container", "crane": "side", "sight": 150.0},
		"about": "a crane beside the road (`crane` side) or over it (over) holds a load over its lanes for `warn` s (shadow, lamp, creak), and it lands as the hazard turns active: a 12 m `object` container per lane or a girder across them. It crushes what it lands on and kills a rider under it, and stays as a safe top (LevelAbove)"},
	"wrecking_ball": {"effect": "above", "needs": "forced_move", "timed": true, "built": true,
		"params": {"chain": 6.12, "reach": 3.0, "passes": 1, "side": "right", "road": "", "sight": 150.0},
		"about": "a ball on a `chain` from a boom over its lanes swings across them `passes` times each active time (from `side`, then back), `reach` m past the outer lanes at most; the crane is the art's (hz_wrecking_ball) scaled to the chain: pivot 9.0 m up, ball 1.44 m in radius, its centre 2.88 m up at the bottom, at chain 6.12; `warn` s of lamp and shadow before each active time. Throws off a rider it meets; knocks a vehicle one lane over, or off the road at the edge, on whatever road its arc reaches. `road` \"<upper id>\" stands it over that upper road (.lanes() then that road's lanes, its heights above its deck); \"\" is the main road (LevelAbove)"},

	"spillway_leaf": {"effect": "none", "needs": "pause", "timed": true, "built": true,
		"params": {"length": 16.0, "width": 9.0, "angle": 30.0, "rise": 1.0, "up": 0.5, "behind": 60.0, "sight": 300.0},
		"about": "one hinged span of road across its lanes (level 2-8, LevelLeaf): hinged at `at`, `length` m long (a size), `width` m wide. Each `period` it rises to `angle` degrees in `rise` s at one steady rate, holds `up` s and is down again at the end of `active`; bells and red lamps ring for `warn` s before each rise. Its deck is safe steel grating, and a runner standing on it is thrown by the turn (the surface's own velocity). A flow's queue behaviour with this hazard as its signal stops at the line and lets a vehicle on only when it can be off before the rise. The pier (w2_pier) reaches `behind` m back from the hinge; the leaf is w2_leaf"},
	"tanker_blast": {"effect": "blast", "needs": "forced_move", "timed": true, "built": true,
		"params": {"flow": "", "ahead": -1.0, "sight": 150.0},
		"about": "one fuel tanker of `flow` strobes for the warning and blows. Fired by an event: the nearest one whose rear is at least `ahead` metres ahead of the runner. Without an event: the first one whose front will be at `at` when its fuse runs out"},
	"fire_front": {"effect": "front", "needs": "forced_move", "timed": true, "built": true,
		"params": {"front_speed": 24.0, "behind": 60.0, "depth": 15.0, "height": 4.5, "arm": 40.0, "to": 0.0, "restart_behind": 40.0},
		"about": "a chain front: fired by an event it starts `behind` metres behind the runner and runs up the road at `front_speed` as far as `to`; the `depth` metres behind it burn across every lane up to `height` and kill; a fuel tanker strobes when the front is `arm` metres behind it; a restart after it began puts it `restart_behind` metres behind the checkpoint"},
	# Road hazards that shove traffic (src/level/hazards/road_hazards.gd).
	"bulldozer": {"effect": "none", "needs": "forced_move", "timed": true, "built": true,
		"params": {"approach": 7.0, "to": 0.0, "shove": "off", "side": "out", "sight": 200.0},
		"about": "fired by an event: one bulldozer per lane of `lanes` (one or two) stands blade first at `at`, lit, horn sounding, for the warning, then drives head-on down its lane at `approach` m/s as far as `to` (0: 400 m). Traffic in its lanes that can still stop does, short of the blade; what reaches the blade is shoved `aside` (into the next lane toward `side`, where it stands as a wreck) or `off` the road over that edge. A runner it touches dies (LevelBulldozer)"},
	"barrels": {"effect": "none", "needs": "forced_move", "timed": true, "built": true,
		"params": {"approach": 9.0, "to": 0.0, "count": 2, "gap": 7.0, "kinds": ["oil"], "bounce": 0.5, "sight": 200.0,
			"roof": "", "vehicle": 0, "roll": "across", "side": "right", "roll_speed": 2.5},
		"about": "fired by an event: `count` barrels in each of its lanes (one to three) stand lit from `at` up the road, `gap` apart, for the warning, then roll and bounce head-on at `approach` m/s as far as `to` (0: 300 m). `kinds` cycle barrel by barrel: an oil drum or a crate wrecks the first vehicle it meets, an explosive drum blows up there (the tanker's blast). The roof it meets is lost to a rider; a rolling barrel kills a runner who touches it (LevelBarrels). With `roof` (a flow or cluster id) and `vehicle` (the cluster's vehicle number from 1, or the flow's from 0) it is one drum strapped on that vehicle's roof: fired, the strap snaps and it rocks lit for the warning, then it rolls `roll` \"across\" the roof toward `side` (or \"along\" it to the rear) at `roll_speed` m/s and falls off; the roof is swept while it rolls: a rider is lost and no landing then, and it kills a runner it touches on the roof (LevelRoofDrum)"},
	"cluster_ram": {"effect": "none", "needs": "forced_move", "timed": true, "built": true,
		"params": {"cluster": "", "side": "left", "shove": "aside", "push": 3.0, "sight": 200.0},
		"about": "fired by an event: a long ram comes up beside cluster `cluster` (its vehicles in one lane) in the lane on the far side from `side`, locks the cluster to its speed, shows its lit face for the warning, then pushes the whole cluster at `push` m/s one lane over toward `side` (`aside`: they drive on there) or off that edge of the road (`off`). A runner it touches dies (LevelRam)"},

	"collapse_wave": {"effect": "collapse", "needs": "forced_move", "timed": true, "built": true,
		"params": {"segment": 40.0, "to": 0.0, "front_speed": 25.0, "delay": 2.0, "sag": 0.3, "model": "w2_trestle_span"},
		"about": "a collapse wave (LevelCollapse): the road from `at` to `to` is segments of `segment` metres; fired by an event, segment k drops `delay` + k x segment / `front_speed` seconds later, after cracking, sagging `sag` metres and shedding dust for the warn time; what is on a dropped segment falls, and traffic behind drives into the hole. `model` names each segment's art (fx_crack and fx_dust shown while it cracks)"},
	"split_shell": {"effect": "none", "needs": "jump", "timed": false, "built": true,
		"params": {"flow": "", "index": 0, "model": "w2_shell_van", "when": "apex", "open": 0.6, "angle": 70.0},
		"about": "look only: vehicle `index` of `flow` carries an empty box (`model`, halves half_l and half_r) that splits open, each half turning outward 0 to `angle` degrees over `open` seconds, at the top of its flight (`when` \"apex\") or as its middle passes a distance (`when` in metres); once open its floor (1.12 m) is walkable. Nothing in the plan changes"},
}

const WARN_FORCED_MOVE := 1.0
const WARN_SIMPLE := 0.6

## The maintainer's rule 2 (nothing lasts): seconds a moving vehicle carries the
## runner before it starts to leave, by difficulty, and the seconds it signals
## (indicator, horn, roof lamps) before it goes.
const HOLD_TIME := {"easy": 6.0, "standard": 4.5, "brutal": 3.0, "extreme": 2.6}
const LEAVE_SIGNAL := 1.5

## Event triggers and actions.
const TRIGGERS := {
	"player_passes": {"required": ["at"], "about": "the runner passes a distance along the road (optionally only while in one lane)"},
	"finish": {"required": [], "about": "the runner crosses the finish"},
	"time": {"required": ["t"], "about": "seconds after the event's section starts on the plan clock"},
	"vehicle_enters": {"required": ["flow", "from", "to"], "about": "a vehicle of a flow enters a stretch of road"},
}
const ACTIONS := {
	"spawn": {"required": ["flow"], "about": "start a flow that was declared with on_event()"},
	"release": {"required": ["flow"], "about": "set a flow that was declared with parked() driving"},
	"wreck": {"required": ["flow"], "optional": {"index": -1, "ahead": -1.0, "warn": 1.2, "stop": false},
		"about": "wreck one vehicle of a flow, all of it (index -1), or with `ahead` the nearest one whose rear is at least that many metres ahead of the runner; hazard lights for `warn` seconds first; with `stop` the drivers behind it stop short instead of piling in"},
	"collapse": {"required": ["target"], "about": "a prop or hazard falls down"},
	"open": {"required": ["target"], "about": "a prop or hazard opens"},
	"hazard": {"required": ["target", "set"], "about": "switch a hazard on or off, or fire it once: set is on, off or fire"},
	"narrate": {"required": ["line"], "about": "the narrator says a line of the level"},
	"music": {"required": ["cue"], "about": "a music cue"},
	"camera": {"required": ["cue"], "optional": {"target": "", "seconds": 1.5}, "about": "an event camera cue"},
	"sign": {"required": ["target", "text"], "about": "a sign prop shows a text"},
	"lift": {"required": ["target"], "about": "raise the road's lift bridge: its leaf starts to rise, the traffic ahead is parked up it and its deadline runs"},
	"speed": {"required": ["add", "over"], "about": "every flow drives `add` m/s faster (slower when negative) from now on, the change spread over `over` seconds"},
}

## Dares a level may set as its third badge, and what each asks.
const DARES := {
	"take-coin": "finish holding one named coin",
	"coin-count": "finish with the target number of coins in one run",
	"coin-line": "take three coins from the named line in one finish",
	"no-double-jump": "finish without using the double jump",
	"no-slide": "finish without sliding",
	"never-touch": "finish without landing on one vehicle kind (the dare's text names it)",
	"no-checkpoint": "finish without restarting from a checkpoint",
	"flow-4": "reach Flow 4 and hold it to the finish",
	"air-transfer": "change vehicles in flight: land on another vehicle while it and the one left are both in the air",
	"touch": "finish having landed on one vehicle kind or fixture (the dare's `what`; 2-6: the ledge, \"take the Leap\")",
}
const PICKUPS := ["nitro", "shield", "coin_magnet", "freeze"]
const PROPS := {
	"platform": {"about": "a box that is safe to stand on (sign, pipe, checkpoint pad)", "safe": true},
	"deadly_box": {"about": "a box that ends the attempt on touch", "safe": false},
	"sign": {"about": "an overhead board that shows a text; out of reach, decorative", "safe": true},
}
const LINE_KINDS := ["safe", "fast"]
const SPEAKERS := ["spectator", "dispatch"]

## Difficulty levels (design, "Difficulty"). Hazard timing has a default scale
## that a hazard's own authored variant replaces; traffic gaps never scale
## globally, a flow widens only where the level says so.
const AFTER_HOURS := 9
const EXTREME := "extreme"
# 140 physics ticks per real second, 63 with Slow Motion. Both keep dt = 1/120.
const EXTREME_PACE := 7.0 / 6.0
const DIFFICULTIES := ["easy", "standard", "brutal", EXTREME]
const DIFFICULTY := {
	"easy": {"title": "Sunday Driver", "checkpoints": "all", "hazard_time_scale": 1.2, "free_save": true,
		"coyote": 0.18, "star_cap": 2},
	"standard": {"title": "Rush Hour", "checkpoints": "designed", "hazard_time_scale": 1.0, "free_save": false,
		"coyote": 0.12, "star_cap": 3},
	"brutal": {"title": "Road Rage", "checkpoints": "none", "hazard_time_scale": 1.0 / 1.15, "free_save": false,
		"coyote": 0.12, "star_cap": 3},
	EXTREME: {"title": "Extreme", "checkpoints": "none", "hazard_time_scale": 1.0, "free_save": false,
		"coyote": 0.12, "star_cap": 3, "pace": EXTREME_PACE, "lives": 1},
}

## Fields of a flow or hazard that a difficulty variant may replace.
const FLOW_VARIANT_KEYS := ["kinds", "gaps", "front", "count", "speed"]
const HAZARD_VARIANT_KEYS := ["at", "lanes", "params", "period", "active", "phase", "warn", "starts_on"]
## The least bumper-to-bumper gap a flow may be written with.
const MIN_GAP := 2.0

static func top_side(top: Array) -> float:
	return float(top[4]) if top.size() > 4 else 0.0

static func vehicle(kind: String) -> Dictionary:
	return VEHICLES.get(kind, {})

## The closest known word to `word`, for "did you mean" in error messages.
static func nearest(word: String, known: Array) -> String:
	var best := ""
	var best_score := 0.0
	for k in known:
		var score := word.similarity(String(k))
		if score > best_score:
			best_score = score
			best = String(k)
	return best if best_score >= 0.4 else ""
