## A challenge is fixed when the level is selected. Crossing midnight never
## reassigns a finish to a different map or mixes it with regular records.
class_name Challenge
extends RefCounted

const MODES := ["rush", "float", "life", "mirror"]
const NAMES := {"rush": "Rush Hour", "float": "Low Gravity", "life": "One Life", "mirror": "Mirror"}
const RULES := {
	"rush": "Extra vans race up the outside lanes.",
	"float": "Hang longer. Gravity is 30% weaker.",
	"life": "No checkpoints or free saves.",
	"mirror": "The course flips left to right.",
}

static func today() -> int:
	return floori(Time.get_unix_time_from_system() / 86400.0)

static func daily(levels: Array, day: int) -> Dictionary:
	var pool := levels.filter(func(e: Dictionary) -> bool: return not e.has("problems") and e.get("index", 0) != LevelCatalog.AFTER_HOURS)
	if pool.is_empty():
		return {}
	# A full rotation of the build list, with the modifier shifted on each lap.
	var lap := floori(float(day) / pool.size())
	return {"level": pool[posmod(day, pool.size())].id, "day": day, "mode": MODES[posmod(day + lap, MODES.size())]}

static func title(spec: Dictionary) -> String:
	return ("Daily  /  " if spec.has("day") else "") + NAMES.get(spec.get("mode", ""), "")

static func unlocked(save: Progress) -> bool:
	for world in range(1, Progress.WORLDS + 1):
		if save.levels_finished(world) >= 8:
			return true
	return false

static func key(spec: Dictionary, level: String, difficulty: String) -> String:
	if spec.has("day"):
		return "day/%d" % int(spec.day)
	return "%s/%s/%s" % [spec.mode, level, difficulty]

static func record(save: Progress, spec: Dictionary, level: String, difficulty: String) -> Dictionary:
	return save.data.get("challenge_records", {}).get(key(spec, level, difficulty), {})

static func streak(save: Progress, day: int) -> int:
	return int(save.data.get("streak", 0)) if int(save.data.get("last_day", -2)) >= day - 1 else 0

static func finish(save: Progress, run: Dictionary, result: Dictionary) -> void:
	var spec: Dictionary = run.challenge
	var records: Dictionary = save.data.get_or_add("challenge_records", {})
	var r: Dictionary = records.get_or_add(key(spec, run.level, run.difficulty), {})
	var top := Progress.place_time(r.get("top_times", [r.best_time] if r.has("best_time") else []), run.time)
	r.top_times = top.times
	result.top_times = top.times
	result.top_index = top.index
	r.finished = true
	r.best_splits = Progress.best_splits(r, run.get("splits", []))
	if run.time < r.get("best_time", INF):
		result.new_best_time = true
		r.best_time = run.time
	if run.get("score", 0) > r.get("best_score", -1):
		result.new_best_score = true
		r.best_score = run.get("score", 0)
	if spec.has("day"):
		var last := int(save.data.get("last_day", -2))
		if int(spec.day) > last:
			save.data.streak = streak(save, spec.day) + 1
			save.data.last_day = spec.day

static func prepare(plan: LevelPlan, mode: String) -> void:
	if mode == "life":
		plan.checkpoints.assign([0])
	if mode != "rush":
		return
	# Approach from behind the starting formation. Normal spacing, road
	# hazards and driver braking still apply to the extra vehicles.
	for lane: int in [1, plan.lanes]:
		plan.flows.append({"id": "rush_%d" % lane, "section": plan.sections[0].id,
			"lane": lane, "kinds": ["van"], "speed": LevelTuning.along(23.0),
			"gaps": [12.0], "front": plan.start_at - 45.0, "count": 5,
			"jitter": {"gap": 0.0, "speed": 0.0}, "behaviours": [],
			"on_event": false, "relative": false, "entry": "", "restart_only": false})

# Recorded voice cannot swap directions. Use the corrected subtitle alone
# for these two calls in Mirror. Other uses of "right" are not directions.
const ROUTE_CALLS := ["w1.l2.intro.a", "story.w1.l8.reroute"]

static func directions(line: String, mode: String) -> String:
	if mode != "mirror":
		return line
	var words := RegEx.new()
	words.compile("\\b(LEFT|RIGHT|left|right)\\b")
	var swap := {"LEFT": "RIGHT", "RIGHT": "LEFT", "left": "right", "right": "left"}
	var matches := words.search_all(line)
	matches.reverse()
	for word: RegExMatch in matches:
		line = line.left(word.get_start()) + swap[word.get_string()] + line.substr(word.get_end())
	return line

## Counter-reflect the lettering once the level and scenery have put
## signs into their final transforms. Leave physical arrows reflected.
static func reflect_signs(scene: Node) -> void:
	for sign: Label3D in scene.find_children("*", "Label3D", true, false):
		if sign.billboard == BaseMaterial3D.BILLBOARD_DISABLED:
			sign.basis.x = -sign.basis.x

## Reflect the rendered world before the HUD. Horizontal controls are
## reflected too, so steering and looking follow screen directions.
static func reflect_world(parent: Node) -> void:
	var layer := CanvasLayer.new()
	layer.layer = -1
	parent.add_child(layer)
	var pane := ColorRect.new()
	pane.set_anchors_preset(Control.PRESET_FULL_RECT)
	pane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
shader_type canvas_item;
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_nearest;
void fragment() { COLOR = texture(scene, vec2(1.0 - SCREEN_UV.x, SCREEN_UV.y)); }
"""
	pane.material = mat
	layer.add_child(pane)
