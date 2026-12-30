## Every number of the powers, tools, pickups, coins and the shop, in one
## place. The design's section "Progression" (the design notes)
## records the same values; tests/abilities.gd asserts each of them against
## the running game. Change a number here, in the document and in the test
## together.
##
## Times are game seconds (physics ticks at 120 Hz), so slow motion stretches
## them with everything else. Speeds are m/s, distances metres.
class_name AbilityData

## The power on Shift (action "ability"). One is equipped at a time.
const POWERS := {
	"air_dash": {
		"title": "Air Dash", "line": "A burst of speed the way you look.",
		"about": "Look up to climb or ahead to cross a gap. The burst adds to the speed you already have.",
		"cooldown": 4.0,
		"speed": 12.0,          # added along the view, pitch included
		"kick": 0.35,           # seconds of the camera's dash kick
		"world": 0, "price": 0,
	},
	"spring_heels": {
		"title": "Spring Heels", "line": "Launch straight up, off a roof or in the air.",
		"about": "A launch straight up, from a roof or in the air.",
		"cooldown": 7.0,
		"up": 16.0,             # vertical speed set to this (above the surface when standing on one)
		"world": 1, "price": 900,
	},
	"jet_burst": {
		"title": "Jet Burst", "line": "Thrust that holds you up for a moment.",
		"about": "Thrust that carries you for a moment instead of falling.",
		"cooldown": 10.0,
		"seconds": 1.4,         # of thrust in place of gravity
		"lift_speed": 3.0,      # the rise the thrust holds
		"thrust": 30.0,         # m/s² toward that rise
		"world": 2, "price": 1200,
	},
	"grapple": {
		"title": "Grapple", "line": "Hook what you look at and get reeled in.",
		"about": "Hook a truck or an anchor you look at and get reeled to it. Jump lets go.",
		"cooldown": 8.0,
		"range": 45.0,          # how far the hook reaches along the view
		"far_speed": 24.0,      # closing speed on the line, relative to what was hooked...
		"near_speed": 6.0,      # ...down to this on arrival
		"ease": 4.0,            # closing speed per metre left (1/s) between those two
		"accel": 90.0,          # m/s² the line can change the velocity by
		"arrive": 0.6,          # the line lets go this close to its point
		"above": 1.1,           # the point is this far above a hooked top (the capsule's middle)
		"inset": 0.6,           # ...and this far in from the top's edges
		"seconds": 2.5,         # the longest a pull lasts
		"world": 4, "price": 2500,
	},
}

## The tool on the right mouse button (action "tool"). One is equipped at a
## time. The Pulse Launcher also fires on the left mouse button (action "fire").
const TOOLS := {
	"slow_motion": {
		"title": "Slow Motion", "line": "The world slows to under half speed.",
		"about": "The world runs at under half speed for a moment. Your aim does not.",
		"cooldown": 14.0,
		"seconds": 2.5,         # game seconds the effect lasts
		"scale": 0.45,          # the speed of the world meanwhile
		"world": 0, "price": 0,
	},
	"airbag": {
		"title": "Airbag", "line": "Your next deadly touch bounces you instead.",
		"about": "Needs no button: the next deadly touch bounces you instead, then it recharges.",
		"cooldown": 20.0,       # the bounce itself is the game's one save bounce (Player.SAVE_BOUNCE, 11 m/s)
		"world": 1, "price": 1500,
	},
	"stomp": {
		"title": "Stomp", "line": "Dive down; the landing bounces trucks.",
		"about": "In the air: dive straight down. The landing bounces you and every truck around it.",
		"cooldown": 9.0,
		"dive": 30.0,           # m/s down, at once
		"bounce": 12.0,         # m/s up for you from the landing
		"radius": 8.0,          # vehicles and loose cargo this close to the landing are bounced
		"vehicle_bounce": 2.5,  # m/s up for each of them (under the 4 m/s that wrecks a vehicle)
		"world": 2, "price": 900,
	},
	"pulse_launcher": {
		"title": "Pulse Launcher", "line": "Three shots: knock cargo, set off tankers.",
		"about": "Three shots along your view: knocks loose cargo and drones, trips switches, sets off fuel tankers.",
		"charges": 3,
		"recharge": 6.0,        # seconds per shot, one shot at a time
		"range": 60.0,
		"impulse": 600.0,       # N·s on what it hits (a 150 kg crate leaves at 4 m/s)
		"max_mass": 1000.0,     # heavier bodies are not moved by it
		"world": 3, "price": 1500,
	},
	"truck_call": {
		"title": "Truck Call", "line": "A van drops onto the road ahead of you.",
		"about": "A van drops onto the road ahead of you, at the speed of your ride.",
		"cooldown": 25.0,
		"kind": "van",
		"ahead": 24.0,          # metres ahead of you along the road, to the van's middle
		"drop": 2.0,            # metres above the road it appears
		"min_speed": 14.0,      # it drives at your ride's speed, at least this
		"max_speed": 32.0,
		"shift": [0.0, 2.0, -2.0, 4.0, -4.0, 6.0, -6.0, 8.0, 10.0, 12.0],   # ...or this much further on (or nearer) when traffic is in the way there
		"clear": 2.0,           # metres of free road it needs beyond both bumpers
		"world": 5, "price": 3000,
	},
}

