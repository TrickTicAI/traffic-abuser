## What a level script talks to. A level is one file with
##   func define(b: LevelBuilder) -> void
## that only calls the methods here. build() turns the calls into a LevelDef.
##
## Every method checks what it is given and records a plain message with the
## script line, so a mistake is reported where it was made; nothing is
## guessed. Distances are metres along the road, lanes count from the left
## starting at 1 (L1 is the left lane), speeds are m/s, and a vehicle's place
## is where its front bumper is. Everything that can be referred to has an id
## the script chooses, and ids never depend on the order of calls.
##
## The full interface with an example is in the design notes,
## "Writing a level".
class_name LevelBuilder
extends RefCounted

var d: Dictionary = LevelDef.empty()
var errors: Array[String] = []
var source := ""
var _section := ""
var _lines := {}                # "flow 'slow'" -> "01_level.gd:12: ", where each thing was declared

# ---- the level --------------------------------------------------------------

## Required first call. `id` is the level's permanent name in saves and tools,
## for example "w1-01-first-shift".
func level(id: String, name: String) -> LevelBuilder:
	if not _is_id(id):
		_err("level id '%s' must be lower-case letters, digits and dashes" % id)
	d.id = id
	d.name = name
	return self

## Which world (1 to 5) and which level in it (1 to 8).
func world(world_number: int, index: int) -> LevelBuilder:
	if index < 1 or index > 8:
		_err("world(%d, %d): worlds are 1 to 5 and levels 1 to 8" % [world_number, index])
	return _slot(world_number, index)

## The ninth slot is a remix, separate from the eight campaign clears.
func after_hours(world_number: int) -> LevelBuilder:
	return _slot(world_number, LevelCatalog.AFTER_HOURS)

func _slot(world_number: int, index: int) -> LevelBuilder:
	if world_number < 1 or world_number > 5:
		_err("world(%d, %d): worlds are 1 to 5 and levels 1 to 8" % [world_number, index])
	d.world = world_number
	d.index = index
	return self

## One line: the level's new idea. Shown on the map.
func idea(text: String) -> LevelBuilder:
	d.idea = text
	return self

## The level is not in the build yet, and why. The level list (LevelList) then
## lists it with that as a problem, so the menus show it locked and never
## start it. It is still a sound level: a direct start (--level on the
## command line, the bot, the tools, the tests) loads it as any other. For a
## level that is merged but does not yet pass at the movement the game ships
## with; the pull request that makes it pass removes the call.
func hold_back(why: String) -> LevelBuilder:
	if why.strip_edges() == "":
		_err("hold_back(): say why the level is not in the build yet")
	d.held_back = why.strip_edges()
	return self

## Seed for the level's small random variations (flow jitter). Same seed, same level.
func random_seed(value: int) -> LevelBuilder:
	d.seed = value
	return self

func look(kit: String, sky := "", light := "", weather := "clear") -> LevelBuilder:
	d.look = {"kit": kit, "sky": sky, "light": light, "weather": weather, "themes": d.look.get("themes", [])}
	return self

## The scenery beside the road from `from` on, until the next dress() takes
## over (the first one also covers the road before it): a theme of the world's
## kit, for example b.dress("port_approach").dress("container_yard", 460).
## The themes are listed in src/look/dress_kit.gd; looks only.
func dress(theme: String, from := 0.0) -> LevelBuilder:
	(d.look.themes as Array).append({"theme": theme, "from": LevelTuning.along(from)})
	return self

func music(track: String) -> LevelBuilder:
	d.music = track
	return self

## Three-star time, two-star (par) time and the one-star reference time the
## time bonus counts from. Seconds; fast < par < one_star.
func stars(fast: float, par: float, one_star: float) -> LevelBuilder:
	d.stars = {"fast": fast, "par": par, "one_star": one_star}
	return self

## Score needed for each rank.
func ranks(c: float, b: float, a: float, s: float) -> LevelBuilder:
	if not (c < b and b < a and a < s):
		_err("ranks(%s, %s, %s, %s) must rise from C to S" % [c, b, a, s])
	d.ranks = {"c": c, "b": b, "a": a, "s": s}
	return self

## The level's own dare, the third badge beside "all coins" and "no deaths":
## b.dare("no-double-jump", "Finish without the double jump"). The ids the
## game can judge are listed in LevelCatalog.DARES.
## `what` identifies a vehicle kind, a coin id, a coin arc prefix or a count.
func dare(id: String, text: String, what := "") -> LevelBuilder:
	if not LevelCatalog.DARES.has(id):
		_err("dare \"%s\" is not one the game can judge (%s)" % [id, ", ".join(LevelCatalog.DARES.keys())])
	d.dare = {"id": id, "text": text, "what": what}
	return self

## Where the finish gate stands.
func finish(at: float) -> LevelBuilder:
	d.finish = {"at": LevelTuning.along(at)}
	return self

## The finish is a line across the road (level rule 8): crossing its plane at
## any height finishes, on a surface or in the air, and nothing at it is solid
## or deadly. A finish that stands over a gap (crossed off a kicker) has a
## floor: a body wholly below `low` metres above the road at the finish is in
## the pit, short of the line. `easy_low` is the floor on Easy (negative is
## below the road). Call after finish().
func finish_floor(low: float, easy_low := NAN) -> LevelBuilder:
	d.finish.low = low
	if not is_nan(easy_low):
		d.finish.easy_low = easy_low
	return self

## The old name of finish_floor(), from when the finish was a gate with a
## height window. `high` is no longer a limit: the plane has no top.
func finish_gate(low: float, high: float, easy_low := NAN) -> LevelBuilder:
	if not (low < high):
		_err("finish_gate(%s, %s): low must be under high" % [low, high])
	return finish_floor(low, easy_low)

## How far below the road a fall ends the attempt (default 30 m).
func kill_depth(metres: float) -> LevelBuilder:
	d.kill_depth = metres
	return self

# ---- road ---------------------------------------------------------------------

## Loop objective. Each role names a one-vehicle flow. A stage starts on
## its named roof on retry, and consumes the listed number of delivered items.
func arena(items: Array, targets: Array, stages: Array, capacity := 3, recharge := 1) -> LevelBuilder:
	d.arena = {"items": items, "targets": targets, "stages": stages, "capacity": capacity, "recharge": recharge}
	return self

## The road. Chain pieces in driving order: b.road().lanes(3).straight(300).arc(-20, 400)
func road() -> RoadPart:
	return RoadPart.new(self)

