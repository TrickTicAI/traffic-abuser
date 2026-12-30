## The hold read from the roof (level rule 2 "Nothing lasts"):
## while the runner stands on a holdable vehicle in a level with the hold
## (LevelHold), the deck under their feet counts the hold down, in first
## person, at speed, without text. The hazard lights and the lit strip that
## LevelHold gives the body at the signal are on its sides and rear, which a
## runner on its roof cannot see; this is on the walking surface, ahead of the
## feet, in the lower part of the view when looking ahead.
##
## On the deck (Deck, a child "HoldCue" of the carrying body), on the top the
## runner stands on:
##   front bar  lamps across the top's front edge;
##   rails      lamps along both side edges: the stretch from the feet to the
##              front edge is the fuse. Lit from the feet up to share × that
##              stretch: the light drains from the front edge back toward the
##              runner as the hold runs out (lamps behind the feet stay lit).
## The deck stays clear until AMBER_FROM seconds remain,
## turning to AMBER by AMBER_FULL s left; in the signal (LEAVE_SIGNAL s, the
## horn sounds) everything flashes RED (FLASH s a beat), the fuse counting the
## signal down.
##
## On the HUD (Ring, "Hud_hold" on the level's HUD): a small ring beside the
## speed block (left of the middle of the view, on the hands' line, where no
## other slot is: ring_rect()), that empties with the same share in the same
## colour and flashes in the signal. It follows the HUD's frame and UI scale,
## yields to a hand that rises over it like the speed block, and shows only
## while the game's speed block shows (a HUD that hides that row hides it).
##
## One number drives both: reading(), from the plan vehicle's roof time
## (LevelHold.ROOF), its order (LevelHold.ORDER) and the plan clock, which
## LevelHold already keeps. No clock of its own: a restart (a fresh formation,
## no roof time) reads the same, and the hold time is the difficulty's
## (LevelHold.hold_time). LevelHold.run_step calls follow() every plan step.
##
## The game's beacon (Feel's HazardBeacon, the blinking amber bar 0.9 m above
## a warned vehicle's roof) is in the rider's face on the roof they stand on:
## half the frames of the signal it covers the lower view and the deck. While
## this cue is on a body, that body's beacon bar is see-through (its light and
## beep go on); it is back when the cue goes (the runner left the roof).
##
## Which body: the one the runner stands on (Player.ground, its plan vehicle
## holdable or already signalling); in the air the last one keeps its cue
## until they land elsewhere. Nothing shows in a level without the hold.
class_name LevelHoldCue
extends RefCounted

const COOL := Color(0.25, 0.95, 1.0)          # HudLayout.NEON
const AMBER := Color(1.0, 0.6, 0.05)          # LevelRun._hazard_lights
const RED := Color(1.0, 0.1, 0.12)
const DIM := Color(0.12, 0.14, 0.18)
## Seconds of hold left where the cool light starts turning amber, and where it is amber.
const AMBER_FROM := 2.0
const AMBER_FULL := 1.0
## Seconds of one flash in the signal (lit for the first half), on the plan clock.
const FLASH := 0.4
## The run's metas: the carrier's plan id, and a weakref to its deck.
const CARRIER := "hold_cue_carrier"
const DECK := "hold_cue_deck"
const DECK_NAME := "HoldCue"
const RING_NAME := "Hud_hold"
## The ring: reference pixels across, and the least it may shrink to where the view is narrow.
const RING := 36.0
const RING_MIN := 20.0

