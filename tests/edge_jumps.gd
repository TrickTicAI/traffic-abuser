## Jumps at the edges of real, moving vehicles, through real key and mouse
## events (tests/edge_lab.gd), at the First Run's speeds and spacings: the
## owner's "the jumping off the back of the truck isn't working".
##
## What it holds down:
##   - a press from half a metre before an edge to the end of the coyote time
##     after it is a full jump (full run speed out, full jump speed up) at the
##     rear, the front and the sides alike, and lands on the vehicle aimed at;
##   - running over an edge without a press leaves it level at full speed (the
##     round foot does not roll down the corner: the defect this test found);
##   - a vehicle that brakes, speeds up or turns does not change the jump taken
##     from its last half metre;
##   - standing at the rear edge, and backing off it with the S key;
##   - tall to low, low to tall, and a deck's own headboard;
##   - a jump that falls short onto a truck's back, saved by a climb kick.
## Every case prints its measurements ("EDGE ..."), the hand-over's numbers.
extends SceneTree

const T := 1.0 / 120.0
const PRESSES: Array = [{"before": 0.5}, {"before": 0.3}, {"before": 0.15}, {"before": 0.05}, {"before": 0.0}, {"after": 0.0}, {"after": 0.05}, {"after": 0.1}, {"after": 0.15}]

const PRESSES_SHORT: Array = [{"before": 0.5}, {"before": 0.15}, {"before": 0.0}, {"after": 0.05}, {"after": 0.15}]

var lab: EdgeLab
var check: Check
var t: Tuning

func _initialize() -> void:
	await process_frame
	check = Check.new("edge_jumps")
	lab = EdgeLab.make(self, "first")
	t = Tuning.active()
	await physics_frame
	await _rear_and_front()
	await _running_off()
	await _sides()
	await _on_a_vehicle_that_changes_speed()
	await _standing()
	await _tall_and_low()
	await _falling_short()
	# The other presets, briefly: the default one in the short form (what CI
	# runs), Fastest too with TA_LONG=1.
	for preset: String in (["faster", "fastest"] if Check.long_form() else [Tuning.DEFAULT]):
		t = Tuning.pin(Tuning.of(preset))
		check.prefix = "[%s] " % t.title()
		await _rear_and_front(true)
		await _running_off()
	check.prefix = ""
	lab.game.queue_free()
	await process_frame
	check.finish(self)

static func V(kind: String, lane: int, s: float, speed: float, extra := {}) -> Dictionary:
	return EdgeLab.vehicle(kind, lane, s, speed, extra)

## A convoy in lane 1 around s = 300, `gap` metres bumper to bumper; the
## runner's vehicle is kinds[0], `ahead` are the kinds in front of it (nearest
## first), `behind` the ones after it.
static func convoy(mine: String, ahead: Array, behind: Array, speed: float, gap: float) -> Array:
	var out := [V(mine, 1, 300.0, speed)]
	var front := 300.0 + float(Tracks.LENGTH[mine]) * 0.5
	for k: String in ahead:
		out.append(V(k, 1, front + gap + float(Tracks.LENGTH[k]) * 0.5, speed))
		front += gap + float(Tracks.LENGTH[k])
	var rear := 300.0 - float(Tracks.LENGTH[mine]) * 0.5
	for k: String in behind:
		out.append(V(k, 1, rear - gap - float(Tracks.LENGTH[k]) * 0.5, speed))
		rear -= gap + float(Tracks.LENGTH[k])
	return out

func _row(label: String, press: Dictionary, r: Dictionary) -> void:
	print("EDGE %-46s %-18s %-7s out %5.2f up %5.2f drop %4.2f apex %4.2f far %5.2f air %4.2f on %s/%s in %4.2f %s%s" % [check.prefix + label, _press_text(press), r.how,
		r.take_out, r.take_up, r.drop, r.apex, r.far, r.air, r.on, r.on_top, r["in"], "kept" if r.kept else "LOST", (" dead: " + String(r.dead)) if r.dead != "" else ""])

static func _press_text(press: Dictionary) -> String:
	if press.has("before"):
		return "%.2f m before" % float(press.before)
	if press.has("after"):
		return "%.3f s after" % float(press.after)
	if press.has("standing"):
		return "standing %.2f m%s" % [float(press.standing), " + key" if bool(press.get("with_key", false)) else ""]
	return "no press"