class RoadPart extends RefCounted:
	var b: LevelBuilder
	func _init(p_b: LevelBuilder) -> void:
		b = p_b

	func lanes(count: int) -> RoadPart:
		b.d.road.lanes = count
		return self

	## Where the road begins in the world and which way it heads (0 is north,
	## positive turns left). Only needed when the default (origin, north) is wrong.
	func origin(x: float, y: float, z: float, heading_deg := 0.0) -> RoadPart:
		b.d.road.start = [x, y, z]
		b.d.road.heading = heading_deg
		return self

	func surface(kind: String) -> RoadPart:
		b.d.road.surface = kind
		return self

	## A straight piece. `rise` is how much it climbs (negative falls).
	func straight(length: float, rise := 0.0) -> RoadPart:
		var piece := {"straight": LevelTuning.along(length)}
		if rise != 0.0:
			piece.rise = rise
		b.d.road.pieces.append(piece)
		return self

	## A curve of `degrees` (positive turns left) with the given radius.
	func arc(degrees: float, radius: float, rise := 0.0) -> RoadPart:
		var piece := {"arc": degrees, "radius": LevelTuning.along(radius)}
		if rise != 0.0:
			piece.rise = rise
		b.d.road.pieces.append(piece)
		return self

	## A stretch with no road surface: vehicles fly or fall. `edge` is how its
	## banks read (LevelGapEdges, looks only): "trench" (default), "water" or "none".
	func gap(id: String, from: float, to: float, edge := "trench", lanes: Array = []) -> RoadPart:
		if not LevelGapEdges.EDGES.has(edge):
			b._err("gap '%s': edge is \"trench\", \"water\" or \"none\", not '%s'" % [id, edge])
		var g := {"id": id, "from": LevelTuning.along(from), "to": LevelTuning.along(to)}
		if edge != "trench":
			g.edge = edge
		if not lanes.is_empty():
			g.lanes = lanes.duplicate()
		b._road_item("gaps", g)
		return self

	## A lift bridge: a leaf of road hinged at `pivot`, `length` long, over a gap
	## declared with .gap() at the same place. An event raises it (.raise(id));
	## `settings` are LevelLift's (rate, deadline_angle, lanes, booms, "easy": {...}).
	func lift(id: String, pivot: float, length: float, settings := {}) -> RoadPart:
		b._lines["lift '%s'" % id] = b._where()
		b.d.road.lift = LevelLift.data(id, pivot, length, settings)
		return self

	## The lift's last truck (after .lift()): the vehicle of flow `flow_id` the
	## lift parks in its (rerouted) lane leads the row from the crest, and `at`
	## seconds after the lift's event it falls off the leaf's side into the
	## water, in view, after a signal (horn, hazard lights). Its roof is a
	## take-off until then. `settings`: vehicle (that number of the flow;
	## default its front one), signal (s, default 1.5, at least 1), fall ("out":
	## the nearer side, default; "left" or "right"), crest (m short of the tip,
	## default 1), and "easy"/"brutal": {...} for that difficulty. See
	## LevelLift's header.
	func last_truck(flow_id: String, at: float, settings := {}) -> RoadPart:
		if not b.d.road.has("lift"):
			b._err("last_truck('%s'): put it after .lift()" % flow_id)
			return self
		b.d.road.lift.last_truck = LevelLift.last_data(flow_id, at, settings)
		return self

	## A far-bank receiver flow of the lift (after .lift()): its vehicles past
	## the leaf's tip when the lift starts keep their own speed and lane (no
	## reroute, no park, no run over the leaf). Call once per flow.
	func receiver(flow_id: String) -> RoadPart:
		if not b.d.road.has("lift"):
			b._err("receiver('%s'): put it after .lift()" % flow_id)
			return self
		var list: Array = b.d.road.lift.get("receivers", [])
		list.append(flow_id)
		b.d.road.lift.receivers = list
		return self

	## A launch ramp in one lane, ending at `at` (put it at a gap's near edge).
	func ramp(id: String, at: float, lane: int, length := 8.0, height := 1.4) -> RoadPart:
		b._road_item("ramps", {"id": id, "at": LevelTuning.along(at), "lane": lane, "length": length, "height": height})
		return self

	## A kicker across `lanes`: a launch ramp `length` metres long whose lip,
	## `lip` metres above the road, stands at `at` (a gap's near edge). Every
	## vehicle in those lanes drives up it and flies the gap; its speed decides
	## where it comes down. `angle` is the slope at the lip in degrees (0: the
	## plain curve, atan(2 lip / length)); a steeper angle gives a curved
	## transition and a straight run to the lip. A landing lower than the lip is
	## the road itself: put a falling piece under the gap, as in
	## .straight(30, -4.0) for a far side 4 m lower (see LevelKickers).
	func kicker(id: String, at: float, lanes: Array, length := 20.0, lip := 1.2, angle := 0.0) -> RoadPart:
		var problem := LevelKickers.shape_problem(length, lip, angle)
		if problem != "":
			b._err("kicker '%s': %s" % [id, problem])
		b._road_item("kickers", {"id": id, "at": LevelTuning.along(at), "lanes": lanes.duplicate(), "length": LevelTuning.along(length),
			"authored_length": length, "lip": lip, "slope": LevelKickers.authored_slope(maxf(length, 0.001), lip, angle)})
		return self

	## A column of air over one lane. Rise is the apex above the runner's feet.
	func updraft(id: String, at: float, lane: int, rise: float) -> RoadPart:
		b.d.road.get_or_add("updrafts", [])
		b._road_item("updrafts", {"id": id, "at": LevelTuning.along(at), "lane": lane, "rise": rise})
		return self

	## A way off the road whose nose is at `at`, on the "left" or "right".
	## Vehicles sent there leave the level; a runner still on one can jump
	## back for `length` metres past the nose, while the ramp drops `drop` metres.
	## A runner carried off by it ends the attempt; `cause` is what the game
	## calls that ("wrong turn" for a branch exit; "exit" by default).
	func exit(id: String, at: float, side: String, length := 30.0, drop := 6.0, cause := "exit") -> RoadPart:
		b._road_item("exits", {"id": id, "at": LevelTuning.along(at), "side": side, "length": LevelTuning.along(length), "drop": drop, "cause": cause})
		return self

	## An on-ramp that joins the road's outer lane on the "left" or "right"
	## at `at`. A flow told to .enter_by() it drives up the ramp and is on
	## the road from there; `length` is how long the merge runs alongside.
	func entry(id: String, at: float, side: String, length := 60.0) -> RoadPart:
		b._road_item("entries", {"id": id, "at": LevelTuning.along(at), "side": side, "length": LevelTuning.along(length)})
		return self

	## A stretch with a different surface.
	## A second road beside this one at its own height (an express viaduct):
	## `lanes` wide on the "left" or "right", parallel to the main road from
	## `from` to `to`, at `heights` above it ([[distance, metres], ...], an
	## S-curve between each pair). Its lanes are numbered on from the main
	## road's: 0 and -1 on the left, n+1 and n+2 on the right; flows, hazards
	## and coins use those numbers. It swings in before `from` and away after
	## `to`, and a vehicle on it past `to` has left the level. `gap` is the
	## space between the two roads beyond a lane's width: a lane's width by
	## default, which leaves a strip between the two paved edges for the posts
	## of both roads.
	func upper(id: String, side: String, lane_count: int, from: float, to: float, heights: Array, gap := LevelCatalog.LANE_WIDTH) -> RoadPart:
		var knots: Array = []
		for k: Variant in heights:
			if k is Array and (k as Array).size() == 2:
				knots.append([LevelTuning.along(float(k[0])), float(k[1])])
			else:
				b._err("upper road '%s': heights are [distance, metres] pairs" % id)
		if not b.d.road.has("upper"):
			b.d.road.upper = []
		b._lines["upper road '%s'" % id] = b._where()
		b.d.road.upper.append({"id": id, "side": side, "lanes": lane_count, "from": LevelTuning.along(from),
			"to": LevelTuning.along(to), "gap": gap, "heights": knots})
		return self

	## Terraces (LevelTerraces): a road beside this one on the canyon wall,
	## `height` metres up, running straight in and out (it does not swing), with
	## a deadly rock step down to the road inside it. Terraces on one side stack
	## outward in the order written; their lanes are numbered on as an upper
	## road's are. `gap` is the space between the two roads' lanes beyond a
	## lane's width (3.4 m: lane middles 7.0 m apart). See terrace_end,
	## terrace_exit and tunnel. Set cliff to false on the outer terrace for
	## an exposed ridge with open sky on both sides.
	func terrace(id: String, side: String, lane_count: int, height: float, from: float, to: float, gap := 3.4, cliff := true) -> RoadPart:
		upper(id, side, lane_count, from, to, [[from, height], [to, height]], gap)
		var u: Dictionary = b.d.road.upper.back()
		u.terrace = true
		u.cliff = cliff
		u.straight = true
		return self

	## A terrace ends at `at`. With `land` below 0 it breaks off: its traffic
	## drives off the end, falls onto the rock shelf at the height of the road
	## inside it and is wrecked there (the pour). With `land` 0 or more the deck
	## ends and the road goes on `land` metres above the main road straight
	## after it (an apron below): its traffic drives off, falls, lands on its
	## wheels and drives on, and a rider stays pressed onto the roof (the ride
	## down). Call it right after terrace(); `to` of a riding terrace is where
	## the apron ends.
	func terrace_end(id: String, at: float, land := -1.0) -> RoadPart:
		for u: Dictionary in b.d.road.get("upper", []):
			if String(u.id) != id:
				continue
			var h := float(u.heights[0][1])
			var a := LevelTuning.along(at)
			u.end = {"at": a, "land": land}
			if land < 0.0:
				u.to = a
				u.heights = [[float(u.from), h], [a, h]]
			else:
				u.heights = [[float(u.from), h], [a, h], [a + LevelTerraces.DROP_RUN, land], [float(u.to), land]]
			return self
		b._err("terrace_end: no terrace '%s'" % id)
		return self

	## One lane of a terrace leaves into a tunnel at `at`: its vehicles are off
	## the road from there and gone `length` metres on; a rider carried in has
	## taken a `cause` ("wrong turn").
	func terrace_exit(id: String, lane: int, at: float, cause := "wrong turn", length := 30.0) -> RoadPart:
		LevelTerraces.add(b.d.road, "terrace_exits", {"id": id, "lane": lane, "at": LevelTuning.along(at), "length": LevelTuning.along(length), "cause": cause})
		return self

	## A rock tunnel over `lanes` (of any road) from `from` to `to`: a roof the
	## traffic drives under, `clear` metres above that road (deadly rock).
	func tunnel(id: String, lanes: Array, from: float, to: float, clear := 5.5) -> RoadPart:
		LevelTerraces.add(b.d.road, "tunnels", {"id": id, "lanes": lanes.duplicate(), "from": LevelTuning.along(from), "to": LevelTuning.along(to), "clear": clear})
		return self

	func surface_zone(id: String, from: float, to: float, kind: String) -> RoadPart:
		b._road_item("surfaces", {"id": id, "from": LevelTuning.along(from), "to": LevelTuning.along(to), "kind": kind})
		return self

