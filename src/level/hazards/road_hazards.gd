## Road hazards that shove traffic: the one place the level
## system's shared files call for them, one line each. It hands each call to
## the type's own plan file:
##   bulldozer    LevelBulldozer (hazards/bulldozer_plan.gd; the game's node is hazards/bulldozer.gd)
##   barrels      LevelBarrels (hazards/barrels_plan.gd; the game's node is hazards/barrels.gd);
##                with .param("roof", ...) a drum on a roof: LevelRoofDrum (hazards/roof_drum_plan.gd)
##   cluster_ram  LevelRam (hazards/ram_plan.gd; the game's node is hazards/cluster_ram.gd)
## A level without these types pays one dictionary look-up per call.
##
## The hooks (file: where):
##   LevelPlan.make           prepare()      the difficulty's warning, the active time
##   LevelDef._check_hazards  check()        the data
##   LevelSim.step            step()         a shove moves a vehicle (before its driver)
##   LevelSim.step            cap()          drivers stop for what is coming (after the other caps)
##   LevelSim.step            after()        barrels meet vehicles (after every vehicle moved and LevelFire's step)
##   LevelTrace._grab         snap(), frame() what a trace keeps
##   LevelRoutes.search       flight_hit()   landings on a shoved roof, flights through a hazard
##   LevelValidator._traffic  findings()
##   LevelRun._sync_bodies    run_body()     a shoved body is the hazard's, not the traffic's
##   BotWorld.refresh         bot_cars()     the hazards as obstacles to fly round
##   BotWorld._add_car        bot_read()     a roof that moves sideways soon
##   MapStrip                 draw_marks()
class_name LevelRoadHazards
extends RefCounted

const TYPES := ["bulldozer", "barrels", "cluster_ram"]

## The plan's hazards of `type` (kept on the plan).
static func of(plan: LevelPlan, type: String) -> Array:
	if plan == null:
		return []
	if not plan.has_meta("road_hazards"):
		var by := {}
		for h: Dictionary in plan.hazards:
			if TYPES.has(String(h.type)):
				if not by.has(String(h.type)):
					by[String(h.type)] = []
				(by[String(h.type)] as Array).append(h)
		plan.set_meta("road_hazards", by)
	return (plan.get_meta("road_hazards") as Dictionary).get(type, [])

static func any(plan: LevelPlan) -> bool:
	if plan == null:
		return false
	of(plan, "")
	return not (plan.get_meta("road_hazards") as Dictionary).is_empty()

# ---- data and plan ------------------------------------------------------------------------------

static func prepare(orig: Dictionary, hz: Dictionary, difficulty: String) -> Dictionary:
	match String(hz.type):
		"bulldozer":
			return LevelBulldozer.prepare(orig, hz, difficulty)
		"barrels":
			return LevelBarrels.prepare(orig, hz, difficulty)
		"cluster_ram":
			return LevelRam.prepare(orig, hz, difficulty)
	return hz

static func check(def: LevelDef, h: Dictionary, out: Array[String]) -> void:
	match String(h.type):
		"bulldozer":
			LevelBulldozer.check(def, h, out)
		"barrels":
			LevelBarrels.check(def, h, out)
		"cluster_ram":
			LevelRam.check(def, h, out)

static func step(sim: LevelSim, v: Dictionary, _dt: float) -> bool:
	if not any(sim.plan):
		return false
	var rams := of(sim.plan, "cluster_ram")
	if not rams.is_empty() and LevelRam.step(sim, v, rams):
		return true
	var dozers := of(sim.plan, "bulldozer")
	return not dozers.is_empty() and LevelBulldozer.step(sim, v, dozers)

static func cap(sim: LevelSim, i: int, cruise: float) -> float:
	if not any(sim.plan):
		return cruise
	var dozers := of(sim.plan, "bulldozer")
	if not dozers.is_empty():
		cruise = LevelBulldozer.cap(sim, i, cruise, dozers)
	var rams := of(sim.plan, "cluster_ram")
	return LevelRam.cap(sim, i, cruise, rams) if not rams.is_empty() else cruise