## What a full jump is: the kind the press should give, the run speed out and
## the jump speed up. Returns "" when it is one, else what is wrong.
func _full_jump(r: Dictionary, press: Dictionary) -> String:
	var late: bool = press.has("after") and float(press.after) > t.coyote_time
	var want_up := t.double_jump_speed() if late else t.jump_speed
	var wrong: Array[String] = []
	if (r.fired as Array).is_empty():
		return "no jump"
	if late and r.how != "double":
		wrong.append("a %s, not the double jump" % r.how)
	if not late and not (r.how in ["jump", "coyote"]):
		wrong.append("a %s, not a jump" % r.how)
	if float(r.take_out) < t.run_speed - 0.3:
		wrong.append("only %.2f m/s out" % r.take_out)
	if absf(float(r.take_up) - want_up) > 0.25:
		wrong.append("%.2f m/s up" % r.take_up)
	# (A flight that ends on something higher before its top, or that a ledge
	# assist took over, has no apex to read.)
	if not late and int(r.ledges) == 0 and float(r.air) > t.jump_speed / t.gravity_up + 0.05 and float(r.apex) < t.apex() - float(r.drop) - 0.05:
		wrong.append("apex %.2f m" % r.apex)
	return ", ".join(wrong)

## Rear edge onto the vehicle behind and front edge onto the one ahead, at the
## First Run's spacings; "turn" looks over the edge and holds W, "keys" keeps
## looking down the road and holds S. `brief`: fewer presses (the other presets).
func _rear_and_front(brief := false) -> void:
	var k := t.traffic_scale
	var extra := t.gap_extra()
	var roads := [
		["van to van, %.1f m/s, %.2f m apart (the middle lane)" % [20.0 * k, 4.0 + extra], convoy("van", ["van"], ["van"], 20.0 * k, 4.0 + extra), ""],
		["van to van, %.1f m/s, %.2f m apart (the fast lane)" % [23.0 * k, 3.0 + extra], convoy("van", ["van"], ["van"], 23.0 * k, 3.0 + extra), ""],
		["deck to deck, %.1f m/s, %.2f m apart (the slow lane)" % [18.0 * k, 3.0 + extra], convoy("flatbed", ["flatbed"], ["flatbed"], 18.0 * k, 3.0 + extra), "deck"],
		["your van to the flatbed ahead, %.1f m/s, %.2f m (the first hop)" % [20.0 * k, 3.0 + extra], convoy("van", ["flatbed"], ["van"], 20.0 * k, 3.0 + extra), ""],
	]
	# The short form (what CI runs) keeps both ends of the window and three
	# presses between them; TA_LONG=1 presses at all nine.
	var presses := PRESSES if Check.long_form() else PRESSES_SHORT
	if brief:
		presses = [{"before": 0.3}, {"before": 0.0}, {"after": 0.05}, {"after": 0.1}]
		roads = [roads[0], roads[3]]
	for road: Array in roads:
		var took := {}                       # edge/how -> {press text -> result}
		for mode: Array in [["rear", "turn"], ["rear", "keys"], ["front", "turn"]]:
			if road[2] == "deck" and mode[0] == "front":
				continue                      # a deck's front is its headboard: see _tall_and_low
			if brief and mode[1] == "keys":
				continue
			var weak: Array[String] = []
			var missed: Array[String] = []
			var all := {}
			for press: Dictionary in presses:
				await lab.load_road(road[1])
				var r := await lab.jump(mode[0], mode[1], press, road[2])
				_row("%s %s/%s" % [String(road[0]).get_slice(",", 0), mode[0], mode[1]], press, r)
				all[_press_text(press)] = r
				var why := _full_jump(r, press)
				if why != "":
					weak.append("%s: %s" % [_press_text(press), why])
				# On the first build's numbers the landing must also hold with the
				# keys let go on it; the faster presets land as deep with more speed
				# to lose (a runner there keeps running), so only the landing is held.
				if (r.dead != "" and not brief) or (not r.kept and not brief) or String(r.on).ends_with("(the same)") or not (r.on in ["van", "flatbed"]):
					missed.append("%s: %s%s" % [_press_text(press), r.on if r.on != "" else "nothing", (" (" + String(r.dead) + ")") if r.dead != "" else ""])
			took["%s/%s" % [mode[0], mode[1]]] = all
			var what := "%s, %s edge%s" % [road[0], mode[0], " with the S key" if mode[1] == "keys" else ""]
			check.ok("%s: every press from 0.5 m before to %.2f s after is a full jump" % [what, float(presses[-1].after)], weak.is_empty(), "; ".join(weak))
			check.ok("%s: every one lands on the vehicle %s and stays there" % [what, "behind" if mode[0] == "rear" else "ahead"], missed.is_empty(), "; ".join(missed))
		# Rear and front are the same jump.
		if took.has("front/turn"):
			var differ: Array[String] = []
			for name: String in took["rear/turn"]:
				var a: Dictionary = took["rear/turn"][name]
				var b: Dictionary = took["front/turn"][name]
				if a.how == "double" or b.how == "double":
					continue
				if absf(float(a.take_out) - float(b.take_out)) > 0.3 or absf(float(a.take_up) - float(b.take_up)) > 0.2 or absf(float(a.drop) - float(b.drop)) > 0.06:
					differ.append("%s: rear %.2f out %.2f up %.2f m low, front %.2f out %.2f up %.2f m low" % [name, a.take_out, a.take_up, a.drop, b.take_out, b.take_up, b.drop])
			check.ok("%s: the jump at the front edge is the jump at the rear edge (no asymmetry)" % road[0], differ.is_empty(), "; ".join(differ))