# ---- sections and checkpoints -------------------------------------------------

## Starts a section; flows, events and the start vehicle declared after this
## call belong to it. The first section is the level start; each later one is
## a checkpoint. Call .at(distance) on it.
func section(id: String) -> SectionPart:
	var s := {"id": id, "at": 0.0, "time": 0.0 if d.sections.is_empty() else -1.0, "easy_only": false, "note": "", "start": {}}
	_add("sections", s)
	_section = id
	return SectionPart.new(self, s)

class SectionPart extends RefCounted:
	var b: LevelBuilder
	var s: Dictionary
	func _init(p_b: LevelBuilder, p_s: Dictionary) -> void:
		b = p_b
		s = p_s

	## Distance along the road where the section starts (the checkpoint line).
	func at(distance: float) -> SectionPart:
		s.at = LevelTuning.along(distance)
		return self

	## Seconds into the level at which a three-star run reaches this section.
	## Traffic declared in this section is described as it stands at this
	## moment. Left out, it is taken from the distance and the three-star time.
	func time(seconds: float) -> SectionPart:
		if seconds <= 0.0:
			b._err("section '%s': time(%s) must be above 0" % [s.id, seconds])
		s.time = seconds
		return self

	## A checkpoint that exists only on Easy.
	func easy_only() -> SectionPart:
		s.easy_only = true
		return self

	func note(text: String) -> SectionPart:
		s.note = text
		return self

## The vehicle the runner stands on when the current section starts: one
## vehicle in `lane` with its front at the section's distance. For the first
## section it is part of the traffic; for a checkpoint it exists only after a
## restart there, and traffic in its way is left out of that restart. Returns
## the flow, so it can be given behaviours
## (b.start_vehicle("van", 2, 22).wreck_at(380)).
func start_vehicle(kind: String, lane: int, speed: float) -> FlowPart:
	var sec := _current_section("start_vehicle")
	if sec.is_empty():
		return FlowPart.new(self, {"behaviours": [], "variants": {}})
	var id := "%s.start" % sec.id
	var f := flow(id).lane(lane).kinds([kind]).speed(speed).count(1)
	f.f.front = float(sec.at)
	f.f.restart_only = d.sections.size() > 1
	sec.start = {"flow": id, "index": 0}
	return f

## Start the current section on a vehicle that is already in the traffic:
## number `index` of `flow_id` (0 is the front one).
func start_on(flow_id: String, index: int) -> LevelBuilder:
	var sec := _current_section("start_on")
	if not sec.is_empty():
		sec.start = LevelCluster.start_ref(self, flow_id, index)       # a flow's vehicle, or a cluster's by number (level_cluster.gd)
	return self

## A place `size` metres after the place `at`, in the documents' metres, where
## that stretch is a built thing's own size (a canopy's depth, a booth's
## length) and so does not change with the preset: a canopy that begins 2 m
## past a stop line begins 2 m past it at every traffic speed, where a place
## written as a second distance along the road would drift away from the line
## as the traffic gets faster. At the base preset the result is at + size.
func after(at: float, size: float) -> float:
	return (LevelTuning.along(at) + size) / LevelTuning.traffic()

## A place one leap past a standing thing, in the documents' metres, for
## whatever takes a place along the road (the finish, a coin, an event).
## The thing's near face is at `at`, it is `depth` deep and `top` high (sizes:
## they do not change with the preset), and the place is `leap` metres past
## its far edge at the base preset. That stretch is jumped, so it is scaled
## with the jump (the double-jump flight at Flow 0 from `top` down to the
## road), not with the traffic as other places are: a gate 12 m past a parked
## truck at the base preset would be 15 m past it at traffic x1.25, further
## than the jump has grown. At the base preset the result is at + depth + leap.
func past(at: float, depth: float, top: float, leap: float) -> float:
	return (LevelTuning.along(at) + depth + LevelTuning.leap(leap, top)) / LevelTuning.traffic()

# ---- traffic --------------------------------------------------------------------

## The number of the vehicle of a flow whose middle is nearest to road
## distance `at` as its section starts (the flow must be declared already).
## For a start vehicle or a coin that belongs at a place: a flow's count, and
## so its numbering, changes with the movement preset.
func near(flow_id: String, at: float) -> int:
	at = LevelTuning.along(at)
	for f: Dictionary in d.flows:
		if String(f.id) != flow_id:
			continue
		var kinds: Array = f.kinds
		var gap_list: Array = f.gaps
		var front := float(f.front)
		var best := 0
		var best_d := INF
		for i in maxi(int(f.count), 1):
			var length := float(LevelCatalog.vehicle(String(kinds[i % kinds.size()])).get("length", 7.0)) if not kinds.is_empty() else 7.0
			var dist := absf(front - length * 0.5 - at)
			if dist < best_d:
				best_d = dist
				best = i
			front -= length + float(gap_list[i % gap_list.size()])
		return best
	_err("near('%s', %s): no flow of that name is declared yet" % [flow_id, at])
	return 0

## From the front of a flow's vehicle 0 to the rear end of its last one, in real metres.
static func span(flow: Dictionary) -> float:
	var total := 0.0
	var kinds: Array = flow.kinds
	var gap_list: Array = flow.gaps
	for n in int(flow.count):
		total += float(LevelCatalog.vehicle(String(kinds[n % kinds.size()])).get("length", 7.0))
		if n < int(flow.count) - 1:
			total += float(gap_list[n % gap_list.size()])
	return total

func _flow_named(flow_id: String) -> Dictionary:
	for o: Dictionary in d.flows:
		if String(o.id) == flow_id:
			return o
	return {}

## Where another lane's traffic must stand at the start to be `gap` metres from
## one end of a flow at the moment that end's vehicle reaches `at` with its
## middle (where a .swerve() or .speed_zone() at `at` takes hold of it), in the
## documents' metres (for .fill(), .fill_from(), .front()).
##   end "front": the place of a rear end that is then `gap` ahead of the
##       front of the flow's vehicle 0;
##   end "rear":  the place of a front that is then `gap` behind the rear end
##       of the flow's last vehicle.
## `speed` is the other lane's (the documents' m/s). The flow's own end is
## wherever its fill left it at this preset, and the space is a gap (scaled
## with the jump), so a lane the flow is merged into closes up around it the
## same way at every preset.
func meets(flow_id: String, end: String, at: float, speed: float, gap: float) -> float:
	var flow := _flow_named(flow_id)
	if flow.is_empty() or float(flow.get("speed", 0.0)) <= 0.0 or int(flow.count) < 1 or not ["front", "rear"].has(end):
		_err("meets('%s', '%s'): needs a counted flow of yours declared before it, and \"front\" or \"rear\"" % [flow_id, end])
		return at
	var kinds: Array = flow.kinds
	var index := 0 if end == "front" else int(flow.count) - 1
	var half := float(LevelCatalog.vehicle(String(kinds[index % kinds.size()])).get("length", 7.0)) * 0.5
	var real_at := LevelTuning.along(at)
	var then: float          # where the flow's end is when its vehicle's middle is at `at`
	var seconds: float
	if end == "front":
		then = real_at + half
		seconds = (then - float(flow.front)) / float(flow.speed)
		then += LevelTuning.gap(gap)
	else:
		then = real_at - half
		seconds = (then - (float(flow.front) - span(flow))) / float(flow.speed)
		then -= LevelTuning.gap(gap)
	return (then - LevelTuning.along(speed) * seconds) / LevelTuning.traffic()

