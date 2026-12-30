## The hold: what the side, the back and the front of a real, driven truck do
## to a runner in the air beside them. The maintainer, after playing: "jumping or
## attaching to back of truck still doesnt exist". The rule (docs, "The
## hold"): a truck's side or back catches a runner who falls against it; he
## rides with the truck and slides down it slowly for as long as the grip
## lasts; a jump from it is always there, the climb up and over with a
## direction held that does not point away, the kick away otherwise; each face
## holds once in an air time; a front does not hold, it throws.
##
## For every hull of the fleet (the four suite lines contact_faces to
## contact_faces_4 share them out), on each side and the back, at three places
## along the face and three heights under its top, a runner is put in the air
## beside the face (tests/contact_lab.gd) and real keys are pressed. What is
## held down, against the hull data the physics uses:
##   - every such place catches (no dead zones), within 3 ticks of the touch;
##   - held, he rides with the truck (0.3 m/s along the face at most), comes
##     down it at the slide speed, and the grip lasts 0.8 to 1.2 s unless the
##     road ends it first;
##   - when the grip runs out he falls as gravity gives and the same face does
##     not catch him again;
##   - a jump in the hold with the direction into the face, or with forward
##     held looking along the truck, takes him onto the truck, from every
##     place, early in the hold and late in it;
##   - away or neutral on a side kicks, neutral on a rear door climbs, with
##     the table's speeds;
##   - the slide key lets go: no catch, a plain fall;
##   - a kick away from one truck is caught by the truck in the next lane,
##     and the jump from that hold climbs onto it;
##   - a front never holds, gives no assist and no kick, and throws;
##   - the first-person hands take hold with the catch, run the lift on a
##     climb and the wall kick on a kick;
##   - the capsule is never deeper than 0.04 m in the hull.
## Every meeting prints its measurements ("CONTACT ..."), the hand-over's
## numbers. TA_LONG=1 plays every key at every place.
extends SceneTree

const TOLERANCE := 0.04           # metres of the capsule inside a hull (the never-inside rule's)
const SPEED := 25.0               # m/s: what the target drives at
const ALONG: Array[float] = [0.15, 0.5, 0.85]
const BELOW: Array[float] = [0.3, 1.2, 2.4]
const JUMPS: Array[String] = ["climb", "along", "away", "kick"]
const LATE := 84                  # ticks into the hold of a late press (0.7 s)

var lab: ContactLab
var check: Check
var t: Tuning
var crossings := 0                # kicks from one truck that the next truck's side caught

## The hulls this suite line covers.
func _kinds() -> Array[String]:
	return []

func _name() -> String:
	return "contact_faces"

func _initialize() -> void:
	await process_frame
	check = Check.new(_name())
	lab = ContactLab.open(self)
	t = Tuning.active()
	await physics_frame
	var total := 0
	for kind in _kinds():
		total += await _hull(kind)
		await _cross(kind)
	check.ok("a kick from one truck was caught by the next truck's side, and climbed from that hold (%d times)" % crossings, crossings >= 1)
	check.fact("meetings", total)
	lab.game.queue_free()
	await process_frame
	check.finish(self)