## Pickups: collected in a level into the one slot, used once with Q (action
## "use_pickup"). A full slot leaves a pickup where it is.
const PICKUPS := {
	"nitro": {"title": "Nitro", "model": "pickup_nitro", "speed": 11.0, "kick": 0.35},     # added along the view, pitch included
	"shield": {"title": "Shield", "model": "pickup_shield", "seconds": 6.0},              # blocks one hazard throw or one deadly touch
	"coin_magnet": {"title": "Coin Magnet", "model": "pickup_magnet", "seconds": 10.0,
		"radius": 8.0,          # coins this close fly to you...
		"pull_speed": 30.0},    # ...this much faster than you move
	"freeze": {"title": "Freeze", "model": "pickup_freeze", "seconds": 3.0},              # hazards stop
}

## Coins. A coin id pays its value once ever, when a run that holds it
## finishes; the star tiers are the level system's (Progress.STAR_TIER_COINS).
const COIN := {"model": "coin", "value": 25, "points": 25}
const STAR_TIER_COINS := [50, 100, 200]

## Owned from the first start, and what a fresh save has equipped.
const START_ITEMS := ["air_dash", "slow_motion"]
const START_LOADOUT := {"ability": "air_dash", "tool": "slow_motion"}

## Tricks only a power can make, in points before the Flow multiplier. They
## pay under the rules of every trick: once per encounter (the same vehicle
## or target pays the same trick again after SAME_AGAIN seconds), only for
## going forward, and a landing trick only on a completed landing.
const TRICKS := {
	"power_hop": {"points": 50},      # a hop (landing on another vehicle) in an air time in which the power fired
	"stomp": {"points": 100},         # a Stomp landing on a vehicle
	"pulse_hit": {"points": 75},      # a Pulse shot that knocks or sets off something
}
const POWER_HOP_TITLES := {"air_dash": "DASH HOP", "spring_heels": "SPRING HOP", "jet_burst": "JET HOP", "grapple": "GRAPPLE HOP"}
const SAME_AGAIN := 10.0
const BACKWARD := 1.0               # a landing more than this behind the take-off point pays nothing
const TAKE_OFF_GRACE := 0.5         # a power fired on a roof counts for the jump that leaves it this soon after

## The numbers that follow how fast the runner and the traffic move, by item.
## A movement preset that runs faster sets `run_scale` (1.0: the numbers as
## written, which is every preset for now) and tuned() scales these with it;
## heights, times, cooldowns, charges and prices never scale.
const SCALES_WITH_RUN := {
	"air_dash": ["speed"],
	"grapple": ["far_speed", "near_speed"],
	"truck_call": ["ahead", "min_speed", "max_speed"],
	"nitro": ["speed"],
	"coin_magnet": ["pull_speed"],
}
static var run_scale := 1.0

## The numbers of an item as played: of(id), with the ones that follow the
## run speed scaled by run_scale. The ability system reads every number here.
static func tuned(id: String) -> Dictionary:
	var d := of(id)
	if is_equal_approx(run_scale, 1.0) or not SCALES_WITH_RUN.has(id):
		return d
	d = d.duplicate()
	for key: String in SCALES_WITH_RUN[id]:
		d[key] = float(d[key]) * run_scale
	return d

## "ability", "tool" or "" for an item id.
static func slot_of(id: String) -> String:
	if POWERS.has(id):
		return "ability"
	if TOOLS.has(id):
		return "tool"
	return ""

## The numbers of a power, tool or pickup ({} for an unknown id).
static func of(id: String) -> Dictionary:
	if POWERS.has(id):
		return POWERS[id]
	if TOOLS.has(id):
		return TOOLS[id]
	return PICKUPS.get(id, {})

static func title(id: String) -> String:
	return String(of(id).get("title", id))

## Everything the shop sells or the player owns from the start, powers first,
## each list in the order the worlds put them on sale.
static func items() -> Array[String]:
	var out: Array[String] = []
	for table: Dictionary in [POWERS, TOOLS]:
		var ids := table.keys()
		ids.sort_custom(func(a: String, b: String) -> bool:
			return int(table[a].world) < int(table[b].world) if int(table[a].world) != int(table[b].world) else int(table[a].price) < int(table[b].price))
		for id: String in ids:
			out.append(id)
	return out