## A stream of vehicles in one lane. Describe it as it stands when its section
## starts: b.flow("slow").lane(3).kinds(["van"]).speed(18).gap(5).front(120).count(8)
func flow(id: String) -> FlowPart:
	var f := {"id": id, "section": _section, "lane": 1, "kinds": [], "speed": 20.0, "gaps": [8.0], "front": 0.0,
		"count": 1, "jitter": {"gap": 0.0, "speed": 0.0}, "behaviours": [], "on_event": false, "relative": false,
		"entry": "", "restart_only": false, "variants": {}}
	if _section == "":
		_err("flow '%s' comes before any section: call b.section(id).at(distance) first" % id)
	_add("flows", f)
	return FlowPart.new(self, f)

## One vehicle: a flow of one, with its front at `front_at`.
func vehicle(id: String, kind: String, lane: int, front_at: float, speed: float) -> FlowPart:
	return flow(id).lane(lane).kinds([kind]).speed(speed).front(front_at).count(1)

## A fixed structure that is a place to stand (a kind the catalog marks
## `fixture`, such as "toll_canopy"): its middle over `lane`, its far end at
## `front_at`. The plan carries it as a vehicle that never moves, so a line, a
## coin or a section's start can name it like one: b.start_on(id, 0).
func fixture(id: String, kind: String, lane: int, front_at: float) -> FlowPart:
	if not bool(LevelCatalog.vehicle(kind).get("fixture", false)):
		_err("fixture '%s': '%s' is not a fixture kind" % [id, kind])
	return flow(id).lane(lane).kinds([kind]).speed(0.0).front(front_at).count(1)

## A few vehicles as one small group: b.cluster("c1").at(300).speed(18).add("van", 2).add("flatbed", 3, 8) (LevelCluster).
func cluster(id: String) -> LevelCluster.Part: return LevelCluster.part(self, id)

## A crossing: a road at a right angle across this one, with its own traffic (LevelCrossing.Part).
func rules(tag: String) -> LevelBuilder: return LevelRules.word(self, tag)       # the rule set the level is held to: "build3" (level_rules.gd)

func crossing(id: String) -> LevelCrossing.Part:
	return LevelCrossing.part(self, id)