static func after(sim: LevelSim) -> void:
	if not any(sim.plan):
		return
	var list := of(sim.plan, "barrels")
	if not list.is_empty():
		LevelBarrels.after(sim, list)

# ---- traces and routes ----------------------------------------------------------------------------

static func snap(v: Dictionary, s: Dictionary) -> void:
	if v.has(LevelBulldozer.KEY) or v.has(LevelBulldozer.NEXT):
		LevelBulldozer.snap(v, s)
	if v.has(LevelRam.KEY):
		LevelRam.snap(v, s)
	if v.has(LevelRoofDrum.KEY):
		LevelRoofDrum.snap(v, s)

static func frame(sim: LevelSim, f: Dictionary) -> void:
	if not any(sim.plan):
		return
	var dz := LevelBulldozer.dozers(sim, of(sim.plan, "bulldozer"))
	if not dz.is_empty():
		f.dozers = dz
	var bz := LevelBarrels.frame_list(sim, of(sim.plan, "barrels"))
	if not bz.is_empty():
		f.barrels = bz
	var rams := LevelRam.frame_list(sim, of(sim.plan, "cluster_ram"))
	if not rams.is_empty():
		f.rams = rams

static func flight_hit(plan: LevelPlan, frame_: Dictionary, a: Dictionary, b: Dictionary, w: Dictionary) -> bool:
	if not any(plan):
		return false
	return LevelBulldozer.flight_hit(plan, frame_, a, b, w) or LevelBarrels.flight_hit(frame_, a, b, w) or LevelRam.flight_hit(frame_, a, b, w) \
		or LevelRoofDrum.flight_hit(frame_, b, w)

static func findings(plan: LevelPlan, traces: Array) -> Array:
	if not any(plan):
		return []
	return LevelBulldozer.findings(plan, traces, of(plan, "bulldozer")) + LevelBarrels.findings(plan, traces, of(plan, "barrels")) \
		+ LevelRam.findings(plan, traces, of(plan, "cluster_ram"))

# ---- the game ----------------------------------------------------------------------------------

## True while a shove holds the plan vehicle: the level run gives its body no
## orders and makes no new body for it (the hazard's node poses it).
static func run_body(_run: LevelRun, v: Dictionary, _body: Vehicle) -> bool:
	if v.has(LevelRam.KEY) and not (v[LevelRam.KEY] as Dictionary).has("done"):
		return true
	return v.has(LevelBulldozer.KEY) and not (v[LevelBulldozer.KEY] as Dictionary).has("done")

# ---- the bot ------------------------------------------------------------------------------------

static func bot_read(car: Dictionary, pv: Dictionary, clock: float) -> void:
	if pv.has(LevelBulldozer.KEY) or pv.has(LevelBulldozer.NEXT):
		LevelBulldozer.bot_read(car, pv, clock)
	if pv.has(LevelRam.KEY):
		LevelRam.bot_read(car, pv, clock)

## The hazards' bodies as things to fly round, never to land on: entries
## like BotWorld.cars (leaving, so no landing aims at them).
static func bot_cars(world: BotWorld) -> void:
	if world.run.hazards == null or not any(world.run.plan):
		return
	for hz: Variant in world.run.hazards.get("list"):
		var node := hz as Hazard
		if node != null and node.has_method("bot_cars"):
			for c: Dictionary in node.call("bot_cars", world):
				world.cars.append(c)
				world.by_id[String(c.id)] = c

# ---- the map ------------------------------------------------------------------------------------

static func draw_marks(strip: MapStrip, s0: float, s1: float, road_top: float) -> void:
	if not any(strip.plan):
		return
	LevelBulldozer.draw_marks(strip, s0, s1, road_top, of(strip.plan, "bulldozer"))
	LevelBarrels.draw_marks(strip, s0, s1, road_top, of(strip.plan, "barrels"))
	LevelRam.draw_marks(strip, s0, s1, road_top, of(strip.plan, "cluster_ram"))
