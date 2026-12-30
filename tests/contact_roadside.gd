## Nothing beside the road is a place to survive. The maintainer, after playing:
## "you can slide and keep going from the side of the road". The rule (docs,
## "Only roofs"): the road kills, and so does standing on anything that
## stands beside it: a kerb, the rim of a deck, the foot of a gantry or a
## lamp, a barrier, a container. A side of such a thing is a wall: a wall
## kick, and no more (no ledge assist onto it, no hold).
##
## In real levels with their scenery, and on the First Run with its median
## barrier, a runner is put over every kind of solid box that stands beside
## the road (tests/roadside_lab.gd): over its middle, over each rim, and with
## the middle of the foot just outside each rim; dropped, running along it
## and sliding along it, by real keys. Held down:
##   - he is dead within the time a fall takes, every time: never alive on it;
##   - he does not stand on it (3 ticks at most) and does not travel on it
##     (0.3 m at most);
##   - against a long side, in the air: no ledge assist and nowhere to stand
##     with the direction held into it, and a jump press is the wall kick,
##     with the table's speeds.
## Before the fix the kerb's rim, the feet of the gantries, the plinths and
## the rims of the container stacks were all places to stand and run (the
## deadly caps on scenery are set in from every rim, and some pieces had
## none), and the First Run's barrier was "safe to stand on".
## Every case prints its measurements ("ROADSIDE ...").
extends SceneTree

const LEVELS: Array[String] = ["w1/01_clock_in", "w1/04_double_decker"]
const REACH := 8.0                # metres above the road: tops higher than this are not reached
const WANTED: Array[String] = ["kerb", "gantry", "lamp", "container", "stack"]   # kinds the levels above must put under the test

var lab: RoadsideLab
var check: Check
var t: Tuning

func _initialize() -> void:
	await process_frame
	check = Check.new("contact_roadside")
	lab = RoadsideLab.start(self)
	t = Tuning.active()
	await physics_frame
	var kinds := {}
	var total := 0
	for level in LEVELS:
		await lab.load_level("res://levels/%s.gd" % level)
		# Some pieces (the yard crane on Clock In) appear only beyond the
		# finish. Spawning there would give the first drop finish immunity.
		# Test those contacts with the same mortal runner as every other drop.
		lab.game.course.disconnect("finished", lab.game._on_course_finished)
		var built: DressingBuild = lab.game.look.built
		if not check.ok("%s: the level has its scenery" % level, built != null):
			continue
		var boxes: Array[Dictionary] = []
		var seen := {}
		for b: Dictionary in built.solid_boxes():
			var box: AABB = b.box
			var id := "%s %s" % [b.piece, str(box.size.snapped(Vector3.ONE * 0.01))]
			if seen.has(id) or float(b.s) < lab.game.player_s + 30.0 or box.end.y > REACH:
				continue
			# The beam of a sign gantry is over the traffic, not beside the road
			# (it may stand over a level's board, which is safe to stand on).
			if not bool(DressKit.piece(String(b.piece), int(lab.game.road.lanes)).cap) and box.position.y >= DressingBuild.OVERHEAD:
				continue
			seen[id] = true
			kinds[String(b.piece)] = true
			boxes.append(b)
		total += await _pieces(level.get_file(), boxes)
	var missing: Array = []
	for want in WANTED:
		var found := false
		for k: String in kinds:
			found = found or k.contains(want)
		if not found:
			missing.append(want)
	check.ok("the levels put every kind of roadside piece under the test (%d kinds)" % kinds.size(), missing.is_empty(), "missing %s of %s" % [str(missing), str(kinds.keys())])

	# The First Run's median barrier.
	await lab.load_track("run")
	var barrier: Array[Dictionary] = []
	var holder := lab.game.find_child("Barrier", true, false)
	if holder != null:
		for body in holder.get_children():
			if body is StaticBody3D and barrier.size() < 1 and lab.game.road.track_s((body as Node3D).global_position, lab.game.player_s) > lab.game.player_s + 30.0:
				for c in body.get_children():
					if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
						var size: Vector3 = ((c as CollisionShape3D).shape as BoxShape3D).size
						barrier.append({"xform": (c as Node3D).global_transform, "box": AABB(-size * 0.5, size), "piece": "barrier", "s": 0.0})
	if check.ok("First Run: the median barrier is there", barrier.size() == 1):
		total += await _pieces("first_run", barrier)
	check.fact("cases", total)
	lab.game.queue_free()
	await process_frame
	check.finish(self)