func _hull(kind: String) -> int:
	await lab.load_target(kind, SPEED)
	var rows: Array[Dictionary] = []
	var n := 0
	for face: String in ["left", "right", "rear"]:
		for along in ALONG:
			for below in BELOW:
				if ContactLab.station(lab.target, face, along, below).is_empty():
					continue
				var cases: Array = [["none", 0.0, 30], ["climb", 0.0, 30]]
				if Check.long_form():
					for mode in ["along", "away", "kick"]:
						cases.append([mode, 0.0, 30])
					cases.append_array([["climb", 0.0, LATE], ["away", 0.0, LATE], ["toward", 0.0, 30], ["slide", 0.0, 30]])
					if face != "rear" and along == 0.5:
						cases.append_array([["none", 6.0, 30], ["none", -6.0, 30], ["climb", 6.0, 30], ["climb", -6.0, 30]])
				else:
					cases.append([JUMPS[1 + n % 3], 0.0, 30])
					cases.append([["climb", 0.0, LATE], ["away", 0.0, LATE], ["toward", 0.0, 30], ["slide", 0.0, 30]][n % 4])
					if face != "rear" and along == 0.5:
						# Drifting along the side, from a slower or a faster lane (in the middle of it: at an end the drift leaves the face).
						cases.append_array([["none", 6.0, 30], ["none", -6.0, 30], ["climb", [6.0, -6.0][n % 2], 30]])
				n += 1
				for c: Array in cases:
					var r := await lab.meet(face, along, below, c[0], 6.0, c[1], c[2])
					r.press_after = c[2]
					rows.append(r)
					print(ContactLab.row(kind, r))
	for along in ALONG:
		for below in BELOW:
			if ContactLab.station(lab.target, "front", along, below).is_empty():
				continue
			for c: Array in [["none", 6.0], ["climb", 6.0], ["toward", 1.5]]:
				var r := await lab.meet("front", along, below, c[0], c[1])
				r.press_after = 0
				rows.append(r)
				print(ContactLab.row(kind, r))

	var faces := {}
	for r in rows:
		if int(r.touch_tick) >= 0:
			faces[r.face] = true
	check.ok("%s: met on all four faces (%d meetings)" % [kind, rows.size()], faces.size() == 4 and rows.size() >= 60, str(faces.keys()))
	var bad := func(test: Callable) -> Array:
		var out: Array = []
		for r in rows:
			if test.call(r):
				out.append(_say(r))
		return out
	var say := func(list: Array) -> String:
		return "" if list.is_empty() else "%d  %s" % [list.size(), str(list.slice(0, 4))]
	# Near the top, with the direction held into the face, the ledge assist
	# takes him onto the truck before there is anything to hold: that is on it.
	var taken := func(r: Dictionary) -> bool: return int(r.ledges_first) > 0 and bool(r.stood_on_target)
	var holdable := func(r: Dictionary) -> bool: return r.face != "front" and r.mode != "slide" and int(r.touch_tick) >= 0 and not taken.call(r)

	# No dead zones: every place on a side or the back catches.
	var missed: Array = bad.call(func(r: Dictionary) -> bool:
		return holdable.call(r) and int(r.thrown) == 0 and (int(r.holds) < 1 or (bool(r.touch_upright) and int(r.caught_after) > 6)))
	check.ok("%s: every place on a side or the back catches the runner, within 0.05 s of touching a face" % kind, missed.is_empty(), say.call(missed))
	var knocked: Array = bad.call(func(r: Dictionary) -> bool: return holdable.call(r) and int(r.thrown) > 0 and int(r.holds) < 1)
	check.ok("%s: ...but for a runner a forward-looking step of the hull struck first (2 at most)" % kind, knocked.size() <= 2, say.call(knocked))
	# Held: with the truck, slowly down, for the grip's time.
	var quiet := func(r: Dictionary) -> bool: return holdable.call(r) and r.mode == "none" and int(r.holds) >= 1
	var loose: Array = bad.call(func(r: Dictionary) -> bool: return quiet.call(r) and int(r.hold_ticks) >= 40 and (float(r.hold_drift) > Player.HOLD_PRESS + 0.1 or float(r.hold_slide) > Player.HOLD_SLIDE_SPEED + 0.1))
	check.ok("%s: held, he rides with the truck (along the face no faster than the hold presses, %.1f m/s) and slides down at %.1f m/s" % [kind, Player.HOLD_PRESS, Player.HOLD_SLIDE_SPEED], loose.is_empty(), say.call(loose))
	var window: Array = bad.call(func(r: Dictionary) -> bool:
		if not quiet.call(r):
			return false
		match String(r.hold_end):
			"grip":
				return int(r.hold_ticks) < 96 or int(r.hold_ticks) > 144
			"landed":
				return false                          # the slide came down onto a part of the truck
			"dead":
				return float(r.feet_end) > 0.35       # the slide came down to the road
			"lost":
				return int(r.holds) < 2               # the face ended: what is under it on that side catches again
		return true
	)
	check.ok("%s: the grip lasts 0.8 to 1.2 s, unless the slide reaches the road or a part of the truck first" % kind, window.is_empty(), say.call(window))
	var full := 0
	for r in rows:
		full += 1 if quiet.call(r) and r.hold_end == "grip" else 0
	check.ok("%s: ...and it ran its full time in %d meetings" % [kind, full], full >= 3)
	var again: Array = bad.call(func(r: Dictionary) -> bool: return r.face != "front" and int(r.reheld) > 0)
	check.ok("%s: a face holds once in an air time" % kind, again.is_empty(), say.call(again))
	var kept: Array = bad.call(func(r: Dictionary) -> bool: return quiet.call(r) and r.hold_end == "grip" and int(r.landings) == 0 and r.end != "dead: road")
	check.ok("%s: when the grip is gone he falls to the road" % kind, kept.is_empty(), say.call(kept))
	var slow: Array = bad.call(func(r: Dictionary) -> bool: return r.face != "front" and not is_nan(float(r.late)) and absf(float(r.late)) > 12.0)
	check.ok("%s: ...as gravity gives (within 0.1 s)" % kind, slow.is_empty(), say.call(slow))
	# The jump from the hold. (A hold that the road, or a part of the truck
	# under the feet, ended before the press is not one to jump from.)
	var pressed := func(r: Dictionary) -> bool:
		return holdable.call(r) and r.mode in JUMPS and int(r.holds) >= 1 and not (String(r.hold_end) in ["dead", "landed", "ledge"] and int(r.hold_ticks) <= int(r.press_after) + 1)
	var jumped := 0
	for r in rows:
		jumped += 1 if pressed.call(r) else 0
	var no_jump: Array = bad.call(func(r: Dictionary) -> bool: return pressed.call(r) and (r.hold_end != "jump" or (r.fired as Array).slice(0, 1) != ["wall"]))
	check.ok("%s: a jump press in the hold is always a jump off the face, early in it and at 0.7 s (%d presses)" % [kind, jumped], jumped >= 10 and no_jump.is_empty(), say.call(no_jump))
	var climbs := func(r: Dictionary) -> bool:
		return r.mode in ["climb", "along"] or (r.mode == "kick" and r.face == "rear")
	var no_climb: Array = bad.call(func(r: Dictionary) -> bool:
		if r.face == "front" or not climbs.call(r) or int(r.touch_tick) < 0:
			return false
		if taken.call(r):
			return false                          # the ledge assist had him on the truck already
		if int(r.holds) < 1:
			return int(r.thrown) == 0             # (the ones a step of the hull struck are counted above)
		if not pressed.call(r):
			return false
		return r.takeoff != "climb" or not String(r.end) in ["roof", "shelf"] or float(r.support) < Player.WALKABLE_NORMAL_Y - 0.05)
	check.ok("%s: into the face, along it or neutral on a rear door, it climbs onto the truck from every place" % kind, no_climb.is_empty(), say.call(no_climb))
	var kicks := 0
	var odd: Array = []
	for r in rows:
		if not pressed.call(r) or climbs.call(r) or (r.kick as Dictionary).is_empty():
			continue
		kicks += 1
		if r.takeoff != "wall" or absf(float(r.kick.up) - t.wall_kick_up()) > 0.4 or absf(float(r.kick.away) - t.wall_kick_away()) > 0.6:
			odd.append(_say(r))
	check.ok("%s: away or neutral on a side, it is the wall kick (%.1f up, %.1f away), %d of them" % [kind, t.wall_kick_up(), t.wall_kick_away(), kicks], kicks >= 6 and odd.is_empty(), say.call(odd))
	# Letting go.
	var snagged: Array = bad.call(func(r: Dictionary) -> bool: return r.face != "front" and r.mode == "slide" and int(r.holds_first) > 0)
	check.ok("%s: the slide key lets go: no catch" % kind, snagged.is_empty(), say.call(snagged))
	# The front.
	var front: Array = bad.call(func(r: Dictionary) -> bool: return int(r.front_holds) > 0 or (r.face == "front" and (int(r.front_ledges) > 0 or int(r.front_kicks) > 0)))
	check.ok("%s: a forward-looking face does not hold, and the front gives no ledge assist and no wall kick" % kind, front.is_empty(), say.call(front))
	var unthrown: Array = bad.call(func(r: Dictionary) -> bool:
		return r.face == "front" and r.mode == "none" and bool(r.touch_upright) and int(r.thrown) == 0)
	check.ok("%s: a driving front throws" % kind, unthrown.is_empty(), say.call(unthrown))
	# The hands: they take hold with the catch, pull on the climb, push off on the kick.
	var no_hands: Array = bad.call(func(r: Dictionary) -> bool:
		if not holdable.call(r) or int(r.holds) < 1 or int(r.hold_ticks) < 20:
			return false
		var h: Array = r.hands
		if not h.has("catch/face_caught"):
			return true                           # no catch pose while he held
		if climbs.call(r) and pressed.call(r):
			return not h.has("climb/jumped:climb")
		if r.mode in ["away", "kick"] and pressed.call(r):
			return not (h.has("wall_kick_f/jumped:wall") or h.has("wall_kick_l/jumped:wall") or h.has("wall_kick_r/jumped:wall"))
		return false)
	check.ok("%s: the hands take hold with the catch, run the lift on a climb and the wall kick on a kick" % kind, no_hands.is_empty(), say.call(no_hands))
	# Never inside, never left hanging.
	var deep: Array = bad.call(func(r: Dictionary) -> bool: return float(r.depth) > TOLERANCE)
	check.ok("%s: the capsule is never deeper than %.2f m in the hull" % [kind, TOLERANCE], deep.is_empty(), say.call(deep))
	var hung: Array = bad.call(func(r: Dictionary) -> bool: return String(r.end) in ["in the air", "standing"])
	check.ok("%s: every meeting ends on the road or standing on something" % kind, hung.is_empty(), say.call(hung))
	return rows.size()