## What the cue shows for a roof with `roof` s of standing, a hold of `hold` s
## and the plan vehicle's order ({} before the signal), at plan time `now`:
## {phase: "hold"|"signal", share (1 full .. 0 empty), left (s), colour, lit (false: a flash's dark beat)}.
static func reading(roof: float, hold: float, order: Dictionary, now: float) -> Dictionary:
	if order.is_empty():
		var left := maxf(hold - roof, 0.0)
		var k := clampf((AMBER_FROM - left) / (AMBER_FROM - AMBER_FULL), 0.0, 1.0)
		var colour := COOL if k <= 0.0 else (AMBER if k >= 1.0 else COOL.lerp(AMBER, k))
		return {"phase": "hold", "share": clampf(left / maxf(hold, 0.001), 0.0, 1.0), "left": left, "colour": colour, "lit": true}
	var sig := maxf(float(order.t) - now, 0.0)
	var beat := fposmod(now - float(order.warn_t) + 0.01, FLASH) < FLASH * 0.5
	return {"phase": "signal", "share": clampf(sig / LevelCatalog.LEAVE_SIGNAL, 0.0, 1.0), "left": sig, "colour": RED, "lit": beat}

## The reading for plan vehicle `v` of the running level.
static func reading_of(run: LevelRun, v: Dictionary) -> Dictionary:
	return reading(float(v.get(LevelHold.ROOF, 0.0)), LevelHold.hold_time(run.plan), v.get(LevelHold.ORDER, {}), run.sim.time)

## LevelHold.run_step, every plan step: the cue on the body that carries the
## runner and the ring on the HUD, or neither.
static func follow(run: LevelRun, player: Player) -> void:
	var id := _carrier(run, player)
	var v := run.sim.find(id) if id != "" else {}
	var body: Vehicle = run.body_of(id) if not v.is_empty() else null
	var deck := _deck(run)
	if deck != null and (body == null or deck.get_parent() != body):
		deck.queue_free()
		deck = null
	if body == null:
		run.remove_meta(CARRIER)
		run.remove_meta(DECK)
		_show_ring(run, {})
		return
	run.set_meta(CARRIER, id)
	if deck == null:
		deck = Deck.new()
		deck.name = DECK_NAME
		deck.setup(body, player)
		body.add_child(deck)
		run.set_meta(DECK, weakref(deck))
	var rd := reading_of(run, v)
	deck.show_reading(rd)
	_show_ring(run, rd)

## The plan id of the vehicle whose roof the cue is on ("" for none).
static func _carrier(run: LevelRun, player: Player) -> String:
	if run.sim == null or player == null or not is_instance_valid(player) or not player.alive or not LevelHold.active(run.plan):
		return ""
	var id := String(run.get_meta(CARRIER, ""))
	if player.on_ground:
		id = String((player.ground as Node).get_meta("plan_id", "")) if player.ground is Vehicle else ""
	if id == "":
		return ""
	var v := run.sim.find(id)
	if v.is_empty() or not (LevelHold.holdable(v) or v.has(LevelHold.ORDER)):
		return ""
	return id

static func _deck(run: LevelRun) -> Deck:
	var w: Variant = run.get_meta(DECK) if run.has_meta(DECK) else null
	if not (w is WeakRef):
		return null
	var d: Variant = (w as WeakRef).get_ref()
	return d as Deck if d != null and is_instance_valid(d) else null

## The cue on a body now (null for none; tests read it).
static func deck_of(body: Vehicle) -> Deck:
	return body.get_node_or_null(DECK_NAME) as Deck if body != null else null

## The level HUD's ring (made the first time).
static func ring_of(run: LevelRun) -> Ring:
	if run.hud == null:
		return null
	var ring := run.hud.get_node_or_null(RING_NAME) as Ring
	if ring == null:
		ring = Ring.new()
		run.hud.add_child(ring)
	return ring

static func _show_ring(run: LevelRun, rd: Dictionary) -> void:
	if rd.is_empty() and (run.hud == null or run.hud.get_node_or_null(RING_NAME) == null):
		return
	var ring := ring_of(run)
	if ring != null:
		ring.reading = rd
		ring.queue_redraw()

## Where the ring goes in HudLayout's frame `f`: beside the speed block, on
## its bottom line, between its slot and the middle of the view's clearance;
## smaller where that room is short, Rect2() where it is shorter than RING_MIN.
static func ring_rect(f: Dictionary) -> Rect2:
	var r := float(f.r)
	var sp: Rect2 = f.speed
	var centre: Rect2 = f.centre
	var x := sp.end.x + float(f.gap)
	var d := minf(RING * r, centre.position.x - HudLayout.CUE_CLEAR * r - x)
	if d < RING_MIN * r:
		return Rect2()
	return Rect2(Vector2(x, sp.end.y - d), Vector2(d, d))

