## The scenery kit as data: which model each dressing piece is, the themes a
## level picks per stretch of road, and what stands in for a piece whose model
## is not in the game yet.
##
## Adding a model that has arrived is one line in PIECES (a piece that already
## has a stand-in needs no line at all: the model is used as soon as its file
## is under assets/models/). A theme is a list of layers; each layer says one
## piece, a rule for where it goes and the rule's numbers. Dressing (dressing.gd)
## turns a level and its themes into placements; nothing here touches a scene.
##
## Frames are the kit's (art/scenery.md): a `side` piece has its origin on the
## road surface at the right paved edge with the road on -x; an `across` piece
## on the centre line; a `lane` piece on a lane's centre; a `free` piece under
## its own centre on its own ground.
class_name DressKit
extends RefCounted

const MODELS := "res://assets/models/%s.glb"

## piece -> {"model"} plus:
##   "solid": false   the piece gets no collision even when its model has a hull
##                    (out of reach: under the deck, or far from the road)
##   "mesh_collision": true   use the static model itself for contact when there is no authored hull
##   "busy": true     a big frame by the road that could be taken for a gantry: kept out of the
##                    150 m before a hazard and the 40 m after it
##   "cap": false     no deadly top on its hull (everything else solid kills whoever stands on it)
##   "tall": true     reaches above 1.5 m at the roadside: kept off the edge two roads share and
##                    away from hazards, checkpoints and the gate
##   "flat": true     lies on the road surface; never hides anything
##   "hide": [...]    parts of the model that are not drawn (node name patterns)
##   "stand_in": [[size, centre, colour, glow], ...]   boxes drawn when the model file is missing
##   "stand_in_solid": true   the stand-in's boxes are its hull
##   "lamps": [[position, colour], ...]   light sources of a stand-in (a model's come from its light_lamp parts)
##   "shared": piece  what stands in its place on an edge two roads share (the jumps between them go over it;
##                    "none": nothing, as between World 2's terraces, where the rock step's own beam is the edge)
##   "see": 2.5       drawn this many times further than the quality's view distance (a canyon wall is the skyline)
##   "hangs": piece, "span": 36   it hangs from that piece at its origin and `span` metres on (-z); left out without both
const PIECES := {
	# Deck and barriers
	"deck_edge": {"model": "w1_deck_edge", "shared": "kerb"},
	"barrier": {"model": "w1_barrier", "shared": "kerb"},
	"retaining_wall": {"model": "w1_retaining_wall"},
	"span": {"model": "w1_span_%d", "solid": false},
	"pier": {"model": "w1_pier_%d", "solid": false},
	# The low kerb on the edges two roads share (a barrier there would stand in the jumps between them).
	"kerb": {"model": "w1_kerb"},
	"warehouse": {"model": "w1_warehouse_bay"},
	"control": {"model": "w1_control_tower"},
	"flood": {"model": "w1_floodlight_mast"},
	"noise": {"model": "w1_noise_wall"},
	"yard_fence": {"model": "w1_fence"},
	# Lamps, gantries and signs
	"lamp": {"model": "w1_lamp", "tall": true},
	"lamp_double": {"model": "w1_lamp_double", "tall": true},
	# A gantry is out of reach and may stand over a level's board (safe to stand on): no deadly top.
	"gantry": {"model": "w1_gantry_%d", "tall": true, "cap": false,
		"hide": ["light_lane*_stop", "light_lane*_left", "light_lane*_right"]},
	"gantry_cantilever": {"model": "w1_gantry_cantilever", "tall": true, "cap": false},
	"sign_chevron": {"model": "w1_sign_chevron", "tall": true},
	"sign_exit": {"model": "w1_sign_exit", "tall": true},
	# Road markings
	"mark_edge": {"model": "w1_mark_edge", "flat": true},
	"mark_studs": {"model": "w1_mark_studs", "flat": true},
	"mark_ahead": {"model": "w1_mark_ahead", "flat": true},
	"mark_bars": {"model": "w1_mark_bars", "flat": true},
	"mark_gore": {"model": "w1_mark_gore", "flat": true},
	"joint": {"model": "w1_joint", "flat": true},
	# Containers
	"container_20": {"model": "w1_container_20"},
	"container_40": {"model": "w1_container_40"},
	"stack_low": {"model": "w1_stack_low"},
	"stack_high": {"model": "w1_stack_high"},
	"stack_step": {"model": "w1_stack_step"},
	# Skyline and harbour (nothing here is within reach)
	"tower_a": {"model": "w1_tower_a"},
	"tower_b": {"model": "w1_tower_b"},
	"tower_c": {"model": "w1_tower_c"},
	"block_low": {"model": "w1_block_low", "mesh_collision": true},
	"ship": {"model": "w1_ship"},
	"tank_farm": {"model": "w1_tank_farm"},
	"skyline": {"model": "w1_skyline_card"},
	# Toll plaza (the canopy itself is the level's: only what stands around it)
	"toll_island": {"model": "w1_toll_island", "tall": true},
	# The tall quay cranes are distant. The yard cranes can be beside the road.
	"crane_sts": {"model": "w1_crane_sts", "solid": false},
	"crane_rtg": {"busy": true, "model": "w1_crane_rtg"},
	"crane_far": {"model": "w1_crane_far"},
	"crane_far_up": {"model": "w1_crane_far_up"},
	"delineator": {"model": "w1_delineator", "solid": false},
	"railing": {"model": "w1_railing"},
	"beacon_post": {"model": "w1_beacon_post", "tall": true},

	# ---- World 2, "Dry Run" (art/scenery.md, second part; art/review/w2/README.md) ----
	# The old road: a kerb with a battered guard rail on a deck, the rail alone on a sand verge.
	"w2_deck_edge": {"model": "w2_deck_edge", "shared": "none"},
	"w2_guard_rail": {"model": "w2_guard_rail", "shared": "none"},
	"w2_span": {"model": "w2_span_%d", "solid": false},
	"w2_bent": {"model": "w2_bent_%d", "solid": false, "see": 2.5},
	"w2_sand_drift_a": {"model": "w2_sand_drift_a", "flat": true},
	"w2_sand_drift_b": {"model": "w2_sand_drift_b", "flat": true},
	"w2_sign_chevron": {"model": "w2_sign_chevron", "tall": true},
	"w2_sign_blank_a": {"model": "w2_sign_blank_a", "tall": true},
	"w2_sign_blank_b": {"model": "w2_sign_blank_b", "tall": true},
	# Rock. A wall module is the skyline of its stretch: drawn from far. All rock is deadly.
	"w2_wall_a": {"model": "w2_wall_a", "see": 2.5},
	"w2_wall_b": {"model": "w2_wall_b", "see": 2.5},
	"w2_wall_c": {"model": "w2_wall_c", "see": 2.5},
	"w2_wall_low": {"model": "w2_wall_low", "see": 2.5},
	"w2_wall_top": {"model": "w2_wall_top", "see": 2.5},
	"w2_cut_wall": {"model": "w2_cut_wall", "see": 2.0},
	"w2_rock_step": {"model": "w2_rock_step"},
	"w2_talus": {"model": "w2_talus"},
	"w2_spire": {"model": "w2_spire"},
	"w2_slab_fallen": {"model": "w2_slab_fallen"},
	# The far country (nothing here is within reach)
	"w2_mesa_a": {"model": "w2_mesa_a"},
	"w2_mesa_b": {"model": "w2_mesa_b"},
	"w2_butte": {"model": "w2_butte"},
	"w2_rim_far": {"model": "w2_rim_far"},
	# Desert props
	"w2_power_pole": {"model": "w2_power_pole", "tall": true},
	"w2_power_wire": {"model": "w2_power_wire", "hangs": "w2_power_pole", "span": 36.0},
	"w2_fence": {"model": "w2_fence"},
	"w2_scrub_a": {"model": "w2_scrub_a"},
	"w2_scrub_b": {"model": "w2_scrub_b"},
	"w2_scrub_c": {"model": "w2_scrub_c"},
	"w2_rocks_small": {"model": "w2_rocks_small"},
	# The quarry and the dam (the crusher is a big frame with a beacon: kept away from where a hazard is coming up)
	"w2_quarry_bench": {"model": "w2_quarry_bench"},
	"w2_crusher": {"model": "w2_crusher", "busy": true},
	"w2_conveyor": {"model": "w2_conveyor"},
	"w2_silo": {"model": "w2_silo"},
	"w2_stockpile": {"model": "w2_stockpile"},
	"w2_tank": {"model": "w2_tank", "tall": true},
	"w2_shed": {"model": "w2_shed"},
	"w2_dam_face": {"model": "w2_dam_face"},
	"w2_dam_tower": {"model": "w2_dam_tower"},
	"w2_water": {"model": "w2_water"},
}