class FlowPart extends RefCounted:
	var b: LevelBuilder
	var f: Dictionary
	func _init(p_b: LevelBuilder, p_f: Dictionary) -> void:
		b = p_b
		f = p_f

	func lane(index: int) -> FlowPart:
		f.lane = index
		return self

	## The vehicle kinds, repeated in this order down the flow: ["van", "van", "carrier"].
	func kinds(list: Array) -> FlowPart:
		f.kinds = list.duplicate()
		return self

	func speed(metres_per_second: float) -> FlowPart:
		f.speed = LevelTuning.along(metres_per_second)
		return self

	## The space between one vehicle's rear and the next one's front, the same down the flow.
	func gap(metres: float) -> FlowPart:
		f.gaps = [LevelTuning.gap(metres)]
		return self

	## Gaps in turn, repeating: .gaps([3, 4, 4, 5, 5]) is the gap behind
	## vehicle 0, behind vehicle 1, and so on.
	func gaps(list: Array) -> FlowPart:
		f.gaps = list.map(func(x: Variant) -> float: return LevelTuning.gap(float(x)))
		return self

	## Where the front of vehicle 0 (the one furthest ahead) is when the
	## flow's section starts. The rest follow behind it.
	func front(at: float) -> FlowPart:
		f.front = LevelTuning.along(at)
		return self

	## As many vehicles as fit between two distances, the front one's front
	## at `to`. Call after .kinds() and .gap().
	func fill(from: float, to: float) -> FlowPart:
		from = LevelTuning.along(from)
		to = LevelTuning.along(to)
		f.front = to
		f.count = 1
		var kinds: Array = f.kinds
		var gap_list: Array = f.gaps
		if kinds.is_empty() or gap_list.is_empty() or to <= from:
			b._err("flow '%s': fill(%s, %s) needs .kinds() and .gap() first and from before to" % [f.id, from, to])
			return self
		var rear := to
		var n := 0
		while n < 400:
			var length := float(LevelCatalog.vehicle(String(kinds[n % kinds.size()])).get("length", 7.0))
			if rear - length < from:
				break
			rear -= length + float(gap_list[n % gap_list.size()])
			n += 1
		if n == 0:
			b._err("flow '%s': nothing fits between %s and %s m" % [f.id, from, to])
		f.count = maxi(n, 1)
		return self

	## As many vehicles as fit from a rear end at `rear_at` forward to `to`:
	## the last one's rear is exactly at `rear_at`, plus `shift` of the flow's
	## own spacing (so two flows filled from the same mark with shifts 0 and
	## 0.5 run half a vehicle-and-gap out of step). Call after .kinds() and .gap().
	func fill_from(rear_at: float, to: float, shift := 0.0) -> FlowPart:
		return _fill_from(LevelTuning.along(rear_at), LevelTuning.along(to), shift)

	## The same, the rear end one of this flow's gaps ahead of the front of
	## vehicle 0 of another flow (the start van, say), wherever a movement
	## preset puts that.
	## `gap` (the documents' metres): another space between the two than this
	## flow's own first gap.
	func fill_ahead_of(flow_id: String, to: float, shift := 0.0, gap := -1.0) -> FlowPart:
		var other := b._flow_named(flow_id)
		if other.is_empty() or (f.gaps as Array).is_empty():
			b._err("flow '%s': fill_ahead_of('%s') needs that flow declared first, and .gap() before it" % [f.id, flow_id])
			return self
		return _fill_from(float(other.front) + (LevelTuning.gap(gap) if gap >= 0.0 else float(f.gaps[0])), LevelTuning.along(to), shift)

	## This flow as it is counted (.count(), or a single vehicle), its rear end
	## `gap` metres (the documents') ahead of the front of vehicle 0 of another
	## flow, wherever a movement preset puts that. The space is a gap: it grows
	## with the jump, not with the traffic's speed as a place along the road does.
	func ahead_of(flow_id: String, gap: float) -> FlowPart:
		var other := b._flow_named(flow_id)
		if other.is_empty() or int(f.count) < 1 or (f.kinds as Array).is_empty():
			b._err("flow '%s': ahead_of('%s') needs that flow declared first, and this one's .kinds() and .count()" % [f.id, flow_id])
			return self
		f.front = float(other.front) + LevelTuning.gap(gap) + LevelBuilder.span(f)
		return self

	## The same behind: this flow's front `gap` metres behind the rear end of
	## another flow's last vehicle.
	func behind_of(flow_id: String, gap: float) -> FlowPart:
		var other := b._flow_named(flow_id)
		if other.is_empty() or int(other.count) < 1:
			b._err("flow '%s': behind_of('%s') needs that flow declared first, with a count" % [f.id, flow_id])
			return self
		f.front = float(other.front) - LevelBuilder.span(other) - LevelTuning.gap(gap)
		return self

	func _fill_from(rear: float, to: float, shift: float) -> FlowPart:
		f.count = 1
		var kinds: Array = f.kinds
		var gap_list: Array = f.gaps
		if kinds.is_empty() or gap_list.is_empty():
			b._err("flow '%s': a fill needs .kinds() and .gap() first" % f.id)
			return self
		rear += shift * (float(LevelCatalog.vehicle(String(kinds[0])).get("length", 7.0)) + float(gap_list[0]))
		if to <= rear:
			b._err("flow '%s': nothing fits between %s and %s m" % [f.id, rear, to])
			return self
		# Numbered from the front, so the pattern of kinds and gaps is laid from there:
		# count how many fit, then put the front where the last one's rear lands on the mark.
		var n := 0
		var total := 0.0
		while n < 400:
			var length := float(LevelCatalog.vehicle(String(kinds[n % kinds.size()])).get("length", 7.0))
			var with_this := total + (float(gap_list[(n - 1) % gap_list.size()]) if n > 0 else 0.0) + length
			if rear + with_this > to + 0.001 and n > 0:
				break
			total = with_this
			n += 1
		f.count = maxi(n, 1)
		f.front = rear + total
		return self

	func count(vehicles: int) -> FlowPart:
		if vehicles < 1:
			b._err("flow '%s': count(%d) must be 1 or more; use .continuous() for an endless stream" % [f.id, vehicles])
		f.count = vehicles
		return self

	## An endless stream: the pattern of kinds and gaps repeats for as long as the level runs.
	func continuous() -> FlowPart:
		f.count = 0
		return self

	## Small seeded variation, so a stream does not look ruled: up to
	## +/- `gap_m` on each vehicle's place and +/- `speed_ms` on its speed.
	func jitter(gap_m: float, speed_ms := 0.0) -> FlowPart:
		f.jitter = {"gap": LevelTuning.gap(gap_m), "speed": LevelTuning.along(speed_ms)}
		return self

	## The flow does not exist until an event's spawn action starts it; it is
	## then described as it stands at that moment.
	func on_event() -> FlowPart:
		f.on_event = true
		return self

	## For a flow started by an event: its front is this many metres ahead of
	## the runner at that moment (negative is behind), instead of at .front().
	func ahead_of_player(metres: float) -> FlowPart:
		f.on_event = true
		f.relative = true
		f.front = LevelTuning.along(metres)
		return self

	## The flow comes up one of the road's on-ramps: its vehicles are off the
	## road, out of reach, until they pass the ramp's joining point.
	func enter_by(entry_id: String) -> FlowPart:
		f.entry = entry_id
		return self

	## The flow stands still where it is described (a van parked at a
	## roadblock, a convoy held beyond an incident) until an event's
	## .release(flow) sets it driving at its speed; without one it stays
	## parked for the whole level. The drivers behind a parked vehicle stop
	## behind it.
	func parked() -> FlowPart:
		f.parked = true
		return self

	## The flow exists only after a restart at its section (part of that
	## checkpoint's restart formation). Traffic in its way is left out.
	func restart_only() -> FlowPart:
		f.restart_only = true
		return self

	## What changes on "easy" or "brutal": b.flow("x")....on("brutal", {"gaps": [9.0]}).
	## {"shift": -2.0} moves the whole flow that many metres along the road
	## from where it stands on Standard (a gap: scaled with the jump), for a
	## flow placed by a relation (.ahead_of(), a fill); call it after the placing.
	func on(difficulty: String, changes: Dictionary) -> FlowPart:
		b._variant(f, "flow", difficulty, changes)
		return self

	## Swap between two lanes: lane_a for half a period, lane_b for the other
	## half. `stagger` delays each vehicle behind the front one.
	func weave(lane_a: int, lane_b: int, period: float, phase := 0.0, stagger := 0.0) -> FlowPart:
		return _do({"type": "weave", "lanes": [lane_a, lane_b], "period": period, "phase": phase, "stagger": stagger})

	## A rock or a wreck in its lane ahead: pull out to a neighbouring lane
	## with room (only those in `lanes` when given) and come back past it;
	## with no room, stop short of it (LevelRocks).
	func go_round(lanes := []) -> FlowPart:
		return _do({"type": "go_round", "lanes": lanes.duplicate()})

	## From `start` seconds after the section starts, the front vehicle slows
	## to `to_speed` for `hold` seconds and each one behind follows `stagger`
	## seconds later. `repeat` above 0 repeats the wave with that period.
	func brake_wave(start: float, to_speed: float, hold: float, stagger := 0.4, repeat := 0.0, from := -1.0, until := -1.0) -> FlowPart:
		return _do({"type": "brake_wave", "start": start, "to_speed": LevelTuning.along(to_speed), "hold": hold, "stagger": stagger, "repeat": repeat,
			"from": LevelTuning.along(from) if from >= 0.0 else -1.0, "until": LevelTuning.along(until) if until >= 0.0 else -1.0})

	## Drive at another speed between two distances along the road.
	func speed_zone(from: float, to: float, zone_speed: float) -> FlowPart:
		return _do({"type": "speed_zone", "from": LevelTuning.along(from), "to": LevelTuning.along(to), "speed": LevelTuning.along(zone_speed)})

	## Change lane on passing `at`; return to the old lane on passing `back_at`. With `warn`
	## (seconds): signal first, then a quick move (LevelSideways); without, the old swerve.
	func swerve(at: float, to_lane: int, back_at := -1.0, warn := -1.0) -> FlowPart: return _do(LevelSideways.swerve(at, to_lane, back_at, warn))

	## From `from` on (until `to`, when given), the selected vehicles of this
	## flow hold back so `room` metres stay free between each and the vehicle
	## ahead of it: a slot for a merging vehicle. Select with .every(n, offset):
	## .leave_slots(420, 16).every(3, 1) leaves a slot in front of vehicles 1,
	## 4, 7 and so on. Once something has merged into it, the follower keeps
	## its ordinary distance again.
	func leave_slots(from: float, room: float, to := -1.0) -> FlowPart:
		return _do({"type": "leave_slots", "from": LevelTuning.along(from), "room": room, "to": LevelTuning.along(to) if to >= 0.0 else to})

	## The flow's lane ends at taper `taper_id` (b.taper()): each vehicle
	## looks for a slot in the taper's `into` lane, lines up with it, signals
	## 1.2 s and moves over in 1.0 s. With no slot it brakes and stands before
	## the lane's end. Nobody is shoved.
	func merge(taper_id: String) -> FlowPart:
		return _do({"type": "merge", "taper": taper_id})

	## Line up with one of the road's ramps and hit it at `ramp_speed`.
	func take_ramp(ramp_id: String, ramp_speed := -1.0) -> FlowPart:
		return _do({"type": "take_ramp", "ramp": ramp_id, "speed": LevelTuning.along(ramp_speed) if ramp_speed >= 0.0 else ramp_speed})

	## The vehicle loses its driver on passing `at` and becomes a wreck. Its
	## hazard lights flash for `warn` seconds before.
	func wreck_at(at: float, warn := 1.2) -> FlowPart:
		return _do({"type": "wreck_at", "at": LevelTuning.along(at), "warn": warn})

	## A dump truck's bed tips on passing `at` (after its amber strobe) and
	## stays up as a ramp; it comes down on passing `lower`. `settings` may
	## change angle (30 deg), raise (1.5 s), drop (2.0 s), strobe (0.8 s) and
	## strobe_easy (1.2 s). See LevelDump.
	func tip(at: float, lower: float, settings := {}) -> FlowPart:
		var t := {"type": "tip", "at": LevelTuning.along(at), "lower": LevelTuning.along(lower)}
		t.merge(settings)
		return _do(t)

	## A dump truck's bed kicks at each distance in `lines`: strobe, then up
	## fast and stopping dead, which throws what stands on its pad. `settings`
	## may change angle (35 deg), raise (0.3 s), raise_brutal, hold (1.5 s),
	## drop (2.0 s), strobe (0.8 s) and strobe_easy (1.2 s). See LevelDump.
	func kick(lines: Array, settings := {}) -> FlowPart:
		var k := {"type": "kick", "lines": lines.map(func(x: Variant) -> float: return LevelTuning.along(float(x)))}
		k.merge(settings)
		if settings.has("lines_brutal"):
			k.lines_brutal = (settings.lines_brutal as Array).map(func(x: Variant) -> float: return LevelTuning.along(float(x)))
		return _do(k)

	## Drive up to a stop line and stand: the front vehicle with its bumper on
	## the line `at`, each next one behind it, braking gently from far back. With
	## `signal_id` (a "booth_lamps" hazard) the queue goes on that signal's green
	## for this lane, the front vehicle first and each next one a moment later;
	## without one it never moves again (a closed booth). `settings` may change
	## `gap` (2 m between standing vehicles), `brake` (4 m/s2), `accel` (3 m/s2),
	## `to_speed` (22 m/s after the line), `stagger` (0.2 s between starts) and
	## `commit` (8 m: on amber a vehicle further than this from the line stops).
	## A queue already standing as the section starts is a flow with .speed(0)
	## and the queue's gap, filled back from the line.
	func queue(at: float, signal_id := "", settings := {}) -> FlowPart:
		var q := {"type": "queue", "at": LevelTuning.along(at), "signal": signal_id}
		for key: String in settings:
			match key:
				"gap":
					q[key] = LevelTuning.gap(float(settings[key]))
				"to_speed", "commit":
					q[key] = LevelTuning.along(float(settings[key]))
				_:
					q[key] = settings[key]
		if not q.has("to_speed"):
			q.to_speed = LevelTuning.along(22.0)
		return _do(q)

	## Leave the road by one of its exits. Indicators blink from `signal`
	## metres before the exit's nose.
	func take_exit(exit_id: String, signal_from := 200.0) -> FlowPart:
		return _do({"type": "take_exit", "exit": exit_id, "signal": LevelTuning.along(signal_from)})

	## Lose the bend on a sharp turn: signal from `warn` s before the front reaches `at`, there slide off the road to `dir` (0: the arc's outside). See LevelSlide.
	func slide_wide(at: float, warn := 2.0, dir := 0) -> FlowPart: return _do(LevelSlide.behaviour(at, warn, dir))

	## How the vehicle leaves once its hold runs out (level rule 2): mode swerve_off ({side: out|left|right}), exit ({exit: id}), brake, tip or road_end. See LevelHold.
	func leaves(mode := "swerve_off", settings := {}) -> FlowPart: return _do(LevelHold.behaviour(mode, settings))
	## Sideways moves (behaviours/sideways.gd): signal `warn` s, then move as the front reaches `at`.
	func lane_change(at: float, to_lane: int, warn := 1.5) -> FlowPart: return _do(LevelSideways.lane_change(at, to_lane, warn))
	func cut_in(at: float, to_lane: int, warn := 1.0) -> FlowPart: return _do(LevelSideways.cut_in(at, to_lane, warn))
	func swerve_round(at: float, side: String, warn := 1.0) -> FlowPart: return _do(LevelSideways.swerve_round(at, side, warn))
	func off_map(at: float, side: String, warn := 1.5) -> FlowPart: return _do(LevelSideways.off_map(at, side, warn))

	## The behaviour just added applies only to these vehicle numbers (0 is the front one).
	func only(numbers: Array) -> FlowPart:
		if _last("only").is_empty():
			return self
		f.behaviours[-1].only = numbers.duplicate()
		return self

	## The behaviour just added applies to every n-th vehicle, starting at `offset`.
	func every(n: int, offset := 0) -> FlowPart:
		if _last("every").is_empty():
			return self
		if n < 1:
			b._err("flow '%s': every(%d) must be 1 or more" % [f.id, n])
		f.behaviours[-1].every = n
		f.behaviours[-1].offset = offset
		return self

	func _do(behaviour: Dictionary) -> FlowPart:
		f.behaviours.append(behaviour)
		return self

	func _last(method: String) -> Dictionary:
		if (f.behaviours as Array).is_empty():
			b._err("flow '%s': .%s() must follow a behaviour such as .swerve() or .wreck_at()" % [f.get("id", ""), method])
			return {}
		return f.behaviours[-1]