## Running over an edge with no press: off it level, at full speed.
func _running_off() -> void:
	var k := t.traffic_scale
	for edge: String in ["rear", "front", "left", "right"]:
		for approach: String in ["at a run", "slowing"]:
			await lab.load_road(convoy("van", ["van"], ["van"], 20.0 * k, 4.0 + t.gap_extra()))
			var r: Dictionary
			if approach == "at a run":
				r = await lab.jump(edge, "turn", {"none": true})
			else:
				r = await lab.jump(edge, "turn", {"none": true, "let_go_at": 0.35})
			print("EDGE %srunning off the %s edge %s: left the top %.3f m past it at %.2f m/s out, %.2f m/s down, %.3f m below it" % [check.prefix, edge, approach, -float(r.left_at), r.out_at_leave, -float(r.fall_at_leave), r.sink])
			if approach == "at a run":
				check.ok("running off the %s edge: full speed kept (%.1f m/s), level, not rolled down the corner" % [edge, t.run_speed],
					float(r.out_at_leave) >= t.run_speed - 0.1 and float(r.fall_at_leave) >= -1.0 and float(r.sink) <= 0.01,
					"%.2f m/s out, %.2f m/s down, %.3f m low" % [r.out_at_leave, -float(r.fall_at_leave), r.sink])
			else:
				check.ok("coasting off the %s edge with the key let go: the foot is not dragged down the corner" % edge,
					float(r.fall_at_leave) >= -1.0 and float(r.sink) <= 0.02, "%.2f m/s out, %.2f m/s down, %.3f m low" % [r.out_at_leave, -float(r.fall_at_leave), r.sink])

## Side edges: the jump is the same jump. (Where it lands is the level's
## business: a full-speed jump straight across covers two lanes.)
func _sides() -> void:
	for edge: String in ["left", "right"]:
		var weak: Array[String] = []
		for press: Dictionary in [{"before": 0.3}, {"before": 0.05}, {"after": 0.0}, {"after": 0.05}, {"after": 0.1}]:
			var traffic := [V("van", 1, 300.0, 20.0)]
			for i in 5:
				traffic.append(V("flatbed", 0 if edge == "left" else 2, 300.0 + float(i - 2) * 17.0, 20.0))
			await lab.load_road(traffic)
			var r := await lab.jump(edge, "turn", press)
			_row("van to the lane beside it, %s edge" % edge, press, r)
			var why := _full_jump(r, press)
			if why != "":
				weak.append("%s: %s" % [_press_text(press), why])
		check.ok("%s edge: every press from 0.3 m before to 0.10 s after is a full jump" % edge, weak.is_empty(), "; ".join(weak))
	# Walking off sideways with no press drops onto the deck beside.
	var traffic := [V("van", 1, 300.0, 20.0)]
	for i in 5:
		traffic.append(V("flatbed", 2, 300.0 + float(i - 2) * 17.0, 20.0))
	await lab.load_road(traffic)
	var off := await lab.jump("right", "turn", {"none": true})
	_row("van to the deck beside it, no press", {"none": true}, off)
	check.ok("running off the side with no press comes down on the deck in the next lane", off.on == "flatbed" and off.on_top == "deck", "%s/%s" % [off.on, off.on_top])