## What every stretch of every theme gets along its own road, an upper road too.
## Rules (see Dressing):
##   edge      a `side` piece on each paved edge: every, sides (both, alternate, or "theme": the
##             theme's "lamps", alternate unless it says both), phase, out (metres outside the
##             edge), lift (metres above the surface)
##   under     an `across` piece under the deck: every
##   line      a marking: on = "edges" (inside each edge line) or "lanes" (on each line between lanes)
##   over      a sign gantry: at the level's boards, and every `every` metres where nothing is in the way
##   curve     a `side` piece on the outside of a curve only: every
## The deck edge and the lamps stop where the road stops (a gap: LevelGapEdges
## dresses its banks); "whole": a tile stands only where all of it has road under it.
const ROAD_LAYERS := [
	{"rule": "edge", "piece": "deck_edge", "every": 12.0, "sides": "both", "surface": true, "whole": true},
	{"rule": "line", "piece": "mark_edge", "every": 12.0, "on": "edges"},
	{"rule": "line", "piece": "mark_studs", "every": 12.0, "on": "lanes", "thin": true},
	{"rule": "under", "piece": "span", "every": 12.0},
	{"rule": "edge", "piece": "lamp", "every": 36.0, "sides": "theme", "surface": true},
	{"rule": "under", "piece": "pier", "every": 36.0},
	{"rule": "curve", "piece": "sign_chevron", "every": 48.0},
]

## World 2's roads. A theme that names one of these as its "road" gets it over its
## stretch in place of ROAD_LAYERS. "surface": true leaves an edge piece out where
## the road has a gap.
## A road on the ground: the rail on a sand verge each side.
const W2_ROAD_GRADE := [
	{"rule": "edge", "piece": "w2_guard_rail", "every": 12.0, "sides": "both", "surface": true},
	{"rule": "curve", "piece": "w2_sign_chevron", "every": 48.0},
]
## The old elevated road: kerb and rail, girders under the deck, an arched bent every 36 m.
const W2_ROAD_DECK := [
	{"rule": "edge", "piece": "w2_deck_edge", "every": 12.0, "sides": "both", "surface": true},
	{"rule": "under", "piece": "w2_span", "every": 12.0},
	{"rule": "under", "piece": "w2_bent", "every": 36.0},
	{"rule": "curve", "piece": "w2_sign_chevron", "every": 48.0},
]
## The level's own pieces carry the road and its edges (a trestle, the dam crest, kick panels): nothing is added.
const W2_ROAD_BARE := []

const W2_SAND := Color(0.7, 0.38, 0.21)
## The bed of a wash or a gorge: still in shade at dawn.
const W2_WASH := Color(0.36, 0.2, 0.19)
## The far ground of World 2: dry sand and rock, in place of World 1's dark water.
const W2_FLOOR := {"colour": Color(0.62, 0.34, 0.2), "roughness": 1.0, "specular": 0.05}
const W2_SCRUB := ["w2_scrub_a", "w2_scrub_b", "w2_scrub_c", "w2_rocks_small", "w2_scrub_a"]
const W2_WALLS := ["w2_wall_a", "w2_wall_b", "w2_wall_c"]