# ---- hazards ----------------------------------------------------------------------

## A hazard of a type from the hazard kit, for example
##   b.hazard("arm1", "barrier_arm").at(420).lanes([1, 2]).cycle(3.0, 1.2).warn(0.8)
func hazard(id: String, type: String) -> HazardPart:
	var h := {"id": id, "type": type, "at": 0.0, "lanes": [], "params": LevelTuning.along_defaults(type), "period": 0.0, "active": 0.0,
		"phase": 0.0, "warn": 0.0, "starts_on": true, "variants": {}}
	var spec: Dictionary = LevelCatalog.HAZARDS.get(type, {})
	if spec.get("timed", false):
		h.warn = LevelCatalog.WARN_FORCED_MOVE if spec.needs == "forced_move" else LevelCatalog.WARN_SIMPLE
	_add("hazards", h)
	return HazardPart.new(self, h)

## A pulse across the required route on Extreme. The designer places it
## between transfers so that the warning is visible before committing.
func extreme_beam(distance: float, lanes: Array, phase: float, height := 3.95, road := "", duration := 8.0) -> void:
	var beam := hazard("redline", "laser").at(distance).lanes(lanes).cycle(70, duration, phase)
	beam.param("height", height).param("thick", 0.4).warn(LevelCatalog.EXTREME_PACE)
	if road != "":
		beam.param("road", road)
	beam.h.extreme_only = true

## Give a slow merge its own roof budget, still shorter than Road Rage.
func extreme_hold(seconds: float) -> void:
	if seconds <= 0.0 or seconds >= LevelCatalog.HOLD_TIME.brutal * LevelCatalog.EXTREME_PACE:
		_err("Extreme holds must be positive and shorter than Road Rage in real time")
	d.extreme_hold = seconds

## A lane of the road ends: `lane` narrows from `from` to `to` and is gone
## from `to` on (until `until`, where the road widens again; left out, to the
## end of the road). Its traffic merges into lane `into` (flows given
## .merge(id); 0 when it all leaves by an exit). `mark` is how the closed lane
## is drawn: "hatch" (paint and cones), "cones", "wall" (a concrete barrier
## on the lane line) or "none" (a wall hazard closes it). A hazard of type
## lane_taper; see LevelTaper.
func taper(id: String, lane: int, from: float, to: float, into := 0, until := -1.0, mark := "hatch") -> HazardPart:
	var h := hazard(id, "lane_taper").at(from).lanes([lane])
	h.h.params = {"to": LevelTuning.along(to), "into": into, "until": LevelTuning.along(until) if until > 0.0 else 0.0, "mark": mark}
	return h

## Concrete retaining panels beside `lanes` from `from` to `to`: 8 m panels
## with 0.5 m joints, their face `offset` metres outside the outer lane edge,
## on the "left", the "right" or "both" sides. A runner wall-kicks off them
## (the player's own kick); they never kill. A hazard of type retaining_wall;
## see LevelPanels.
func panels(id: String, from: float, to: float, lanes: Array, side := "both", offset := 0.9) -> HazardPart:
	var h := hazard(id, "retaining_wall").at(from).lanes(lanes)
	h.h.params = {"to": LevelTuning.along(to), "side": side, "offset": offset}
	return h

class HazardPart extends RefCounted:
	var b: LevelBuilder
	var h: Dictionary
	func _init(p_b: LevelBuilder, p_h: Dictionary) -> void:
		b = p_b
		h = p_h

	func at(distance: float) -> HazardPart:
		h.at = LevelTuning.along(distance)
		return self

	func lanes(list: Array) -> HazardPart:
		h.lanes = list.duplicate()
		return self

	func all_lanes() -> HazardPart:
		h.lanes = range(1, int(b.d.road.lanes) + 1)
		return self

	## One of the type's own settings (see the hazard kit), for example .param("clearance", 4.2).
	func param(name: String, value: Variant) -> HazardPart:
		h.params[name] = LevelTuning.along(float(value)) if LevelTuning.is_along(String(h.type), name) else value
		return self

	## A timed hazard's cycle: every `period` seconds it can kill or throw for
	## `active` seconds, the first time `phase` seconds after the level starts.
	func cycle(period: float, active: float, phase := 0.0) -> HazardPart:
		h.period = period
		h.active = active
		h.phase = phase
		return self

	## Seconds of warning (light, sound, shadow) before each active time. At least 0.6.
	func warn(seconds: float) -> HazardPart:
		h.warn = seconds
		return self

	## The hazard waits for an event's hazard action to switch it on or fire it.
	func starts_off() -> HazardPart:
		h.starts_on = false
		return self

	## What changes on "easy" or "brutal": .on("easy", {"period": 3.6, "active": 1.0}).
	## Without it a timed hazard runs 20 % slower on Easy and 15 % faster on Brutal.
	func on(difficulty: String, changes: Dictionary) -> HazardPart:
		b._variant(h, "hazard", difficulty, changes)
		return self