# ---- on the roof ---------------------------------------------------------------------------------

class Deck extends Node3D:
	var body: Vehicle
	var reading := {}
	var top := -1                         # index into body.hull.tops of the top the lamps are on
	var feet := Vector3.ZERO              # the runner's feet in the body's frame
	var front: Array[MeshInstance3D] = []
	var rails: Array[MeshInstance3D] = []
	var lit_mat: StandardMaterial3D
	var dim_mat: StandardMaterial3D
	var _player: WeakRef

	func setup(p_body: Vehicle, player: Player) -> void:
		body = p_body
		_player = weakref(player)
		lit_mat = _mat(LevelHoldCue.COOL, 5.0)
		dim_mat = _mat(LevelHoldCue.DIM, 0.4)

	static func _mat(c: Color, energy: float) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = energy
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		return m

	## The plan step's reading: colours, the flash beat and the fuse.
	func show_reading(rd: Dictionary) -> void:
		reading = rd
		visible = rd.phase == "signal" or float(rd.left) <= AMBER_FROM
		var c: Color = rd.colour
		lit_mat.albedo_color = c
		lit_mat.emission = c
		_follow()

	## Lamps lit now (for tests): {front, rails, rails_ahead, rails_ahead_lit}.
	func counts() -> Dictionary:
		var out := {"front": 0, "rails": 0, "rails_ahead": 0, "rails_ahead_lit": 0}
		for l in front:
			out.front += int(l.visible and l.material_override == lit_mat)
		for l in rails:
			var lit := l.visible and l.material_override == lit_mat
			out.rails += int(lit)
			if l.position.z < feet.z:
				out.rails_ahead += 1
				out.rails_ahead_lit += int(lit)
		return out

	## Every lamp's place in the world (tests project them through the camera).
	func lamps() -> Array[MeshInstance3D]:
		var out: Array[MeshInstance3D] = []
		out.append_array(front)
		out.append_array(rails)
		return out

	func _process(_dt: float) -> void:
		if not reading.is_empty():
			_follow()
		_beacon(1.0)

	func _exit_tree() -> void:
		_beacon(0.0)

	## The beacon bar over this roof: see-through (1) while the cue is on it, else as it was (0).
	func _beacon(transparency: float) -> void:
		var beacon := body.get_node_or_null("HazardBeacon") if body != null and is_instance_valid(body) else null
		if beacon == null:
			return
		for n: Node in beacon.get_children():
			if n is GeometryInstance3D:
				(n as GeometryInstance3D).transparency = transparency

	## Read the feet, rebuild on another top, light the lamps.
	func _follow() -> void:
		if body == null or not is_instance_valid(body) or body.hull.tops.is_empty():
			return
		var p: Variant = _player.get_ref() if _player != null else null
		if p != null and is_instance_valid(p):
			feet = body.to_local((p as Node3D).global_position)
		var t := _top_at(feet)
		if t != top:
			_build(t)
		var tp: Dictionary = body.hull.tops[top]
		var on := bool(reading.get("lit", true))
		var share := float(reading.get("share", 1.0))
		for l in front:
			l.material_override = lit_mat if on else dim_mat
		# The fuse: from the feet (z = feet.z) to the front edge (z0) the rails
		# are lit for share of that stretch, nearest the feet first.
		var reach := feet.z - (feet.z - float(tp.z0)) * share
		for l in rails:
			var lit := on and (l.position.z >= feet.z or l.position.z >= reach - 0.01)
			l.material_override = lit_mat if lit else dim_mat

	func _top_at(at: Vector3) -> int:
		var tops := body.hull.tops
		var best := 0 if top < 0 else top
		var best_y := -INF
		for i in tops.size():
			var tp: Dictionary = tops[i]
			if at.x >= float(tp.x0) - 0.3 and at.x <= float(tp.x1) + 0.3 and at.z >= float(tp.z0) - 0.3 and at.z <= float(tp.z1) + 0.3:
				var y := _y(tp, clampf(at.z, float(tp.z0), float(tp.z1)))
				if absf(y - at.y) < absf(best_y - at.y):
					best = i
					best_y = y
		return best

	static func _y(tp: Dictionary, z: float) -> float:
		var k := clampf((z - float(tp.z0)) / maxf(float(tp.z1) - float(tp.z0), 0.001), 0.0, 1.0)
		return lerpf(float(tp.y0), float(tp.y1), k) + 0.07

	func _build(t: int) -> void:
		for l in lamps():
			l.queue_free()
		front.clear()
		rails.clear()
		top = t
		var tp: Dictionary = body.hull.tops[t]
		var x0 := float(tp.x0)
		var x1 := float(tp.x1)
		var z0 := float(tp.z0)
		var z1 := float(tp.z1)
		var n_front := maxi(roundi((x1 - x0) / 0.42), 3)
		for i in n_front:
			var x := lerpf(x0 + 0.12, x1 - 0.12, (float(i) + 0.5) / float(n_front))
			front.append(_lamp(Vector3(x, _y(tp, z0 + 0.12), z0 + 0.12), Vector3(0.3, 0.12, 0.18)))
		var n_rail := maxi(roundi((z1 - z0 - 0.4) / 0.8), 2)
		for side: float in [x0 + 0.1, x1 - 0.1]:
			for i in n_rail:
				var z := lerpf(z0 + 0.45, z1 - 0.2, (float(i) + 0.5) / float(n_rail))
				rails.append(_lamp(Vector3(side, _y(tp, z), z), Vector3(0.14, 0.1, 0.5)))

	func _lamp(at: Vector3, size: Vector3) -> MeshInstance3D:
		var lamp := FleetLights.lens(at, size, lit_mat)
		add_child(lamp)
		return lamp