## theme -> {"about", "ground", "layers", "lamps" (optional: "both" for a lamp on each side at every station)}. Layers added to ROAD_LAYERS. More rules:
##   beside    `free` pieces in a row along the road: pieces (one is picked per place), every,
##             sides, out (metres from the outermost paved edge to the piece's near face),
##             ground (metres above the road surface; negative is below), chance, turn
##             ("along": its -x side faces the road; "quay": faces away; "any"; "drift"; "spin")
##   far       `free` pieces scattered: pieces, per_km, sides, out [nearest, furthest], ground
##   ahead     `free` pieces that close the view past the end of the stretch: pieces, out, ground
##   centre    `free` pieces measured from the main road's centre line: piece, side (metres
##             right of it), ground, turn (degrees), and either every (tiled along the stretch)
##             or one at the stretch's middle (along: metres past it)
## More keys: a theme's "world" (1 when it has none: a level of another world gets its own
## world's first theme instead), "road" (its own road layers), "skyline" (the piece ringed
## round the level; "" for none), "far_ground" ({colour, roughness, specular}).
## A `beside` layer may say "origin": true (out is measured to the piece's origin, not its near
## face: a wall and the cap that sits on it), "always": true (drawn at any distance) and
## "above": true (it stands at the height of the highest upper road on its side: the wall over a terrace).
## An `edge` layer may say sides "left" or "right", and "shared": true (only on an upper
## road's edge that faces the road below it).
## "thin": true marks a layer the Low and Medium qualities draw fewer of; a layer whose
## piece is solid is never thinned (collision is the same at every quality).
## "ground": {"y", "colour", "shine"} is the surface below and beside the road.
const THEMES := {
	"port_approach": {
		"about": "the freeway coming into the port over the edge of the city",
		"ground": {"y": -30.0, "colour": Color(0.035, 0.04, 0.06), "shine": 0.2},
		"layers": [
			{"rule": "over", "piece": "gantry", "every": 324.0, "phase": 150.0},
			{"rule": "edge", "piece": "delineator", "every": 12.0, "sides": "both", "phase": 6.0, "out": -0.3, "lift": 1.1, "thin": true},
			{"rule": "far", "pieces": ["tower_b", "tower_c", "tower_a", "tower_c"], "per_km": 14.0, "sides": "right", "out": [38.0, 210.0], "ground": -30.0, "thin": true},
			{"rule": "far", "pieces": ["tower_c", "tower_b"], "per_km": 6.0, "sides": "left", "out": [60.0, 240.0], "ground": -30.0, "thin": true},
			{"rule": "beside", "pieces": ["block_low"], "every": 60.0, "sides": "right", "out": 14.0, "ground": -17.0, "chance": 0.8, "turn": "along", "thin": true},
			{"rule": "far", "pieces": ["crane_far", "crane_far_up"], "per_km": 5.0, "sides": "left", "out": [420.0, 700.0], "ground": -30.0},
		],
	},
	"container_yard": {
		"about": "through the terminal: container stacks close to the road on both sides, cranes over them",
		"ground": {"y": -6.0, "colour": Color(0.07, 0.07, 0.08), "shine": 0.45},
		"layers": [
			{"rule": "over", "piece": "gantry", "every": 324.0, "phase": 150.0},
			{"rule": "beside", "pieces": ["stack_low", "stack_low", "stack_high"], "every": 24.8, "sides": "both", "out": 5.0, "ground": -6.0, "chance": 0.86, "turn": "along"},
			{"rule": "beside", "pieces": ["stack_high", "stack_high", "stack_low"], "every": 24.8, "sides": "both", "out": 11.5, "ground": -6.0, "chance": 0.7, "turn": "along", "thin": true},
			{"rule": "beside", "pieces": ["container_40", "container_20", "stack_step"], "every": 37.2, "sides": "both", "out": 19.0, "ground": -6.0, "chance": 0.5, "turn": "any", "thin": true},
			{"rule": "beside", "pieces": ["crane_rtg"], "every": 124.0, "phase": 40.0, "sides": "both", "out": 3.0, "ground": -6.0, "chance": 0.75, "turn": "along"},
			{"rule": "far", "pieces": ["crane_sts"], "per_km": 7.0, "sides": "left", "out": [70.0, 110.0], "ground": -6.0, "turn": "quay"},
			{"rule": "far", "pieces": ["tank_farm"], "per_km": 2.5, "sides": "right", "out": [90.0, 160.0], "ground": -6.0},
			{"rule": "far", "pieces": ["ship"], "per_km": 2.0, "sides": "left", "out": [150.0, 190.0], "ground": -9.0, "turn": "drift"},
		],
	},
	"viaduct_water": {
		"about": "a high viaduct over the harbour basin: open water, ships and the far quays",
		"ground": {"y": -24.0, "colour": Color(0.02, 0.035, 0.06), "shine": 0.85},
		"layers": [
			{"rule": "over", "piece": "gantry", "every": 324.0, "phase": 150.0},
			{"rule": "edge", "piece": "delineator", "every": 12.0, "sides": "both", "phase": 6.0, "out": -0.3, "lift": 1.1, "thin": true},
			{"rule": "far", "pieces": ["ship"], "per_km": 2.4, "sides": "right", "out": [110.0, 240.0], "ground": -24.0, "turn": "drift"},
			{"rule": "far", "pieces": ["ship"], "per_km": 1.6, "sides": "left", "out": [140.0, 300.0], "ground": -24.0, "turn": "drift"},
			{"rule": "far", "pieces": ["tank_farm"], "per_km": 1.6, "sides": "right", "out": [260.0, 380.0], "ground": -22.0},
			{"rule": "far", "pieces": ["crane_far", "crane_far_up", "crane_far"], "per_km": 7.0, "sides": "left", "out": [380.0, 640.0], "ground": -24.0},
			{"rule": "far", "pieces": ["tower_a", "tower_b", "tower_c"], "per_km": 7.0, "sides": "right", "out": [300.0, 520.0], "ground": -24.0, "thin": true},
		],
	},
	"toll_plaza": {
		"about": "the wide apron before and after the toll canopy, tanks and a moored ship behind it",
		"ground": {"y": -8.0, "colour": Color(0.06, 0.06, 0.075), "shine": 0.5},
		"lamps": "both",
		"layers": [
			{"rule": "line", "piece": "mark_bars", "every": 48.0, "on": "centres", "thin": true},
			{"rule": "edge", "piece": "delineator", "every": 12.0, "sides": "both", "phase": 6.0, "out": -0.3, "lift": 1.1, "thin": true},
			{"rule": "beside", "pieces": ["container_40", "container_20", "stack_low"], "every": 37.2, "sides": "left", "out": 6.0, "ground": -8.0, "chance": 0.6, "turn": "any"},
			{"rule": "far", "pieces": ["tank_farm"], "per_km": 5.0, "sides": "right", "out": [45.0, 90.0], "ground": -8.0},
			{"rule": "far", "pieces": ["ship"], "per_km": 3.0, "sides": "left", "out": [120.0, 170.0], "ground": -12.0, "turn": "drift"},
			{"rule": "far", "pieces": ["crane_far", "crane_far_up"], "per_km": 6.0, "sides": "left", "out": [300.0, 520.0], "ground": -10.0},
		],
	},
	"bridge_approach": {
		"about": "harbour ramps with retaining walls, railings and paired lights",
		"ground": {"y": -20.0, "colour": Color(0.02, 0.035, 0.06), "shine": 0.85},
		"lamps": "both",
		"layers": [
			{"rule": "edge", "piece": "retaining_wall", "every": 12.0, "sides": "both"},
			{"rule": "edge", "piece": "railing", "every": 12.0, "sides": "both", "out": 0.55, "thin": true},
			{"rule": "far", "pieces": ["crane_far_up", "crane_far"], "per_km": 8.0, "sides": "left", "out": [260.0, 520.0], "ground": -20.0},
			{"rule": "far", "pieces": ["ship"], "per_km": 2.5, "sides": "right", "out": [130.0, 260.0], "ground": -20.0, "turn": "drift"},
			{"rule": "far", "pieces": ["tower_b", "tower_a", "tower_c"], "per_km": 6.0, "sides": "right", "out": [320.0, 560.0], "ground": -20.0, "thin": true},
		],
	},

	# ---- World 2, "Dry Run" ----
	"canyon_floor": {
		"world": 2,
		"about": "the road on the canyon floor between two close sandstone walls, as in the key picture",
		"ground": {"y": -0.6, "colour": W2_SAND, "shine": 0.0}, "far_ground": W2_FLOOR, "skyline": "", "road": W2_ROAD_GRADE,
		"layers": [
			{"rule": "beside", "pieces": W2_WALLS, "every": 24.0, "phase": 12.0, "sides": "both", "out": 8.0, "origin": true, "ground": -0.6, "turn": "along"},
			{"rule": "beside", "pieces": ["w2_wall_top"], "every": 24.0, "phase": 12.0, "sides": "both", "out": 8.0, "origin": true, "ground": 35.4, "turn": "along"},
			{"rule": "beside", "pieces": ["w2_talus"], "every": 42.0, "sides": "both", "out": 3.2, "ground": -0.6, "chance": 0.5, "turn": "along"},
			{"rule": "beside", "pieces": W2_SCRUB, "every": 7.0, "sides": "both", "out": 2.4, "ground": -0.6, "chance": 0.55, "turn": "spin", "thin": true},
			{"rule": "edge", "piece": "w2_sand_drift_a", "every": 30.0, "sides": "alternate", "surface": true, "thin": true},
			{"rule": "edge", "piece": "w2_sand_drift_b", "every": 66.0, "phase": 21.0, "sides": "alternate", "surface": true, "thin": true},
			{"rule": "edge", "piece": "w2_power_pole", "every": 36.0, "sides": "right", "surface": true},
			{"rule": "edge", "piece": "w2_power_wire", "every": 36.0, "sides": "right", "surface": true},
			{"rule": "edge", "piece": "w2_sign_blank_a", "every": 264.0, "phase": 96.0, "sides": "left", "surface": true},
		],
	},
	"canyon_wide": {
		"world": 2,
		"about": "a wide stretch of canyon floor (a bowl): the walls stand well back, with fallen rock and spires on the sand between",
		"ground": {"y": -0.6, "colour": W2_SAND, "shine": 0.0}, "far_ground": W2_FLOOR, "skyline": "", "road": W2_ROAD_GRADE,
		"layers": [
			{"rule": "beside", "pieces": W2_WALLS, "every": 24.0, "phase": 12.0, "sides": "both", "out": 44.0, "origin": true, "ground": -0.6, "turn": "along"},
			{"rule": "beside", "pieces": ["w2_wall_top"], "every": 24.0, "phase": 12.0, "sides": "both", "out": 44.0, "origin": true, "ground": 35.4, "turn": "along"},
			{"rule": "beside", "pieces": ["w2_talus"], "every": 30.0, "sides": "both", "out": 38.0, "ground": -0.6, "chance": 0.6, "turn": "along", "thin": true},
			{"rule": "far", "pieces": ["w2_spire"], "per_km": 7.0, "sides": "both", "out": [14.0, 30.0], "ground": -0.6},
			{"rule": "beside", "pieces": W2_SCRUB, "every": 5.0, "sides": "both", "out": 2.4, "ground": -0.6, "chance": 0.6, "turn": "spin", "thin": true},
			{"rule": "beside", "pieces": W2_SCRUB, "every": 9.0, "phase": 3.0, "sides": "both", "out": 9.0, "ground": -0.6, "chance": 0.6, "turn": "spin", "thin": true},
			{"rule": "edge", "piece": "w2_sand_drift_b", "every": 54.0, "sides": "alternate", "surface": true, "thin": true},
			{"rule": "edge", "piece": "w2_power_pole", "every": 36.0, "sides": "right", "surface": true},
			{"rule": "edge", "piece": "w2_power_wire", "every": 36.0, "sides": "right", "surface": true},
			{"rule": "edge", "piece": "w2_sign_blank_b", "every": 216.0, "phase": 60.0, "sides": "left", "surface": true},
		],
	},
	"canyon_right": {
		"world": 2,
		"about": "the canyon floor with the cliff close on the right; on the left the floor runs out to the far wall",
		"ground": {"y": -0.6, "colour": W2_SAND, "shine": 0.0}, "far_ground": W2_FLOOR, "skyline": "", "road": W2_ROAD_GRADE,
		"layers": [
			{"rule": "beside", "pieces": W2_WALLS, "every": 24.0, "phase": 12.0, "sides": "right", "out": 8.0, "origin": true, "ground": -0.6, "turn": "along"},
			{"rule": "beside", "pieces": ["w2_wall_top"], "every": 24.0, "phase": 12.0, "sides": "right", "out": 8.0, "origin": true, "ground": 35.4, "turn": "along"},
			{"rule": "beside", "pieces": ["w2_talus"], "every": 42.0, "sides": "right", "out": 3.2, "ground": -0.6, "chance": 0.5, "turn": "along"},
			{"rule": "beside", "pieces": ["w2_rim_far"], "every": 600.0, "phase": 300.0, "sides": "left", "out": 240.0, "ground": -0.6, "turn": "along", "always": true},
			{"rule": "far", "pieces": ["w2_spire"], "per_km": 6.0, "sides": "left", "out": [30.0, 150.0], "ground": -0.6},
			{"rule": "far", "pieces": ["w2_mesa_a", "w2_mesa_b", "w2_butte"], "per_km": 2.0, "sides": "left", "out": [900.0, 1700.0], "ground": -0.6},
			{"rule": "beside", "pieces": W2_SCRUB, "every": 6.0, "sides": "both", "out": 2.4, "ground": -0.6, "chance": 0.55, "turn": "spin", "thin": true},
			{"rule": "beside", "pieces": W2_SCRUB, "every": 10.0, "phase": 3.0, "sides": "left", "out": 9.0, "ground": -0.6, "chance": 0.6, "turn": "spin", "thin": true},
			{"rule": "edge", "piece": "w2_fence", "every": 12.0, "sides": "left", "surface": true, "thin": true},
			{"rule": "edge", "piece": "w2_sand_drift_a", "every": 30.0, "sides": "alternate", "surface": true, "thin": true},
		],
	},
	"canyon_left": {
		"world": 2,
		"about": "the canyon floor with the cliff close on the left; on the right the floor runs out to the far wall",
		"ground": {"y": -0.6, "colour": W2_SAND, "shine": 0.0}, "far_ground": W2_FLOOR, "skyline": "", "road": W2_ROAD_GRADE,
		"layers": [
			{"rule": "beside", "pieces": W2_WALLS, "every": 24.0, "phase": 12.0, "sides": "left", "out": 8.0, "origin": true, "ground": -0.6, "turn": "along"},
			{"rule": "beside", "pieces": ["w2_wall_top"], "every": 24.0, "phase": 12.0, "sides": "left", "out": 8.0, "origin": true, "ground": 35.4, "turn": "along"},
			{"rule": "beside", "pieces": ["w2_talus"], "every": 42.0, "sides": "left", "out": 3.2, "ground": -0.6, "chance": 0.5, "turn": "along"},
			{"rule": "beside", "pieces": ["w2_rim_far"], "every": 600.0, "phase": 300.0, "sides": "right", "out": 240.0, "ground": -0.6, "turn": "along", "always": true},
			{"rule": "far", "pieces": ["w2_spire"], "per_km": 6.0, "sides": "right", "out": [30.0, 150.0], "ground": -0.6},
			{"rule": "far", "pieces": ["w2_mesa_a", "w2_mesa_b", "w2_butte"], "per_km": 2.0, "sides": "right", "out": [900.0, 1700.0], "ground": -0.6},
			{"rule": "beside", "pieces": W2_SCRUB, "every": 6.0, "sides": "both", "out": 2.4, "ground": -0.6, "chance": 0.55, "turn": "spin", "thin": true},
			{"rule": "beside", "pieces": W2_SCRUB, "every": 10.0, "phase": 3.0, "sides": "right", "out": 9.0, "ground": -0.6, "chance": 0.6, "turn": "spin", "thin": true},
			{"rule": "edge", "piece": "w2_power_pole", "every": 36.0, "sides": "right", "surface": true},
			{"rule": "edge", "piece": "w2_power_wire", "every": 36.0, "sides": "right", "surface": true},
			{"rule": "edge", "piece": "w2_sand_drift_a", "every": 30.0, "sides": "alternate", "surface": true, "thin": true},
		],
	},
	"canyon_slot": {
		"world": 2,
		"about": "between the level's own concrete kick panels: the rock stands behind them and shows above; nothing is added at the road",
		"ground": {"y": -0.6, "colour": W2_SAND, "shine": 0.0}, "far_ground": W2_FLOOR, "skyline": "", "road": W2_ROAD_BARE,
		"layers": [
			{"rule": "beside", "pieces": W2_WALLS, "every": 24.0, "phase": 12.0, "sides": "both", "out": 5.0, "origin": true, "ground": -0.6, "turn": "along"},
			{"rule": "beside", "pieces": ["w2_wall_top"], "every": 24.0, "phase": 12.0, "sides": "both", "out": 5.0, "origin": true, "ground": 35.4, "turn": "along"},
		],
	},
	"old_viaduct": {
		"world": 2,
		"about": "the old highway on its arched bents over a dry wash, the canyon's far walls on both sides",
		"ground": {"y": -40.0, "colour": W2_WASH, "shine": 0.0, "draw": true}, "far_ground": W2_FLOOR, "skyline": "", "road": W2_ROAD_DECK,
		"layers": [
			{"rule": "beside", "pieces": ["w2_rim_far"], "every": 600.0, "phase": 300.0, "sides": "both", "out": 150.0, "ground": -40.0, "turn": "along", "always": true},
			{"rule": "far", "pieces": ["w2_spire"], "per_km": 9.0, "sides": "both", "out": [18.0, 150.0], "ground": -40.0},
			{"rule": "far", "pieces": ["w2_slab_fallen"], "per_km": 2.5, "sides": "both", "out": [10.0, 50.0], "ground": -40.0},
			{"rule": "far", "pieces": ["w2_mesa_a", "w2_mesa_b", "w2_butte"], "per_km": 2.5, "sides": "both", "out": [900.0, 1800.0], "ground": -40.0},
			{"rule": "edge", "piece": "w2_sand_drift_a", "every": 42.0, "sides": "alternate", "surface": true, "thin": true},
		],
	},
	"gorge": {
		"world": 2,
		"about": "over the gorge on the level's own structure (a trestle, a gap): nothing at the road, the walls and the river bed far below",
		"ground": {"y": -64.0, "colour": W2_WASH, "shine": 0.0, "draw": true}, "far_ground": W2_FLOOR, "skyline": "", "road": W2_ROAD_BARE,
		"layers": [
			{"rule": "beside", "pieces": ["w2_rim_far"], "every": 600.0, "phase": 300.0, "sides": "both", "out": 130.0, "ground": -62.0, "turn": "along", "always": true},
			{"rule": "far", "pieces": ["w2_spire"], "per_km": 10.0, "sides": "both", "out": [24.0, 110.0], "ground": -64.0},
			{"rule": "far", "pieces": ["w2_slab_fallen"], "per_km": 4.0, "sides": "both", "out": [8.0, 40.0], "ground": -64.0},
			{"rule": "far", "pieces": ["w2_mesa_a", "w2_mesa_b", "w2_butte"], "per_km": 2.5, "sides": "both", "out": [900.0, 1800.0], "ground": -40.0},
		],
	},
	"quarry": {
		"world": 2,
		"about": "past Dispatch's quarry: the stepped cut on the right, the crusher, conveyors and stockpiles beside the road",
		"ground": {"y": -0.6, "colour": Color(0.66, 0.5, 0.38), "shine": 0.0}, "far_ground": W2_FLOOR, "skyline": "", "road": W2_ROAD_GRADE,
		"layers": [
			{"rule": "beside", "pieces": ["w2_quarry_bench"], "every": 150.0, "phase": 75.0, "sides": "right", "out": 70.0, "ground": -0.6, "turn": "along", "always": true},
			{"rule": "beside", "pieces": ["w2_crusher"], "every": 300.0, "phase": 150.0, "sides": "right", "out": 22.0, "ground": -0.6, "turn": "along"},
			{"rule": "beside", "pieces": ["w2_conveyor"], "every": 24.0, "phase": 12.0, "sides": "right", "out": 44.0, "ground": -0.6, "turn": "along"},
			{"rule": "beside", "pieces": ["w2_stockpile", "w2_stockpile", "w2_silo"], "every": 60.0, "sides": "right", "out": 14.0, "ground": -0.6, "chance": 0.7, "turn": "along", "thin": true},
			{"rule": "beside", "pieces": ["w2_shed", "w2_tank"], "every": 96.0, "phase": 30.0, "sides": "left", "out": 7.0, "ground": -0.6, "chance": 0.75, "turn": "along"},
			{"rule": "beside", "pieces": ["w2_wall_low"], "every": 24.0, "phase": 12.0, "sides": "left", "out": 26.0, "origin": true, "ground": -0.6, "turn": "along"},
			{"rule": "beside", "pieces": W2_SCRUB, "every": 8.0, "sides": "both", "out": 2.4, "ground": -0.6, "chance": 0.4, "turn": "spin", "thin": true},
			{"rule": "edge", "piece": "w2_sand_drift_b", "every": 48.0, "sides": "alternate", "surface": true, "thin": true},
		],
	},
	"desert_flats": {
		"world": 2,
		"about": "open desert on the plateau: the power line, an old fence, scrub, and mesas on the horizon",
		"ground": {"y": -0.6, "colour": W2_SAND, "shine": 0.0}, "far_ground": W2_FLOOR, "skyline": "", "road": W2_ROAD_GRADE,
		"layers": [
			{"rule": "edge", "piece": "w2_power_pole", "every": 36.0, "sides": "right", "surface": true},
			{"rule": "edge", "piece": "w2_power_wire", "every": 36.0, "sides": "right", "surface": true},
			{"rule": "edge", "piece": "w2_fence", "every": 12.0, "sides": "left", "surface": true, "thin": true},
			{"rule": "beside", "pieces": W2_SCRUB, "every": 5.0, "sides": "both", "out": 2.4, "ground": -0.6, "chance": 0.6, "turn": "spin", "thin": true},
			{"rule": "beside", "pieces": W2_SCRUB, "every": 8.0, "phase": 2.0, "sides": "both", "out": 10.0, "ground": -0.6, "chance": 0.6, "turn": "spin", "thin": true},
			{"rule": "beside", "pieces": W2_SCRUB, "every": 11.0, "phase": 5.0, "sides": "both", "out": 22.0, "ground": -0.6, "chance": 0.6, "turn": "spin", "thin": true},
			{"rule": "edge", "piece": "w2_sand_drift_b", "every": 42.0, "sides": "alternate", "surface": true, "thin": true},
			{"rule": "edge", "piece": "w2_sign_blank_a", "every": 300.0, "phase": 120.0, "sides": "right", "surface": true},
			{"rule": "far", "pieces": ["w2_spire"], "per_km": 3.0, "sides": "both", "out": [60.0, 200.0], "ground": -0.6},
			{"rule": "far", "pieces": ["w2_mesa_a", "w2_mesa_b", "w2_butte", "w2_mesa_a"], "per_km": 5.0, "sides": "both", "out": [700.0, 1800.0], "ground": -0.6},
		],
	},
	"dam_crest": {
		"world": 2,
		"about": "along the dam's crest on the level's own blocks: the reservoir 4 m below on the left, the drop to the spillway on the right",
		"ground": {"y": -96.0, "colour": W2_WASH, "shine": 0.0, "draw": true}, "far_ground": W2_FLOOR, "skyline": "", "road": W2_ROAD_BARE,
		"layers": [
			{"rule": "centre", "piece": "w2_dam_face", "side": 0.0, "every": 194.0, "ground": 0.0},
			{"rule": "centre", "piece": "w2_water", "side": -206.0, "every": 400.0, "ground": -4.0},
			{"rule": "centre", "piece": "w2_dam_tower", "side": -70.0, "along": 60.0, "ground": -4.0},
			{"rule": "beside", "pieces": ["w2_rim_far"], "every": 600.0, "phase": 300.0, "sides": "right", "out": 260.0, "ground": -60.0, "turn": "along", "always": true},
			{"rule": "beside", "pieces": ["w2_rim_far"], "every": 600.0, "phase": 300.0, "sides": "left", "out": 420.0, "ground": -8.0, "turn": "along", "always": true},
			{"rule": "far", "pieces": ["w2_mesa_a", "w2_mesa_b", "w2_butte"], "per_km": 4.0, "sides": "both", "out": [900.0, 1800.0], "ground": -10.0},
		],
	},
	"terraces": {
		"world": 2,
		"about": "roads stacked down the canyon wall: a rock step under each upper road, the wall above the top one, the far rim across the gorge",
		"ground": {"y": -0.6, "colour": W2_SAND, "shine": 0.0}, "far_ground": W2_FLOOR, "skyline": "", "road": W2_ROAD_GRADE,
		"layers": [
			{"rule": "edge", "piece": "w2_rock_step", "every": 12.0, "sides": "both", "shared": true, "surface": true},
			{"rule": "beside", "pieces": W2_WALLS, "every": 24.0, "phase": 12.0, "sides": "left", "out": 4.0, "origin": true, "ground": -0.6, "turn": "along", "above": true},
			{"rule": "beside", "pieces": ["w2_wall_top"], "every": 24.0, "phase": 12.0, "sides": "left", "out": 4.0, "origin": true, "ground": 35.4, "turn": "along", "above": true},
			{"rule": "beside", "pieces": ["w2_rim_far"], "every": 600.0, "phase": 300.0, "sides": "right", "out": 220.0, "ground": -30.0, "turn": "along", "always": true},
			{"rule": "far", "pieces": ["w2_spire"], "per_km": 6.0, "sides": "right", "out": [30.0, 140.0], "ground": -20.0},
			{"rule": "far", "pieces": ["w2_mesa_a", "w2_mesa_b", "w2_butte"], "per_km": 2.5, "sides": "right", "out": [900.0, 1800.0], "ground": -20.0},
			{"rule": "beside", "pieces": W2_SCRUB, "every": 8.0, "sides": "right", "out": 2.4, "ground": -0.6, "chance": 0.5, "turn": "spin", "thin": true},
		],
	},
}