# ---- events ---------------------------------------------------------------------------

## Something that happens once when its trigger fires:
##   b.event("spill").when_player_passes(350).wreck("slow", 3).narrate("spill")
func event(id: String) -> EventPart:
	var e := {"id": id, "section": _section, "trigger": {}, "actions": [], "once": true}
	if _section == "":
		_err("event '%s' comes before any section: call b.section(id).at(distance) first" % id)
	_add("events", e)
	return EventPart.new(self, e)

class EventPart extends RefCounted:
	var b: LevelBuilder
	var e: Dictionary
	func _init(p_b: LevelBuilder, p_e: Dictionary) -> void:
		b = p_b
		e = p_e

	## The runner passes a distance. With `lane` above 0, only when they are
	## in that lane at that moment.
	func when_player_passes(distance: float, lane := 0) -> EventPart:
		var trigger := {"type": "player_passes", "at": LevelTuning.along(distance)}
		if lane > 0:
			trigger.lane = lane
		return _when(trigger)

	## The moment the level starts (the first movement input).
	func at_start() -> EventPart:
		return _when({"type": "time", "t": 0.0})

	## The runner crosses the finish.
	func at_finish() -> EventPart:
		return _when({"type": "finish"})

	## Seconds after the event's section starts (on the level's traffic clock).
	func at_time(seconds: float) -> EventPart:
		return _when({"type": "time", "t": seconds})

	## A vehicle of `flow_id` enters the stretch between two distances.
	func when_vehicle_enters(flow_id: String, from: float, to: float) -> EventPart:
		return _when({"type": "vehicle_enters", "flow": flow_id, "from": LevelTuning.along(from), "to": LevelTuning.along(to)})

	## Fires every time its trigger does, not only the first.
	func repeats() -> EventPart:
		e.once = false
		return self

	## Start a flow that was declared with .on_event().
	func spawn(flow_id: String) -> EventPart:
		return _do({"type": "spawn", "flow": flow_id})

	## Set a flow that was declared with .parked() driving.
	func release(flow_id: String) -> EventPart:
		return _do({"type": "release", "flow": flow_id})

	## Wreck vehicle number `index` of a flow; leave it out to wreck the whole flow.
	func wreck(flow_id: String, index := -1, warn := 1.2) -> EventPart:
		return _do({"type": "wreck", "flow": flow_id, "index": index, "warn": warn})

	## Wreck the nearest vehicle of a flow whose rear is at least `ahead`
	## metres ahead of the runner when the event fires, after `warn` seconds
	## of hazard lights: a crash the runner watches coming. The drivers behind
	## it stop short of it and stay stopped.
	func wreck_ahead(flow_id: String, ahead: float, warn := 2.0) -> EventPart:
		return _do({"type": "wreck", "flow": flow_id, "index": -1, "ahead": LevelTuning.along(ahead), "warn": warn, "stop": true})

	func collapse(target_id: String) -> EventPart:
		return _do({"type": "collapse", "target": target_id})

	func open(target_id: String) -> EventPart:
		return _do({"type": "open", "target": target_id})

	## Switch a hazard "on" or "off", or "fire" it once.
	func hazard(target_id: String, set_to: String) -> EventPart:
		return _do({"type": "hazard", "target": target_id, "set": set_to})

	## The narrator says one of the level's lines (declare it with b.say()).
	func narrate(line_id: String) -> EventPart:
		return _do({"type": "narrate", "line": line_id})

	func music(cue: String) -> EventPart:
		return _do({"type": "music", "cue": cue})

	func camera(cue: String, target_id := "", seconds := 1.5) -> EventPart:
		return _do({"type": "camera", "cue": cue, "target": target_id, "seconds": seconds})

	## A board (see b.board()) shows a text.
	func show_text(sign_id: String, text: String) -> EventPart:
		return _do({"type": "sign", "target": sign_id, "text": text})

	## Raise the road's lift bridge (b.road().lift(id, ...)).
	func raise(lift_id: String) -> EventPart:
		return _do({"type": "lift", "target": lift_id})

	## Every flow drives `add` m/s faster from now on (slower when negative),
	## the change spread over `over` seconds: a surge down the whole road.
	func surge(add: float, over := 3.0) -> EventPart:
		return _do({"type": "speed", "add": LevelTuning.along(add), "over": maxf(over, 0.0)})

	func _when(trigger: Dictionary) -> EventPart:
		if not (e.trigger as Dictionary).is_empty():
			b._err("event '%s' already has a trigger" % e.id)
		e.trigger = trigger
		return self

	func _do(action: Dictionary) -> EventPart:
		e.actions.append(action)
		return self

# ---- coins, pickups, props, zones ---------------------------------------------------------

## One coin fixed in the world. `lane` may be fractional (1.5 is between
## lanes 1 and 2); `height` is above the road surface (a van roof is 3.2 m, a
## standing runner's reach about 5).
func coin(id: String, at: float, lane: float, height: float) -> LevelBuilder:
	_add("coins", {"id": id, "at": LevelTuning.along(at), "side": _side(lane), "height": height})
	return self

## One coin that rides with vehicle `number` of a flow: `ahead` metres in
## front of that vehicle's front bumper (negative is over or behind it) and
## `height` above the road. Coins over the gap between two vehicles of a
## convoy are written this way.
func coin_on(id: String, flow_id: String, number: int, ahead: float, height: float) -> LevelBuilder:
	_add("coins", {"id": id, "flow": flow_id, "index": number, "ahead": ahead, "side": 0.0, "height": height})
	return self

## `count` riding coins in an arc from `ahead_from` to `ahead_to`, rising `peak` metres in the middle.
func coin_arc_on(id: String, flow_id: String, number: int, ahead_from: float, ahead_to: float, count: int, height: float, peak := 0.0) -> LevelBuilder:
	for i in maxi(count, 1):
		var t := 0.5 if count <= 1 else float(i) / float(count - 1)
		coin_on("%s.%d" % [id, i], flow_id, number, lerpf(ahead_from, ahead_to, t), height + peak * 4.0 * t * (1.0 - t))
	return self

## `count` coins in a row; their ids are id.0, id.1 and so on.
func coin_line(id: String, from: float, to: float, lane: float, count: int, height: float) -> LevelBuilder:
	return coin_arc(id, from, to, lane, count, height, 0.0)

## A row of coins that rises `peak` metres in the middle, the shape of a jump.
func coin_arc(id: String, from: float, to: float, lane: float, count: int, height: float, peak: float) -> LevelBuilder:
	if count < 1 or to < from:
		_err("coins '%s': need a count of 1 or more and from before to" % id)
		return self
	for i in count:
		var t := 0.5 if count == 1 else float(i) / float(count - 1)
		coin("%s.%d" % [id, i], lerpf(from, to, t), lane, height + peak * 4.0 * t * (1.0 - t))
	return self

func pickup(id: String, kind: String, at: float, lane: float, height: float) -> LevelBuilder:
	_add("pickups", {"id": id, "kind": kind, "at": LevelTuning.along(at), "side": _side(lane), "height": height})
	return self

## A box in the world: type "platform" is safe to stand on, "deadly_box" ends
## the attempt. `side` is metres right of the driving line, `height` is its
## underside above the road, `size` is width, height, length.
func prop(id: String, type: String, at: float, side: float, height: float, size: Vector3) -> LevelBuilder:
	_add("props", {"id": id, "type": type, "at": LevelTuning.along(at), "side": side, "height": height, "size": [size.x, size.y, size.z], "text": ""})
	return self