# ---- on the HUD ----------------------------------------------------------------------------------

class Ring extends HudBox:
	var reading := {}

	func _init() -> void:
		super("hold", START, END)
		name = LevelHoldCue.RING_NAME
		yields_to_hands = true

	func relayout() -> void:
		if not is_inside_tree():
			return
		frame = HudLayout.frame(get_viewport_rect().size, HudLayout.scale_for(self))
		r = float(frame.r)
		var at := LevelHoldCue.ring_rect(frame)
		if reading.is_empty() or not _row_shown():
			at = Rect2(at.position, Vector2.ZERO)
		position = at.position.round()
		size = at.size.round()
		queue_redraw()

	## Whether the game's speed block shows (no game HUD: as if it does).
	func _row_shown() -> bool:
		var level := get_parent() as LevelHud
		var hud: Hud = level._game_hud() if level != null else null
		return hud == null or (hud.visible and hud.speed_box.is_visible_in_tree())

	func _paint() -> void:
		var c := size * 0.5
		var radius := minf(size.x, size.y) * 0.5
		var colour: Color = reading.get("colour", LevelHoldCue.COOL)
		var on := bool(reading.get("lit", true))
		var share := float(reading.get("share", 1.0))
		var w := maxf(2.0, 4.0 * r)
		draw_circle(c, radius, HudLayout.PLATE)
		draw_arc(c, radius - w * 0.5 - 2.0 * r, 0.0, TAU, 48, Color(HudLayout.MUTED, 0.28), w, true)
		if on and share > 0.0:
			draw_arc(c, radius - w * 0.5 - 2.0 * r, -PI * 0.5, -PI * 0.5 + TAU * share, maxi(8, roundi(48.0 * share)), colour, w, true)
		if String(reading.get("phase", "")) == "signal" and on:
			draw_arc(c, radius - 0.75 * r, 0.0, TAU, 48, colour, maxf(1.0, 1.5 * r), true)
		draw_circle(c, maxf(1.5, 3.0 * r), colour if on else Color(HudLayout.MUTED, 0.5))