## World 2's themes, in the order the level document meets them.
const W2_THEMES: Array[String] = ["canyon_floor", "canyon_wide", "canyon_right", "canyon_left", "canyon_slot", "old_viaduct", "gorge",
	"quarry", "desert_flats", "dam_crest", "terraces"]

## The world a theme belongs to.
static func world_of(id: String) -> int:
	return int((THEMES.get(id, {}) as Dictionary).get("world", 1))

## A theme's own road layers, or what every road gets.
static func road_layers(id: String) -> Array:
	return (THEMES.get(id, {}) as Dictionary).get("road", ROAD_LAYERS)

## One of a model's drawn parts: {mesh (with the materials it is drawn with), xform (in the piece's frame), name, fx}.
## A piece: {name, model, exists (the model file is there), parts, bounds (AABB of what is drawn,
## halos left out), boxes (the hull's shapes as boxes in the piece's frame), hull (the Hull, or null),
## solid, tall, flat, lamps: [{at, colour, kind}]}.
static var _cache := {}
static var _materials := {}

static func has(piece: String) -> bool:
	return PIECES.has(piece)

## The model name of a piece on a road with this many lanes ("" when no model fits).
static func model_of(piece: String, lanes := 0) -> String:
	var m := String(PIECES[piece].model)
	if m.contains("%d"):
		# The model for this many lanes, else the three-lane one (a gantry has none for two lanes).
		var own := m % clampi(lanes, 2, 4)
		return own if ResourceLoader.exists(MODELS % own) else m % 3
	return m