## An overhead board across the road at `at` showing `text` (out of reach,
## decorative). An event's .show_text(id, text) changes what it shows. With
## `over` (an upper road's or terrace's id) it hangs over that road instead.
func board(id: String, at: float, text := "", over := "", go_lanes: Array = []) -> LevelBuilder:
	var side := 0.0
	# Leave room above a carrier deck for a double jump on the canyon roads.
	var height := 12.0 if int(d.world) == 2 else 6.2
	var width := float(d.road.lanes) * LevelCatalog.LANE_WIDTH
	for u: Dictionary in d.road.get("upper", []):
		if String(u.id) != over:
			continue
		# Its lanes are numbered on from the roads inside it (LevelDef.offset_in).
		var near := 0
		var far := int(d.road.lanes) + 1
		for o: Dictionary in d.road.upper:
			if String(o.id) == over:
				break
			if String(o.side) == "left":
				near -= int(o.lanes)
			else:
				far += int(o.lanes)
		var first := float(near - int(u.lanes) + 1) if String(u.side) == "left" else float(far)
		side = (_side(first) + _side(first + float(u.lanes) - 1.0)) * 0.5
		height += LevelUpper._knot_height(u.heights, LevelTuning.along(at))
		width = float(u.lanes) * LevelCatalog.LANE_WIDTH
	var p := {"id": id, "type": "sign", "at": LevelTuning.along(at), "side": side, "height": height, "size": [width, 1.2, 0.3], "text": text}
	if not go_lanes.is_empty():
		p.lanes = go_lanes.duplicate()
	_add("props", p)
	return self

## A stretch where waiting is part of the level: Flow does not drop inside it.
func wait_zone(id: String, from: float, to: float) -> LevelBuilder:
	_add("wait_zones", {"id": id, "from": LevelTuning.along(from), "to": LevelTuning.along(to)})
	return self

# ---- intent: lines, moments, narrator -----------------------------------------------------------

## An intended route, drawn on the map and checked by the validator:
##   b.line("safe", "safe").step(40, 1, "start van").step(160, 0, "drop to the flatbeds")
## kind is "safe" or "fast".
func line(id: String, kind: String) -> LinePart:
	var l := {"id": id, "kind": kind, "needs": "", "steps": []}
	_add("lines", l)
	return LinePart.new(self, l)

class LinePart extends RefCounted:
	var b: LevelBuilder
	var l: Dictionary
	func _init(p_b: LevelBuilder, p_l: Dictionary) -> void:
		b = p_b
		l = p_l

	## What the line asks of the player beyond base movement: "Flow 2", "Air Dash".
	func needs(text: String) -> LinePart:
		l.needs = text
		return self

	## A beginner's line: the validator plays it with single jumps only, no
	## slide, at base speed, staying in the lanes its steps name, and it must
	## reach two stars on Easy and Standard.
	func single_jumps() -> LinePart:
		l.single = true
		return self

	## The line is in `lane` from distance `at` on.
	func step(at: float, lane: int, note := "") -> LinePart:
		l.steps.append({"at": LevelTuning.along(at), "lane": lane, "note": note})
		return self

## A place the level is built around (a hard jump, a timing window, the
## payoff), marked on the map. kind is a short word such as "jump", "timing",
## "teach" or "payoff".
func moment(id: String, at: float, kind: String, note: String) -> LevelBuilder:
	_add("moments", {"id": id, "at": LevelTuning.along(at), "kind": kind, "note": note})
	return self

## A narrator line. speaker is "spectator" or "dispatch". The line with id
## "intro" is said at the level start and "finish" at the finish; events say
## the others.
func say(id: String, speaker: String, text: String) -> LevelBuilder:
	_add("narration", {"id": id, "speaker": speaker, "text": text})
	return self

# ---- result -------------------------------------------------------------------------------

## The finished definition. `problems` on it lists everything wrong with what
## the script asked for (builder messages first, then the data checks); a
## level with problems is not loaded by the game.
func build() -> LevelDef:
	_default_section_times()
	d.tuning = LevelTuning.now().duplicate()
	var def := LevelDef.from_data(d, source)
	var all: Array[String] = errors.duplicate()
	for m in def.check():
		# Point a data problem at the script line that declared the thing it is about.
		var where := ""
		var longest := 0
		for key: String in _lines:
			if m.begins_with(key) and key.length() > longest:
				longest = key.length()
				where = _lines[key]
		all.append(where + m)
	def.set_meta("problems", all)
	return def

## Runs a level script file and returns its definition (never null; problems
## are on the result, see build()).
static func from_script(path: String) -> LevelDef:
	var b := LevelBuilder.new()
	b.source = path
	var script: Variant = load(path) if ResourceLoader.exists(path) else null
	if script == null or not (script is GDScript) or not (script as GDScript).can_instantiate():
		b.errors.append("%s: not a level script that can be loaded" % path)
		return b.build()
	var inst: Object = (script as GDScript).new()
	if not inst.has_method("define"):
		b.errors.append("%s: a level script needs func define(b: LevelBuilder) -> void" % path)
		return b.build()
	inst.call("define", b)
	return b.build()

static func problems(def: LevelDef) -> Array[String]:
	var out: Array[String] = []
	if def.has_meta("problems"):
		out.assign(def.get_meta("problems"))
	else:
		out = def.check()
	return out

# ---- internals ----------------------------------------------------------------------------

## A section without .time() gets the moment a steady three-star run reaches it.
func _default_section_times() -> void:
	if d.sections.is_empty():
		return
	var start := float(d.sections[0].at)
	var span := float(d.finish.at) - start
	for s: Dictionary in d.sections:
		if float(s.time) < 0.0:
			s.time = float(d.stars.fast) * (float(s.at) - start) / span if span > 0.0 else 0.0

func _current_section(method: String) -> Dictionary:
	if d.sections.is_empty():
		_err("%s() comes before any section: call b.section(id).at(distance) first" % method)
		return {}
	return d.sections[-1]

func _add(list: String, entry: Dictionary) -> void:
	var id := String(entry.id)
	var what: String = LevelDef.ID_LISTS[list]
	if not _is_id(id, true):
		_err("%s id '%s' must be lower-case letters, digits, dashes, dots or underscores" % [what, id])
	for e: Dictionary in d[list]:
		if String(e.id) == id:
			_err("%s id '%s' is already used; this one is left out" % [what, id])
			return
	_lines["%s '%s'" % [what, id]] = _where()
	d[list].append(entry)

func _road_item(list: String, entry: Dictionary) -> void:
	if not _is_id(String(entry.id), true):
		_err("road %s id '%s' must be lower-case letters, digits, dashes, dots or underscores" % [LevelDef.ROAD_LISTS[list], entry.id])
	_lines["%s '%s'" % [LevelDef.ROAD_LISTS[list], entry.id]] = _where()
	d.road[list].append(entry)

func _variant(entry: Dictionary, what: String, difficulty: String, changes: Dictionary) -> void:
	if difficulty == "standard" or difficulty not in LevelCatalog.DIFFICULTIES:
		_err("%s '%s': .on() takes \"easy\", \"brutal\" or \"extreme\", not '%s'" % [what, entry.id, difficulty])
		return
	# "shift" (a flow): the whole flow that many metres further up the road than it stands
	# on Standard, as a gap (scaled with the jump). Call .on() after the flow is placed.
	var shift := 0.0
	if what == "flow" and changes.has("shift"):
		changes = changes.duplicate()
		shift = LevelTuning.gap(float(changes.shift))
		changes.erase("shift")
		if changes.has("front"):
			_err("%s '%s': .on() takes \"shift\" or \"front\", not both" % [what, entry.id])
	entry.variants[difficulty] = LevelTuning.variant(changes, String(entry.get("type", "")))
	if shift != 0.0:
		entry.variants[difficulty].front = float(entry.front) + shift

func _side(lane: float) -> float:
	return LevelDef.offset_in(d.road, lane)

static func _is_id(id: String, loose := false) -> bool:
	if id == "":
		return false
	for c in id:
		var ok := (c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c == "-"
		if loose:
			ok = ok or c == "." or c == "_"
		if not ok:
			return false
	return true

## Records a problem with the level script's file and line.
func _err(message: String) -> void:
	errors.append(_where() + LevelDef.tidy(message))

## "file.gd:12: " for the level script line being run, or "" outside one.
func _where() -> String:
	for frame: Dictionary in get_stack():
		var src := String(frame.source)
		if not src.contains("/src/level/"):
			return "%s:%d: " % [src.get_file(), int(frame.line)]
	return ""