## The vehicle brakes (the crash's 9 and 7 m/s²), speeds up or rounds a curve
## while the jump is taken from its last half metre.
func _on_a_vehicle_that_changes_speed() -> void:
	for what: String in ["braking at 9 m/s²", "braking at 7 m/s²", "speeding up", "in a left curve", "in a right curve"]:
		var wrong: Array[String] = []
		var spread := [INF, -INF, INF, -INF]
		for edge: String in ["rear", "front", "left", "right"]:
			for d: float in [0.5, 0.05]:
				var pieces: Array = [{"straight": 4000.0}]
				if what == "in a left curve":
					pieces = [{"straight": 200.0}, {"arc": 170.0, "radius": 150.0}, {"straight": 200.0}]
				elif what == "in a right curve":
					pieces = [{"straight": 200.0}, {"arc": -170.0, "radius": 150.0}, {"straight": 200.0}]
				await lab.load_road([V("van", 1, 300.0, 20.0)], pieces)
				var v := lab.mine
				match what:
					"braking at 9 m/s²":
						v.brake = 9.0
						v.cruise_speed = 0.0
					"braking at 7 m/s²":
						v.brake = 7.0
						v.cruise_speed = 0.0
					"speeding up":
						v.cruise_speed = 40.0
				await lab.ticks(12)
				var r := await lab.jump(edge, "turn", {"before": d}, "", false, 1)
				spread = [minf(spread[0], r.take_out), maxf(spread[1], r.take_out), minf(spread[2], r.take_up), maxf(spread[3], r.take_up)]
				if (r.fired as Array).is_empty() or absf(float(r.take_out) - t.run_speed) > 0.7 or absf(float(r.take_up) - t.jump_speed) > 0.2 or float(r.apex) < t.apex() - 0.06:
					wrong.append("%s %.2f m: %s %.2f out %.2f up apex %.2f" % [edge, d, str(r.fired), r.take_out, r.take_up, r.apex])
		print("EDGE jumps from the last half metre of a van %s: %.2f to %.2f m/s out, %.2f to %.2f m/s up, relative to it" % [what, spread[0], spread[1], spread[2], spread[3]])
		check.ok("a van %s: the jump from its last half metre is the same jump at all four edges" % what, wrong.is_empty(), "; ".join(wrong))

## Standing still at the rear edge.
func _standing() -> void:
	for d: float in [0.5, 0.2, 0.05]:
		await lab.load_road(convoy("van", ["van"], ["van"], 20.0, 4.0))
		var up := await lab.jump("rear", "turn", {"standing": d})
		_row("van, standing at the rear edge", {"standing": d}, up)
		check.ok("standing %.2f m from the rear edge, jump with no direction: a full jump straight up, back on the same roof" % d,
			up.how == "jump" and absf(float(up.take_up) - t.jump_speed) < 0.2 and absf(float(up.apex) - t.apex()) < 0.05 and String(up.on).ends_with("(the same)") and up.kept, "%s apex %.2f on %s" % [up.how, up.apex, up.on])
		await lab.load_road(convoy("van", ["van"], ["van"], 20.0, 4.0))
		var over := await lab.jump("rear", "turn", {"standing": d, "with_key": true})
		_row("van, standing at the rear edge", {"standing": d, "with_key": true}, over)
		check.ok("standing %.2f m from the rear edge, jump and the direction together: over the %.0f m gap onto the van behind" % [d, 4.0],
			over.how == "jump" and over.on == "van" and over.dead == "" and over.kept, "%s far %.2f on %s/%s %s" % [over.how, over.far, over.on, over.on_top, over.dead])