## Every piece a theme (or the road layers) names.
static func pieces_of(layers: Array) -> Array[String]:
	var out: Array[String] = []
	for l: Dictionary in layers:
		for p: String in l.get("pieces", [l.get("piece", "")]):
			if p != "" and not out.has(p):
				out.append(p)
	return out

static func theme(id: String) -> Dictionary:
	return THEMES.get(id, {})

## Every piece a theme names, its own road layers' too.
static func pieces_in(id: String) -> Array[String]:
	var t := theme(id)
	var out := pieces_of(t.get("layers", []))
	for p: String in pieces_of(t.get("road", [])):
		if not out.has(p):
			out.append(p)
	return out

## The piece ready to place: its model's parts, bounds and hull, or its stand-in's.
static func piece(name: String, lanes := 0) -> Dictionary:
	var model := model_of(name, lanes)
	var key := name + "|" + model
	if _cache.has(key):
		return _cache[key]
	var spec: Dictionary = PIECES[name]
	var out := {"name": name, "model": model, "exists": ResourceLoader.exists(MODELS % model), "parts": [], "bounds": AABB(),
		"boxes": [], "hull": null, "solid": false, "tall": bool(spec.get("tall", false)), "flat": bool(spec.get("flat", false)),
		"cap": bool(spec.get("cap", true)), "busy": bool(spec.get("busy", false)), "lamps": [], "stand_in": false}
	if out.exists:
		_read_model(out, spec)
	elif spec.has("stand_in"):
		_read_stand_in(out, spec)
	_cache[key] = out
	return out