## From one truck to the next: caught on the side that looks at the next
## lane, kicked away, caught by the side of the truck there, and up onto it.
func _cross(kind: String) -> void:
	await lab.load_pair(kind, SPEED)
	var side := (lab.target.global_transform.affine_inverse() * lab.neighbour.global_position).x
	var face := "right" if side > 0.0 else "left"
	var gap := absf(side) - lab.target.hull.aabb.size.x * 0.5 - lab.neighbour.hull.aabb.size.x * 0.5
	var done := 0
	var second := 0
	var failed: Array = []
	for along in ALONG:
		for below: float in [2.4, 3.2]:           # low enough that the kick does not clear the next truck's edge
			if ContactLab.station(lab.target, face, along, below).is_empty():
				continue
			var r := await lab.meet(face, along, below, "away", 3.0, 0.0, 12, maxf((gap - 2.0 * Player.RADIUS) * 0.5, 0.05))
			r.press_after = 12
			print(ContactLab.row(kind + " x2", r))
			done += 1
			var on_next: bool = int(r.holds) >= 2 and (r.hold_on as Array)[-1] == String(lab.neighbour.name)
			second += 1 if on_next and (r.fired as Array) == ["wall", "wall"] else 0
			# (Where the kick ends within the ledge assist's reach of the next truck's top, the assist has him on it.)
			if r.end != "on " + String(lab.neighbour.name) or int(r.reheld) > 0 or (not on_next and int(r.ledges) == 0):
				failed.append(_say(r))
	check.ok("%s: a kick away from one ends on the truck in the next lane (%.2f m apart): %d caught by its side and climbed, of %d" % [kind, gap, second, done], done >= 1 and failed.is_empty(), str(failed.slice(0, 3)))
	crossings += second

func _say(r: Dictionary) -> String:
	return "%s %.2f along, %.1f m under, %s%s (%.0f along): %s after %d ticks, holds %d %s (after %d, %d ticks, \"%s\", down %.2f, slide %.2f, drift %.2f), %s %s %s, ledges %d, thrown %d, late %.0f, %.3f deep, support %.2f" % [
		r.face, r.along, r.below, r.mode, " late" if int(r.get("press_after", 30)) > 30 else "", r.drift, r.end, r.ticks, r.holds, str(r.hold_on), r.caught_after, r.hold_ticks, r.hold_end, r.hold_drop, r.hold_slide, r.hold_drift,
		str(r.fired), r.takeoff, str(r.kick), r.ledges, r.thrown, r.late, r.depth, r.support] + ", hands %s" % str(r.get("hands", []))