## Every case on the given boxes of one course; returns how many were played.
func _pieces(course: String, boxes: Array[Dictionary]) -> int:
	var n := 0
	var alive: Array = []
	var stood: Array = []
	var assisted: Array = []
	var kicks := 0
	var odd: Array = []
	for b in boxes:
		var box: AABB = b.box
		var short := minf(box.size.x, box.size.z)
		var long := maxf(box.size.x, box.size.z)
		for x: float in [0.0, short * 0.5 - 0.05, -(short * 0.5 - 0.05), short * 0.5 + 0.2, -(short * 0.5 + 0.2)]:
			for mode: String in ["drop", "run", "slide"]:
				var r := await lab.beside(b.xform, box, x, mode)
				n += 1
				var line := "%s %s (top %.2f, %.2f wide) at %+.2f %s: %s after %d ticks, stood %d, went %.2f m on %s" % [course, b.piece, box.end.y, short, x, mode, r.end, r.ticks, r.stood, r.went, r.on]
				print("ROADSIDE ", line)
				if r.end == "alive":
					alive.append(line)
				elif int(r.stood) > 3 or float(r.went) > 0.3:
					stood.append(line)
		# A long side tall enough to meet in the air: a wall, and no more.
		if box.size.y < 0.9 or long < 1.5:
			continue
		for sign_: float in [1.0, -1.0]:
			for mode: String in ["none", "forward", "kick"]:
				var r := await lab.wall(b.xform, box, sign_, 0.4, mode)
				n += 1
				var line := "%s %s side %+.0f, 0.4 m under its top, %s: %s after %d ticks, stood %d, fired %s, ledges %d, kick %s" % [course, b.piece, sign_, mode, r.end, r.ticks, r.stood, str(r.fired), r.ledges, str(r.kick)]
				print("ROADSIDE ", line)
				if not bool(r.touched):
					continue                      # something else stands in front of this side
				if r.end == "alive":
					alive.append(line)
				if mode != "kick" and (int(r.ledges) > 0 or int(r.stood) > 3):
					assisted.append(line)
				if mode == "kick":
					kicks += 1
					if (r.kick as Dictionary).is_empty() or r.kick.how != "wall" or absf(float(r.kick.up) - t.wall_kick_up()) > 0.5 or absf(float(r.kick.away) - t.wall_kick_away()) > 0.6:
						odd.append(line)
	check.ok("%s: nobody is alive on anything beside the road (%d cases on %d kinds of box)" % [course, n, boxes.size()], n >= 15 and alive.is_empty(), "%d  %s" % [alive.size(), str(alive.slice(0, 4))])
	check.ok("%s: nobody stands on it (3 ticks at most) or travels on it (0.3 m at most)" % course, stood.is_empty(), "%d  %s" % [stood.size(), str(stood.slice(0, 4))])
	check.ok("%s: a side gives no ledge assist and nowhere to stand" % course, assisted.is_empty(), "%d  %s" % [assisted.size(), str(assisted.slice(0, 4))])
	check.ok("%s: a jump press at a side is the wall kick (%.1f up, %.1f away), %d of them" % [course, t.wall_kick_up(), t.wall_kick_away(), kicks], odd.is_empty(), "%d  %s" % [odd.size(), str(odd.slice(0, 4))])
	return n