## Pack the port's plain metal and paint colours and surface properties into
## vertex attributes. This keeps every triangle but draws the opaque body in
## one pass. On WebGL, fixed emission on port scenery goes in the same
## vertex buffer. Keep transparent halos and changing signals independent.
static func can_batch_paint(mat: BaseMaterial3D, fixed_lights := false) -> bool:
	return mat != null and (not mat.emission_enabled or (fixed_lights and mat.emission_texture == null \
		and mat.emission_operator == BaseMaterial3D.EMISSION_OP_ADD)) and not mat.vertex_color_use_as_albedo \
		and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and mat.cull_mode == BaseMaterial3D.CULL_DISABLED \
		and mat.albedo_texture == null and mat.roughness_texture == null and mat.metallic_texture == null \
		and not mat.normal_enabled and mat.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL

static var _paint_shader: ShaderMaterial
static var _port_shader: ShaderMaterial

static func _batch_paint(out: ArrayMesh, groups: Dictionary, paints: Array, fixed_lights: bool) -> int:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if fixed_lights:
		st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	var vertex_base := 0
	for mat: BaseMaterial3D in paints:
		if fixed_lights:
			var glow := mat.emission * mat.emission_energy_multiplier if mat.emission_enabled else Color.BLACK
			st.set_custom(0, glow)
		for item: Array in groups[mat]:
			var mesh: Mesh = item[0]
			var arrays := mesh.surface_get_arrays(item[1])
			var xf: Transform3D = item[2]
			var points: PackedVector3Array = xf * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var normal_xf := xf.basis.inverse().transposed()
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var colour := mat.albedo_color.srgb_to_linear()
			# Reuse the imported indices. Avoid rebuilding the same shared
			# corners for each triangle and hashing them again at level load.
			st.set_color(colour)
			st.set_uv(Vector2(mat.roughness, mat.metallic))
			for j in points.size():
				st.set_normal((normal_xf * normals[j]).normalized())
				st.add_vertex(points[j])
			for i in (indices.size() if not indices.is_empty() else points.size()):
				st.add_index(vertex_base + (i if indices.is_empty() else indices[i]))
			vertex_base += points.size()
	var data := st.commit_to_arrays()
	var flags := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) if fixed_lights else 0
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data, [], {}, flags)
	if fixed_lights:
		if _port_shader == null:
			_port_shader = ShaderMaterial.new()
			_port_shader.shader = preload("res://src/look/web_port_paint.gdshader")
		out.surface_set_material(out.get_surface_count() - 1, _port_shader)
	else:
		if _paint_shader == null:
			_paint_shader = ShaderMaterial.new()
			_paint_shader.shader = preload("res://src/look/port_paint.gdshader")
		out.surface_set_material(out.get_surface_count() - 1, _paint_shader)
	return (data[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3

## The whole piece as one mesh in its own frame:
## what a MultiMesh draws. Made once per piece.
static func merged(info: Dictionary) -> Mesh:
	if info.has("merged"):
		return info.merged
	var by_material := {}
	var order: Array = []
	for part: Dictionary in info.parts:
		var mesh: Mesh = part.mesh
		for i in mesh.get_surface_count():
			var mat := mesh.surface_get_material(i)
			if not by_material.has(mat):
				by_material[mat] = []
				order.append(mat)
			(by_material[mat] as Array).append([mesh, i, part.xform])
	var out := ArrayMesh.new()
	var triangles := 0
	if String(info.model).begins_with("w1_") or info.get("batch_paint", false):
		var fixed_lights := OS.has_feature("web") and String(info.model).begins_with("w1_")
		var paints: Array = []
		for mat: Variant in order:
			if can_batch_paint(mat as BaseMaterial3D, fixed_lights):
				paints.append(mat)
		if paints.size() > 1:
			triangles += _batch_paint(out, by_material, paints, fixed_lights)
			for mat: Variant in paints:
				order.erase(mat)
	for mat: Variant in order:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for item: Array in by_material[mat]:
			st.append_from(item[0] as Mesh, int(item[1]), item[2] as Transform3D)
		st.index()
		var arrays := st.commit_to_arrays()
		triangles += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(out.get_surface_count() - 1, mat as Material)
	info.merged = out
	info.triangles = triangles
	return out

static func _read_model(out: Dictionary, spec: Dictionary) -> void:
	var root := (load(MODELS % String(out.model)) as PackedScene).instantiate() as Node3D
	var hide: Array = spec.get("hide", [])
	var first := true
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var part_name := String(mi.name)
		var hidden := false
		for pattern: String in hide:
			hidden = hidden or part_name.match(pattern)
		if hidden or mi.mesh == null:
			continue
		var xf := _xform_in(root, mi)
		var fx := part_name.begins_with("fx_") or part_name.begins_with("beam_")
		# A part whose materials the game changes (a halo, a lit lens) gets its own
		# copy of the mesh with those materials on it; every other part shares the model's.
		var mesh := mi.mesh
		var copied := false
		for i in mi.mesh.get_surface_count():
			var source := mi.mesh.surface_get_material(i)
			var used := _material_for(part_name, source)
			if used != source:
				if not copied:
					mesh = mi.mesh.duplicate() as Mesh
					copied = true
				mesh.surface_set_material(i, used)
		out.parts.append({"mesh": mesh, "xform": xf, "name": part_name, "fx": fx})
		if not fx:
			var box := xf * mi.mesh.get_aabb()
			out.bounds = box if first else (out.bounds as AABB).merge(box)
			first = false
		if part_name.begins_with("light_lamp") or part_name.begins_with("light_flood"):
			var m := mi.mesh.surface_get_material(mi.mesh.get_surface_count() - 1) as BaseMaterial3D
			out.lamps.append({"at": (xf * mi.mesh.get_aabb()).get_center(), "colour": m.emission if m != null else Color(1.0, 0.5, 0.15),
				"kind": "flood" if part_name.begins_with("light_flood") else "lamp"})
	root.free()
	var hull_path := "res://assets/models/%s.hull.json" % String(out.model)
	if FileAccess.file_exists(hull_path) and bool(spec.get("solid", true)):
		var hull := Hull.of(String(out.model))
		if not hull.shapes.is_empty():
			out.hull = hull
			out.solid = true
			for s: Dictionary in hull.shapes:
				out.boxes.append(_box_of(s.corners))
	if not out.solid and bool(spec.get("mesh_collision", false)):
		# The low city blocks used to be background. An Air Dash now
		# reaches them on Spill. Keep the alleys and roof details open.
		# Only placement and sight checks use the overall bounds.
		out.mesh_shape = merged(out).create_trimesh_shape()
		out.boxes.append(out.bounds)
		out.solid = true

static func _read_stand_in(out: Dictionary, spec: Dictionary) -> void:
	out.stand_in = true
	var first := true
	for b: Array in spec.stand_in:
		var size: Vector3 = b[0]
		var centre: Vector3 = b[1]
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh.material = plain(b[2], float(b[3]))
		out.parts.append({"mesh": mesh, "xform": Transform3D(Basis(), centre), "name": "stand_in", "fx": false})
		var box := AABB(centre - size * 0.5, size)
		out.bounds = box if first else (out.bounds as AABB).merge(box)
		first = false
		if bool(spec.get("stand_in_solid", false)) and float(b[3]) == 0.0:
			out.boxes.append(box)
	out.solid = not (out.boxes as Array).is_empty()
	for l: Array in spec.get("lamps", []):
		out.lamps.append({"at": l[0], "colour": l[1], "kind": "lamp"})

static func _xform_in(root: Node3D, node: Node3D) -> Transform3D:
	var xf := node.transform
	var p := node.get_parent() as Node3D
	while p != null and p != root:
		xf = p.transform * xf
		p = p.get_parent() as Node3D
	return root.transform * xf if p == root else xf

static func _box_of(corners: Array) -> AABB:
	var box := AABB(corners[0], Vector3.ZERO)
	for c: Vector3 in corners:
		box = box.expand(c)
	return box

## The material a part is drawn with. A halo or a light shaft (fx_*, beam_*)
## carries its falloff in its vertex colours: it is drawn additive, unlit.
## A lit part (light_*) glows a little stronger than the model file says, so
## it reads through rain and fog at 150 m.
static func _material_for(part_name: String, source: Material) -> Material:
	if source == null:
		return null
	var kind := "fx" if part_name.begins_with("fx_") else ("beam" if part_name.begins_with("beam_") else ("light" if part_name.begins_with("light_") else ""))
	if kind == "":
		return source
	var key := "%s:%d" % [kind, source.get_instance_id()]
	if _materials.has(key):
		return _materials[key]
	var made: Material = source
	var base := source as BaseMaterial3D
	if kind == "light" and base != null:
		var m := base.duplicate() as BaseMaterial3D
		m.emission_energy_multiplier = base.emission_energy_multiplier * LIGHT_BOOST
		made = m
	elif base != null:
		var sm := ShaderMaterial.new()
		sm.shader = load("res://src/look/halo.gdshader")
		sm.set_shader_parameter("energy", HALO_ENERGY if kind == "fx" else BEAM_ENERGY)
		made = sm
	_materials[key] = made
	return made

const LIGHT_BOOST := 1.0
const HALO_ENERGY := 0.5
const BEAM_ENERGY := 0.4

## A plain material for a stand-in: a colour, glowing when `glow` > 0.
static func plain(colour: Color, glow: float) -> StandardMaterial3D:
	var key := "plain:%s:%.2f" % [colour.to_html(), glow]
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = colour
		m.roughness = 0.7
		if glow > 0.0:
			m.emission_enabled = true
			m.emission = colour
			m.emission_energy_multiplier = glow
		_materials[key] = m
	return _materials[key]

## The pieces that are drawn as stand-ins because their model file is missing:
## piece -> the model name the kit is waiting for.
static func missing_models() -> Dictionary:
	var out := {}
	for name: String in PIECES:
		var m := String(PIECES[name].model)
		if not m.contains("%d") and not ResourceLoader.exists(MODELS % m):
			out[name] = m
	return out