## Different heights: a tall van to the low flatbed behind, a deck up to a van,
## a deck's own headboard (2.05 m, more than a jump), a deck to the van roof
## beside it (1.8 m up).
func _tall_and_low() -> void:
	var cases := [
		["van rear to the flatbed behind (its cab, headboard and deck)", [V("van", 1, 300.0, 20.0), V("flatbed", 1, 300.0 - 3.5 - 4.0 - 7.0, 20.0)], "rear", "", [{"before": 0.5}, {"before": 0.0}, {"after": 0.1}], ["flatbed"]],
		["deck rear to the van behind (1.8 m up)", [V("flatbed", 1, 300.0, 20.0), V("van", 1, 300.0 - 7.0 - 4.0 - 3.5, 20.0)], "rear", "deck", [{"before": 0.5}, {"before": 0.0}, {"after": 0.1}], ["van"]],
		["deck rear to the flatbed behind", [V("flatbed", 1, 300.0, 18.0), V("flatbed", 1, 300.0 - 14.0 - 3.0, 18.0)], "rear", "deck", [{"before": 0.5}, {"before": 0.0}, {"after": 0.1}], ["flatbed"]],
		["deck front over its own headboard", [V("flatbed", 1, 300.0, 20.0), V("van", 1, 300.0 + 7.0 + 4.0 + 3.5, 20.0)], "front", "deck", [{"before": 3.0}, {"before": 2.0}, {"before": 1.0}, {"before": 0.5}], ["flatbed (the same)", "van"]],
		["deck to the van roof beside it (1.8 m up)", [V("flatbed", 1, 300.0, 20.0), V("van", 0, 302.0, 20.0), V("van", 0, 292.0, 20.0)], "left", "deck", [{"before": 0.3}, {"before": 0.0}, {"after": 0.05}, {"after": 0.1}, {"after": 0.13}], ["van"]],
	]
	for case: Array in cases:
		var lost: Array[String] = []
		for press: Dictionary in case[4]:
			await lab.load_road(case[1])
			var r := await lab.jump(case[2], "turn", press, case[3])
			_row(String(case[0]).substr(0, 44), press, r)
			# (Three metres back, the jump clears the headboard and comes down on the
			# cab roof at a run, two metres from its front: the landing is what is held.)
			var over_the_top: bool = case[2] == "front" and r.on_top == "cab_roof"
			if (r.fired as Array).is_empty() or not (r.on in case[5]) or (not over_the_top and (r.dead != "" or not r.kept)):
				lost.append("%s: %s on %s/%s %s" % [_press_text(press), str(r.fired), r.on, r.on_top, r.dead])
		check.ok("%s: every press ends alive on it" % case[0], lost.is_empty(), "; ".join(lost))

## A jump that falls short meets the back of the truck ahead below its roof.
## Jump pressed there with the direction still held is a climb: up the back,
## and the ledge assist takes the roof.
func _falling_short() -> void:
	for gap: float in [6.8, 7.0, 7.25, 7.5]:
		for delay: int in [0, 4]:
			await lab.load_road([V("van", 1, 300.0, 20.0), V("van", 1, 300.0 + 3.5 + gap + 3.5, 20.0)])
			var target: Vehicle = lab.game.traffic.vehicles[1]
			var r := await lab.fall_short(target, delay, true)
			print("EDGE falling short across %.2f m: met the back %.2f m below the roof, jump %.3f s later with the direction held: %s, %s" % [gap, r.touched_below, float(delay) * T, r.how, "on the roof" if r.on_roof else ("dead: " + String(r.dead))])
			if delay == 0:
				check.ok("falling short across %.2f m (the back met %.2f m below the roof): jump with the direction held climbs onto the roof" % [gap, r.touched_below],
					r.how == "climb" and r.on_roof and r.dead == "", "%s %s %s" % [str(r.fired), r.how, r.dead])
	await lab.load_road([V("van", 1, 300.0, 20.0), V("van", 1, 300.0 + 3.5 + 7.0 + 3.5, 20.0)])
	var vault := await lab.fall_short(lab.game.traffic.vehicles[1], 0, false)
	check.ok("...and with no direction held it vaults onto the roof", vault.how == "climb" and vault.on_roof, "%s %s" % [str(vault.fired), vault.how])
