## The look of each world, as data: sky, fog, glow, light, weather and the
## road's surface. A level names its world's look with b.look("<kit>"); a
## world whose look is not made yet is a named stub that falls back to World 1.
##
## QUALITY is what the "Scenery and lights" setting scales. It never changes
## what is solid.
class_name WorldLook
extends RefCounted

const DEFAULT := "night_port"
const PLAIN := "plain"
## World 2's sun: degrees from straight ahead at the start of a road (-z), turning to the right.
const SUN_TURN_DRY_RUN := 28.0

## The quality setting: how many real lights there may be at once in all
## (`lights`: the hard cap, counting every light the level itself adds), how
## many of them may be vehicles' headlights, rain streaks, glow strength, how
## much of the thinned scenery is placed (0..1), how far scenery is drawn
## (metres), and whether the sky casts shadows and is mirrored in the road.
const QUALITY := {
	"low": {"lights": 4, "headlights": 1, "rain": 500, "glow": 0.6, "density": 0.35, "far": 300.0, "shadows": false, "sky_mirror": false},
	"medium": {"lights": 8, "headlights": 2, "rain": 1400, "glow": 0.85, "density": 0.7, "far": 460.0, "shadows": true, "sky_mirror": true},
	"high": {"lights": 14, "headlights": 3, "rain": 2800, "glow": 1.0, "density": 1.0, "far": 640.0, "shadows": true, "sky_mirror": true},
}
## The Compatibility renderer lights one mesh with at most eight lights of a
## kind; the road is one mesh, so more would only flicker.
const COMPATIBILITY_LIGHTS := 6
## The plain look has no budget to speak of: the level's own lights all light, as they did.
const PLAIN_LIGHTS := 64

const WORLDS := {
	# World 1, "Night Shift": a container port at night in the rain.
	"night_port": {
		"world": 1,
		"sky": {"shader": "res://src/look/sky_night.gdshader", "picture": "res://assets/look/w1_sky_night.jpg", "energy": 0.9},
		"ambient": {"colour": Color(0.3, 0.36, 0.56), "energy": 0.55},
		"fog": {"colour": Color(0.085, 0.075, 0.14), "density": 0.0026, "sky": 0.12},
		"glow": {"intensity": 0.9, "bloom": 0.06, "threshold": 0.95, "strength": 1.05},
		"exposure": 1.0,
		# The light from the sky: dim and cool, from behind the runner's left shoulder, so roofs have a lit top.
		"sky_light": {"turn": Vector3(-52.0, 150.0, 0.0), "colour": Color(0.55, 0.66, 1.0), "energy": 0.42},
		"weather": "rain",
		"rain": {"fall": Vector3(2.0, -19.0, 1.0), "colour": Color(0.62, 0.7, 0.86, 0.2)},
		"road": {"shader": "res://src/look/road_wet.gdshader", "asphalt": "res://assets/look/w1_asphalt.jpg", "wet": 1.0},
		"lamp": {"colour": Color(1.0, 0.62, 0.28), "energy": 1.7, "range": 30.0, "angle": 66.0, "pool": 0.1, "streak": 0.6},
		"headlight": {"colour": Color(1.0, 0.94, 0.82), "energy": 1.1, "range": 42.0, "angle": 28.0},
		"dressing": true,
		"theme": "port_approach",
	},
	# World 2, "Dry Run": dawn in a red sandstone canyon, dry and clear, the sun low ahead on the right.
	"dry_run": {
		"world": 2,
		# No picture: the shader draws the approved sky's colours; "sun" is where its glow is (see sky_light).
		"sky": {"shader": "res://src/look/sky_dawn.gdshader", "energy": 1.0, "params": {"sun_turn": deg_to_rad(SUN_TURN_DRY_RUN)}},
		# The sun is ahead, so most of what a runner sees is in shade: the shade is lit strongly and warm
		# (the red rock's own bounce), and a backlit truck or hazard keeps its colours.
		"ambient": {"colour": Color(0.86, 0.66, 0.7), "energy": 0.85},
		"fog": {"colour": Color(0.86, 0.63, 0.6), "density": 0.0011, "sky": 0.0},
		# Only lamps and the sun's disc bloom: the sky and sunlit rock stay under the threshold. The two
		# tight blur levels are on, so a lit lamp two pixels across at 150 m has a halo against the sky.
		"glow": {"intensity": 0.8, "bloom": 0.0, "threshold": 1.5, "strength": 0.9, "levels": [0.8, 1.0, 1.0, 0.0, 0.6]},
		"exposure": 1.0,
		"grade": {"saturation": 1.2, "contrast": 1.05},
		# The sun: warm, 15 degrees up, ahead of the runner and to the right.
		"sky_light": {"turn": Vector3(-15.0, 180.0 - SUN_TURN_DRY_RUN, 0.0), "colour": Color(1.0, 0.8, 0.58), "energy": 1.25, "far": 160.0},
		"weather": "dry",
		"road": {"shader": "res://src/look/road_wet.gdshader", "asphalt": "res://assets/look/w2_asphalt.jpg", "wet": 0.0,
			"tint": Color(0.86, 0.8, 0.78), "paint_glow": 0.0},
		# No lamp posts in the canyon; the values serve the fleet's headlights and the light cap.
		"lamp": {"colour": Color(1.0, 0.72, 0.4), "energy": 1.0, "range": 26.0, "angle": 60.0, "pool": 0.0, "streak": 0.0},
		"headlight": {"colour": Color(1.0, 0.95, 0.86), "energy": 0.5, "range": 36.0, "angle": 28.0},
		# By day a hazard's own colours are lifted a little, so it reads on its shadow side against the sky.
		"hazard_glow": {"plain": 0.3, "stripes": 0.6},
		"dressing": true,
		"theme": "canyon_floor",
	},
	# Worlds 3 to 5 have no look of their own yet: each is a name that falls back to World 1's.
	"cold_chain": {"world": 3, "like": "night_port"},
	"meltdown": {"world": 4, "like": "night_port"},
	"dispatch": {"world": 5, "like": "night_port"},
	# The grey test look the game had before it had worlds (run with --look=off).
	"plain": {
		"world": 0,
		"sky": {"colour": Color(0.42, 0.5, 0.6)},
		"ambient": {"colour": Color(0.75, 0.78, 0.85), "energy": 0.7},
		"fog": {"colour": Color(0.42, 0.5, 0.6), "density": 0.0012, "sky": 1.0},
		"glow": {},
		"exposure": 1.0,
		"sky_light": {"turn": Vector3(-48.0, 35.0, 0.0), "colour": Color(1.0, 1.0, 1.0), "energy": 1.1, "far": 160.0},
		"weather": "clear",
		"dressing": false,
	},
}

## The look a kit names: its own, the one it is like, or World 1's for a name nobody made.
static func of(kit: String) -> Dictionary:
	var w: Dictionary = WORLDS.get(kit, WORLDS[DEFAULT])
	var seen := 0
	while w.has("like") and seen < 4:
		w = WORLDS.get(String(w.like), WORLDS[DEFAULT])
		seen += 1
	return w

static func quality(name: String) -> Dictionary:
	return QUALITY.get(name, QUALITY.medium)

## The weather a level gets: what it names ("rain" or "wet": rain on a wet road; "dry": neither),
## or its world's ("clear" is the builder's "nothing named").
static func weather(world: Dictionary, named: String) -> String:
	return named if named != "" and named != "clear" else String(world.get("weather", "clear"))
