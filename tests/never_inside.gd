## The never-inside stress test. The maintainer's first complaint about the old
## game was ending up inside a truck; here every way of meeting a vehicle is
## driven on purpose and the capsule's depth inside any solid is measured on
## every tick against the same hull data the physics uses.
##
##   1. Matrix: all five vehicles x four sides x closing speeds up to 90 m/s,
##      with the vehicle driven into a standing player and with the player
##      thrown at a parked vehicle; a fall onto every walkable top; the player
##      thrown up at every vehicle's underside; and every vehicle driven into
##      a player who is in the air. Run on every movement preset of
##      src/tuning.gd (First build, Faster, Fastest): 90 m/s is more than the
##      Fastest preset can close at (a runner at 20 m/s with full Flow, a
##      12 m/s Air Dash scaled by 1.5, and oncoming traffic at 46.5 m/s).
##   1b. The same meetings with every power fired into them (Air Dash, Nitro,
##      Spring Heels, Jet Burst, Grapple, a Stomp dive): five vehicles x four
##      sides x vehicles driven at up to 78 m/s (46.5 is half as fast again
##      as the first build's fastest traffic), which with the dash's own
##      12 m/s is a closing speed of 90 m/s; the dive onto every walkable
##      top; and the two rising powers fired under every vehicle's underside.
##      The solver's contact margin (project.godot, speculative contact
##      distance) is what holds this: a pair must be seen a whole tick before
##      it meets, so the margin is the closing speed times 1/120 s. At 0.5 m
##      the tolerance stopped holding above about 65 m/s (measured
##      2026-12-07, a vehicle driven into a player in the air: 0.010 m at
##      62 m/s, 0.050 m at 68, 0.118 m at 75).
##   2. Fixtures from the outside critique: a thin plate from both directions,
##      a spinning trailer's corner, a two-truck squeeze (a real crush kills, a
##      roof seam and a tight gap do not), a gantry met while riding a roof,
##      and an idle player on a turning roof (no drift, no detaching).
##   3. A random-input bot in the real game on every fixture track, with the
##      road deadly and with the road made safe so traffic runs it down again
##      and again; then the same again with the bot also pressing the power,
##      the tool, fire and the pickup key, a different loadout on every run.
##      The runs take turns on the movement presets (the tracks'
##      traffic is half as fast again on Fastest).
##      TA_STRESS=full runs 20 minutes of game time; the default (what CI
##      runs) is the short form.
##
## A depth above TOLERANCE fails. The only exception is a real crush: no room
## left between two bodies closing on each other, which must kill within a few
## ticks and before the capsule's axis is inside anything.
extends SceneTree

const T := 1.0 / 120.0
const TOLERANCE := 0.04           # metres of the capsule's surface inside a solid
const KINDS: Array[String] = ["van", "carrier", "tanker", "flatbed", "sweeper"]

## A real vehicle body (hull, cargo, mass) held at a set velocity and spin.
class Puppet extends Vehicle:
	var held := Vector3.ZERO
	var spin := Vector3.ZERO
	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		state.linear_velocity = held
		state.angular_velocity = spin

var lab: Lab
var check: Check
var worst := 0.0                  # the deepest the capsule was inside anything, anywhere in this test
var full := false
var preset: Tuning                # the movement numbers the matrix is being run with

func _initialize() -> void:
	await process_frame
	full = OS.get_environment("TA_STRESS") == "full"
	check = Check.new("never_inside")
	lab = Lab.make(self)
	# The thrown-player matrix: on the default preset in the short form (what CI
	# runs), on every preset with TA_LONG=1 or TA_STRESS=full. The speeds are
	# the same on each (to 90 m/s); a preset changes only the gravity in them.
	var presets: Array = Tuning.ORDER if Check.long_form() else [Tuning.DEFAULT]
	print("never_inside: the matrix on %s" % ", ".join(presets))
	for name: String in presets:
		preset = Tuning.pin(Tuning.of(name))
		check.prefix = "[%s] " % preset.title()
		await _matrix()
		await _tops()
		await _from_below()
		await _airborne()
	check.prefix = ""
	preset = Tuning.pin(Tuning.of(Tuning.DEFAULT))
	await _powers()
	await _power_tops()
	await _powers_from_below()
	await _thin_plate()
	await _spinning_trailer()
	await _squeeze()
	await _gantry()
	await _turning_roof()
	lab.queue_free()
	await physics_frame
	await _random_bot()
	check.fact("worst_depth_m", snappedf(worst, 0.001))
	check.fact("full", full)
	check.finish(self)

func _puppet(kind: String, at: Transform3D, velocity := Vector3.ZERO, spin := Vector3.ZERO) -> Puppet:
	var v := Puppet.new()
	v.build(kind)
	v.gravity_scale = 0.0
	v.held = velocity
	v.spin = spin
	lab.add_child(v)
	v.global_transform = at
	v.linear_velocity = velocity
	v.angular_velocity = spin
	v.reset_physics_interpolation()
	return v

func _floor() -> void:
	lab.floor_box(Vector3(0, 0, 0), Vector3(400, 1, 400))

## Outward direction, half extent and name of each side of a hull.
func _sides(v: Vehicle) -> Array:
	var box := v.hull.aabb
	return [
		["front", Vector3(0, 0, -1), -box.position.z],
		["back", Vector3(0, 0, 1), box.end.z],
		["left", Vector3(-1, 0, 0), -box.position.x],
		["right", Vector3(1, 0, 0), box.end.x],
	]

# --- 1. the matrix ---------------------------------------------------------

func _matrix() -> void:
	var speeds: Array[float] = [2.0, 10.0, 25.0, 50.0, 70.0, 90.0]
	if full:
		speeds = [1.0, 5.0, 10.0, 20.0, 30.0, 40.0, 50.0, 60.0, 70.0, 80.0, 90.0]
	var cases := 0
	var deepest := 0.0
	var passed_through := 0
	var failures: Array[String] = []
	for kind in KINDS:
		for side_index in 4:
			for speed in speeds:
				for driven: bool in [true, false]:
					_floor()
					var v := _puppet(kind, Transform3D(Basis(), Vector3(0, 0.0, 0)))
					var side: Array = _sides(v)[side_index]
					var out: Vector3 = side[1]
					# A different part of a tick for every case, and not always the middle of the face.
					var offset := fmod(float(cases) * 0.137, 1.0) * speed * T
					var along := Vector3(out.z, 0.0, -out.x) * (fmod(float(cases) * 0.31, 1.0) - 0.5) * 1.2
					var start := out * (float(side[2]) + Player.RADIUS + 0.9 + offset) + along
					var p: Player
					if driven:
						p = lab.spawn_player(start + Vector3(0, 0.0, 0))
						v.held = Vector3.ZERO
						await lab.ticks(4)
						v.held = out * speed
					else:
						p = lab.spawn_player(start + Vector3(0, 0.6, 0), 0.0, -out * speed)
					var deep := 0.0
					for i in 60 + int(1.2 / (speed * T)):
						await physics_frame
						deep = maxf(deep, Lab.depth_inside(p, v))
					# Which side of the face is the capsule on at the end?
					var local := v.global_transform.affine_inverse() * p.capsule_centre()
					var beyond := local.dot(out) - float(side[2])
					cases += 1
					deepest = maxf(deepest, deep)
					if beyond < Player.RADIUS - TOLERANCE and v.sdf(local) < Player.RADIUS - TOLERANCE:
						passed_through += 1
					if deep > TOLERANCE or not p.alive:
						failures.append("%s %s %.0f m/s %s: %.3f m%s" % [kind, side[0], speed, "driven" if driven else "thrown", deep, "" if p.alive else " dead: " + p.death_reason])
					await lab.clear()
	worst = maxf(worst, deepest)
	check.fact("matrix_cases_%s" % preset.label(), cases)
	check.ok("matrix: %d meetings (5 vehicles, 4 sides, %s m/s, vehicle driven and player thrown): never deeper than %.2f m, never killed" % [cases, str(speeds), TOLERANCE], failures.is_empty(), "deepest %.3f m  %s" % [deepest, str(failures.slice(0, 6))])
	check.ok("matrix: the player always ends outside, on the side it came from", passed_through == 0, str(passed_through))

## From below: the player thrown straight up at the underside of a vehicle
## held in the air. The underside is a ceiling: it stops the rise, nothing more.
func _from_below() -> void:
	var cases := 0
	var deepest := 0.0
	var failures: Array[String] = []
	for kind in KINDS:
		for speed: float in [5.0, 15.0, 30.0, 50.0]:
			_floor()
			var v := _puppet(kind, Transform3D(Basis(), Vector3(0, 4.0, 0)))
			var box := v.hull.aabb
			var under := 4.0 + box.position.y
			var offset := fmod(float(cases) * 0.137, 1.0) * speed * T
			var at := Vector3((fmod(float(cases) * 0.31, 1.0) - 0.5) * 1.2, under - Player.HEIGHT - 0.7 - offset, (fmod(float(cases) * 0.53, 1.0) - 0.5) * box.size.z * 0.7)
			var p := lab.spawn_player(at, 0.0, Vector3.UP * speed)
			var deep := 0.0
			var highest := -INF
			for i in 90:
				await physics_frame
				deep = maxf(deep, Lab.depth_inside(p, v))
				highest = maxf(highest, p.global_position.y + Player.HEIGHT)
			cases += 1
			deepest = maxf(deepest, deep)
			if deep > TOLERANCE or not p.alive or highest > under + 1.2:
				failures.append("%s %.0f m/s: %.3f m, head up to %.2f (underside %.2f)%s" % [kind, speed, deep, highest, under, "" if p.alive else " dead: " + p.death_reason])
			await lab.clear()
	worst = maxf(worst, deepest)
	check.ok("from below: thrown up at every vehicle's underside at 5 to 50 m/s (%d cases): never deeper than %.2f m, never killed, never through" % [cases, TOLERANCE], failures.is_empty(), "deepest %.3f m  %s" % [deepest, str(failures.slice(0, 6))])

## Every vehicle driven into a player who is in the air (falling past its
## side, not standing): thrown, never entered, never killed.
func _airborne() -> void:
	var cases := 0
	var deepest := 0.0
	var thrown := 0
	var failures: Array[String] = []
	for kind in KINDS:
		for side_index in 4:
			for speed: float in [10.0, 25.0, 50.0, 62.0, 68.0, 75.0, 90.0]:
				_floor()
				var v := _puppet(kind, Transform3D(Basis(), Vector3.ZERO))
				var side: Array = _sides(v)[side_index]
				var out: Vector3 = side[1]
				var offset := fmod(float(cases) * 0.137, 1.0) * speed * T
				var along := Vector3(out.z, 0.0, -out.x) * (fmod(float(cases) * 0.31, 1.0) - 0.5) * 1.2
				# In the air when the vehicle arrives: it starts 0.12 s away.
				var p := lab.spawn_player(out * (float(side[2]) + Player.RADIUS + speed * 0.12 + offset) + along + Vector3(0, 1.1, 0))
				var hits := [0]
				p.thrown.connect(func(_by: Object, _speed: float) -> void: hits[0] += 1)
				v.held = out * speed
				var deep := 0.0
				var met_in_air := false
				for i in 80:
					await physics_frame
					deep = maxf(deep, Lab.depth_inside(p, v))
					if hits[0] > 0 and i < 30 and not p.on_ground:
						met_in_air = true
				cases += 1
				thrown += 1 if met_in_air else 0
				deepest = maxf(deepest, deep)
				if deep > TOLERANCE or not p.alive:
					failures.append("%s %s %.0f m/s: %.3f m%s" % [kind, side[0], speed, deep, "" if p.alive else " dead: " + p.death_reason])
				await lab.clear()
	worst = maxf(worst, deepest)
	check.ok("airborne: every vehicle driven into a player in the air, 4 sides, 10 to 90 m/s (%d cases): never deeper than %.2f m, never killed" % [cases, TOLERANCE], failures.is_empty(), "deepest %.3f m  %s" % [deepest, str(failures.slice(0, 6))])
	check.at_least("airborne: the player was met in the air and thrown (cases)", float(thrown), float(cases) * 0.8)

func _tops() -> void:
	var cases := 0
	var deepest := 0.0
	var failures: Array[String] = []
	for kind in KINDS:
		for speed: float in [8.0, 45.0]:
			_floor()
			var v := _puppet(kind, Transform3D(Basis(), Vector3.ZERO), Vector3(0, 0, -25))
			for top: Dictionary in v.hull.tops:
				var x := (float(top.x0) + float(top.x1)) * 0.5
				var z := (float(top.z0) + float(top.z1)) * 0.5
				var y := v.hull.top_height(x, z)
				var p := lab.spawn_player(v.global_transform * Vector3(x, y + 1.0 + fmod(float(cases) * 0.173, 0.4), z), 0.0, Vector3(0, -speed, -25))
				var deep := 0.0
				for i in 50:
					await physics_frame
					deep = maxf(deep, Lab.depth_inside(p, v))
				cases += 1
				deepest = maxf(deepest, deep)
				if deep > TOLERANCE or not p.alive or not p.on_ground or p.ground != v:
					failures.append("%s %s at %.0f m/s: %.3f m, on_ground %s" % [kind, top.name, speed, deep, p.on_ground])
			await lab.clear()
	worst = maxf(worst, deepest)
	check.ok("tops: a fall at 8 and at 45 m/s onto each of the %d walkable tops of a vehicle moving 25 m/s lands on it" % (cases / 2), failures.is_empty(), "deepest %.3f m  %s" % [deepest, str(failures.slice(0, 6))])

# --- 1b. the same meetings with a power fired --------------------------------

const POWER_SPEEDS: Array[float] = [10.0, 25.0, 46.5, 50.0, 78.0]      # 46.5: half as fast again as the first build's fastest traffic (31 m/s); 78 and a dash close at 90
const POWER_CASES: Array[String] = ["air_dash", "nitro", "spring_heels", "jet_burst", "grapple", "stomp"]

## The real ability system on the lab's player, with `power` in hand.
func _abilities(p: Player, power: String) -> Abilities:
	var ab := Abilities.new()
	lab.add_child(ab)
	ab.equip(power if AbilityData.POWERS.has(power) else "air_dash", power if AbilityData.TOOLS.has(power) else "slow_motion")
	ab.bind(p)
	if AbilityData.PICKUPS.has(power):
		ab.give_pickup(power)
	return ab

func _fire(ab: Abilities, power: String) -> bool:
	return ab.press("pickup" if AbilityData.PICKUPS.has(power) else ("tool" if AbilityData.TOOLS.has(power) else "ability"))

func _look_at(p: Player, at: Vector3) -> void:
	var d := (at - (p.global_position + Vector3.UP * p.eye_height())).normalized()
	lab.look(atan2(-d.x, -d.z))
	lab.camera.pitch = asin(d.y)
	p.pitch = lab.camera.pitch

## Every vehicle driven at the player from every side, and the player fires a
## power into the meeting: a dash or a nitro burst straight at the face in the
## air, Spring Heels or Jet Burst off the ground as the face arrives, a grapple
## hooked onto the face, a dive past the roof's edge as it sweeps under.
func _powers() -> void:
	var cases := 0
	var deepest := 0.0
	var failures: Array[String] = []
	var worst_of := {}
	var not_fired: Array[String] = []
	for power in POWER_CASES:
		worst_of[power] = 0.0
		for kind in KINDS:
			for side_index in 4:
				for speed in POWER_SPEEDS:
					_floor()
					var v := _puppet(kind, Transform3D(Basis(), Vector3.ZERO))
					var side: Array = _sides(v)[side_index]
					var out: Vector3 = side[1]
					var reach := float(side[2]) + Player.RADIUS
					var top := v.hull.aabb.end.y
					# A different part of a tick for every case, and not always the middle of the face.
					var offset := fmod(float(cases) * 0.137, 1.0) * speed * T
					var along := Vector3(out.z, 0.0, -out.x) * (fmod(float(cases) * 0.31, 1.0) - 0.5) * 1.2
					var p: Player
					var watch := 90
					match power:
						"air_dash", "nitro":
							p = lab.spawn_player(out * (reach + (speed + 12.0) * 0.1 + offset) + along + Vector3(0, 1.1, 0))
						"spring_heels":
							p = lab.spawn_player(out * (reach + speed * 0.06 + offset) + along)
						"jet_burst":
							p = lab.spawn_player(out * (reach + speed * 0.12 + offset) + along)
						"grapple":
							p = lab.spawn_player(out * (reach + 6.0 + speed * 0.2 + offset) + along)
							watch = 180
						_:
							p = lab.spawn_player(out * (float(side[2]) - 0.2 + speed * 0.07 + offset) + along + Vector3(0, top + 2.0, 0))
					var ab := _abilities(p, power)
					v.held = out * speed
					await physics_frame
					# Aim at the face (the nitro burst a little down, into where the face meets the road).
					_look_at(p, v.global_position + out * float(side[2]) + along + Vector3(0, 0.7 if power == "grapple" else top * 0.3, 0))
					if power == "air_dash" or power == "stomp":
						lab.camera.pitch = 0.0
						p.pitch = 0.0
					var fired := _fire(ab, power)
					var deep := 0.0
					for i in watch:
						await physics_frame
						deep = maxf(deep, Lab.depth_inside(p, v))
					cases += 1
					deepest = maxf(deepest, deep)
					worst_of[power] = snappedf(maxf(float(worst_of[power]), deep), 0.001)
					var what := "%s at %s %s %.0f m/s" % [power, kind, side[0], speed]
					if not fired:
						not_fired.append(what)
					if deep > TOLERANCE or not p.alive:
						failures.append("%s: %.3f m%s" % [what, deep, "" if p.alive else " dead: " + p.death_reason])
					await lab.clear()
	worst = maxf(worst, deepest)
	check.fact("power_cases", cases)
	check.fact("power_worst_depth_m", worst_of)
	check.ok("powers: %d meetings (6 powers, 5 vehicles, 4 sides, vehicle driven at %s m/s, the dash and the nitro burst adding their own 12 and 11) with the power fired into them: never deeper than %.2f m, never killed" % [cases, str(POWER_SPEEDS), TOLERANCE],
		failures.is_empty(), "deepest %.3f m  %s" % [deepest, str(failures.slice(0, 8))])
	check.ok("powers: the power was fired in every one of them", not_fired.is_empty(), "%d not: %s" % [not_fired.size(), str(not_fired.slice(0, 6))])

## A Stomp dive onto each walkable top of a vehicle moving at 25 and at 37.5
## m/s: it lands there, bounces, and comes down on the same vehicle.
func _power_tops() -> void:
	var cases := 0
	var deepest := 0.0
	var failures: Array[String] = []
	for kind in KINDS:
		for speed: float in [25.0, 37.5]:
			_floor()
			var vel := Vector3(0, 0, -speed)
			var v := _puppet(kind, Transform3D(Basis(), Vector3.ZERO), vel)
			for top: Dictionary in v.hull.tops:
				var x := (float(top.x0) + float(top.x1)) * 0.5
				var z := (float(top.z0) + float(top.z1)) * 0.5
				var y := v.hull.top_height(x, z)
				var p := lab.spawn_player(v.global_transform * Vector3(x, y + 3.0 + fmod(float(cases) * 0.173, 0.4), z), 0.0, vel)
				var ab := _abilities(p, "stomp")
				var landings: Array = []
				p.stomped.connect(func(surface: Object, _fall: float) -> void: landings.append(surface))
				await physics_frame
				var fired := _fire(ab, "stomp")
				var deep := 0.0
				var fastest_fall := 0.0
				for i in 220:
					await physics_frame
					deep = maxf(deep, Lab.depth_inside(p, v))
					fastest_fall = maxf(fastest_fall, -p.linear_velocity.y)
					if landings.size() == 1 and p.on_ground:
						break
				cases += 1
				deepest = maxf(deepest, deep)
				if deep > TOLERANCE or not p.alive or not fired or landings != [v] or fastest_fall < 30.0 or not p.on_ground or p.ground != v:
					failures.append("%s %s at %.1f m/s: %.3f m, fired %s, dive %.0f m/s, stomped %d, on it %s" % [kind, top.name, speed, deep, fired, fastest_fall, landings.size(), p.on_ground and p.ground == v])
				ab.free()
			await lab.clear()
	worst = maxf(worst, deepest)
	check.ok("powers: a Stomp dive at 30 m/s onto each of the %d walkable tops of a vehicle moving 25 and 37.5 m/s lands on it, bounces, and lands on it again" % (cases / 2), failures.is_empty(), "deepest %.3f m  %s" % [deepest, str(failures.slice(0, 6))])

## Spring Heels and Jet Burst fired under every vehicle's underside: a ceiling
## stops the rise, nothing more.
func _powers_from_below() -> void:
	var cases := 0
	var deepest := 0.0
	var failures: Array[String] = []
	for power: String in ["spring_heels", "jet_burst"]:
		for kind in KINDS:
			for gap: float in [0.3, 1.5]:
				_floor()
				var box := Hull.of(kind).aabb
				var under := Player.HEIGHT + gap
				var v := _puppet(kind, Transform3D(Basis(), Vector3(0, under - box.position.y, 0)))
				var p := lab.spawn_player(Vector3((fmod(float(cases) * 0.31, 1.0) - 0.5) * 1.2, 0, (fmod(float(cases) * 0.53, 1.0) - 0.5) * box.size.z * 0.7))
				var ab := _abilities(p, power)
				await lab.ticks(3)
				var fired := _fire(ab, power)
				var deep := 0.0
				var highest := -INF
				for i in 200:
					await physics_frame
					deep = maxf(deep, Lab.depth_inside(p, v))
					highest = maxf(highest, p.global_position.y + p.capsule_height())
				cases += 1
				deepest = maxf(deepest, deep)
				if deep > TOLERANCE or not p.alive or not fired or highest > under + TOLERANCE:
					failures.append("%s under %s, %.1f m of headroom: %.3f m, head up to %.2f (underside %.2f)%s" % [power, kind, gap, deep, highest, under, "" if p.alive else " dead: " + p.death_reason])
				await lab.clear()
	worst = maxf(worst, deepest)
	check.ok("powers: Spring Heels and Jet Burst fired under every vehicle's underside (%d cases): never deeper than %.2f m, never killed, never through" % [cases, TOLERANCE], failures.is_empty(), "deepest %.3f m  %s" % [deepest, str(failures.slice(0, 6))])

# --- 2. the critique's fixtures ---------------------------------------------

func _thin_plate() -> void:
	var failures: Array[String] = []
	var deepest := 0.0
	for speed: float in [10.0, 30.0, 50.0, 58.0]:
		for moving: bool in [true, false]:
			for offset: float in [0.0, 0.11, 0.23]:
				_floor()
				var plate: Node3D
				var p: Player
				if moving:
					plate = lab.sled(Vector3(0, 3.2, -5.0 - offset), Vector3(4, 3.0, 0.1), Vector3(0, 0, speed), 3000.0, Layers.HAZARDS)
					p = lab.spawn_player(Vector3.ZERO)
				else:
					plate = lab.floor_box(Vector3(0, 3.2, 5.0 + offset), Vector3(4, 3.0, 0.1), Layers.HAZARDS)
					p = lab.spawn_player(Vector3(0, 0.6, 0), 0.0, Vector3(0, 0, speed))
				var deep := 0.0
				for i in 80:
					await physics_frame
					deep = maxf(deep, Lab.depth_inside(p, plate))
				deepest = maxf(deepest, deep)
				# The plate started on the -Z side (moving) or +Z side (static) of the player.
				var right_side := p.global_position.z > plate.global_position.z if moving else p.global_position.z < plate.global_position.z
				if deep > TOLERANCE or not right_side or not p.alive:
					failures.append("%.0f m/s %s +%.2f: %.3f m, right side %s" % [speed, "plate moving" if moving else "player thrown", offset, deep, right_side])
				await lab.clear()
	worst = maxf(worst, deepest)
	check.ok("thin obstacle (0.1 m plate, 10 to 58 m/s, either one moving): never passed through, the player stays on the side it met", failures.is_empty(), "deepest %.3f m  %s" % [deepest, str(failures)])

func _spinning_trailer() -> void:
	var failures: Array[String] = []
	var deepest := 0.0
	for kind: String in ["carrier", "flatbed", "tanker"]:
		for spin: float in [1.0, 2.5, 4.0]:
			_floor()
			var v := _puppet(kind, Transform3D(Basis(), Vector3.ZERO), Vector3.ZERO, Vector3(0, spin, 0))
			# Stand where the rear corner sweeps through.
			var reach := Vector2(v.hull.aabb.end.x, v.hull.aabb.end.z).length()
			var p := lab.spawn_player(Vector3(reach - 0.6, 0, 0.0).rotated(Vector3.UP, 2.0))
			var deep := 0.0
			var thrown := [false]
			p.thrown.connect(func(_by: Object, _s: float) -> void: thrown[0] = true)
			for i in 240:
				await physics_frame
				deep = maxf(deep, Lab.depth_inside(p, v))
			deepest = maxf(deepest, deep)
			if deep > TOLERANCE or not p.alive or not thrown[0]:
				failures.append("%s at %.1f rad/s (corner %.0f m/s): %.3f m, thrown %s, alive %s" % [kind, spin, spin * reach, deep, thrown[0], p.alive])
			await lab.clear()
	worst = maxf(worst, deepest)
	check.ok("spinning trailer corner (corner speed up to about 40 m/s): the player is thrown clear, never inside", failures.is_empty(), "deepest %.3f m  %s" % [deepest, str(failures)])

func _squeeze() -> void:
	# A real crush: two vans closing sideways on a player with no way out.
	_floor()
	lab.floor_box(Vector3(0, 6, -6.2), Vector3(12, 6, 1))                   # walls at both ends: nowhere to be pushed to
	lab.floor_box(Vector3(0, 6, 6.2), Vector3(12, 6, 1))
	var left := _puppet("van", Transform3D(Basis(), Vector3(-3.0, 0, 0)), Vector3(1.5, 0, 0))
	var right := _puppet("van", Transform3D(Basis(), Vector3(3.0, 0, 0)), Vector3(-1.5, 0, 0))
	var p := lab.spawn_player(Vector3(0, 0, 0.8))
	var deep_alive := 0.0
	for i in 400:
		await physics_frame
		if p.alive:
			deep_alive = maxf(deep_alive, maxf(Lab.depth_inside(p, left), Lab.depth_inside(p, right)))
		elif left.held != Vector3.ZERO:
			left.held = Vector3.ZERO
			right.held = Vector3.ZERO
	check.ok("squeeze: two trucks closing with no room left is a crush", not p.alive and p.death_reason == "crushed", p.death_reason)
	check.at_most("squeeze: it kills before the capsule's axis is inside either truck (m, radius 0.34)", deep_alive, Player.RADIUS * 0.75)
	await lab.clear()
	# Room to stand between two trucks passing each other is not a crush.
	_floor()
	var a := _puppet("carrier", Transform3D(Basis(), Vector3(-1.75, 0, 30)), Vector3(0, 0, -20))
	var b := _puppet("tanker", Transform3D(Basis(), Vector3(1.75, 0, -30)), Vector3(0, 0, 20))
	p = lab.spawn_player(Vector3(0, 0, 0))
	var deep := 0.0
	for i in 400:
		await physics_frame
		deep = maxf(deep, maxf(Lab.depth_inside(p, a), Lab.depth_inside(p, b)))
	worst = maxf(worst, deep)
	check.ok("squeeze: standing in a 1 m gap while two trucks pass on both sides is survived untouched", p.alive and deep <= TOLERANCE and lab.hspeed() < 0.5, "depth %.3f alive %s speed %.2f" % [deep, p.alive, lab.hspeed()])
	await lab.clear()
	# A roof seam: two vans nose to tail, run back and forth across the joint.
	_floor()
	var vel := Vector3(0, 0, -22)
	var lead := _puppet("van", Transform3D(Basis(), Vector3(0, 0, 0)), vel)
	var tail := _puppet("van", Transform3D(Basis(), Vector3(0, 0, 7.12)), vel)     # the two cargo boxes' roofs meet with a 0.06 m joint... cab to box
	p = lab.spawn_player(tail.global_transform * Vector3(0, 3.21, 1.0), 0.0, vel)
	deep = 0.0
	var slowest := INF
	var crossings := 0
	var was_on: Object = null
	await lab.ticks(10)
	for i in 900:
		await physics_frame
		var rel_z := p.global_position.z - lead.global_position.z
		if rel_z > 9.0:
			lab.release("move_back")
			lab.hold("move_forward")
		elif rel_z < 0.0:
			lab.release("move_forward")
			lab.hold("move_back")
		elif i == 0:
			lab.hold("move_forward")
		if p.on_ground and p.ground != was_on and was_on != null:
			crossings += 1
		if p.on_ground:
			was_on = p.ground
		deep = maxf(deep, maxf(Lab.depth_inside(p, lead), Lab.depth_inside(p, tail)))
	worst = maxf(worst, deep)
	check.ok("roof seam: running back and forth over the joint between two roofs never kills and never sinks in", p.alive and deep <= TOLERANCE and crossings >= 4, "alive %s (%s) depth %.3f crossings %d" % [p.alive, p.death_reason, deep, crossings])
	await lab.clear()

func _gantry() -> void:
	for sliding: bool in [false, true]:
		_floor()
		var vel := Vector3(0, 0, -20)
		var v := _puppet("carrier", Transform3D(Basis(), Vector3(0, 0, 40)), vel)
		# A beam across the road: 1.2 m above the carrier's upper deck (3.8 m).
		var beam := lab.floor_box(Vector3(0, 6.0, 0), Vector3(14, 1.0, 1.0), Layers.HAZARDS)
		var p := lab.spawn_player(v.global_transform * Vector3(0, 3.81, -4.0), 0.0, vel)
		var thrown := [false]
		p.thrown.connect(func(_by: Object, _s: float) -> void: thrown[0] = true)
		if sliding:
			# Run forward on the deck and slide under the beam.
			lab.hold("move_forward")
		var deep := 0.0
		for i in 300:
			await physics_frame
			if sliding and p.global_position.z < 8.0 and p.global_position.z > -3.0:
				lab.hold("slide")
			elif sliding:
				lab.release("slide")
			deep = maxf(deep, maxf(Lab.depth_inside(p, beam), Lab.depth_inside(p, v)))
		worst = maxf(worst, deep)
		if sliding:
			check.ok("gantry 1.2 m above a moving deck: a slide goes under it and stays on the truck", p.alive and deep <= TOLERANCE and p.global_position.z < -20.0 and not thrown[0], "depth %.3f z %.1f thrown %s" % [deep, p.global_position.z, thrown[0]])
		else:
			check.ok("gantry met standing on a deck at 20 m/s: knocked back along the truck, not killed, never inside", p.alive and deep <= TOLERANCE and p.global_position.z > -2.0, "depth %.3f alive %s (%s) z %.1f" % [deep, p.alive, p.death_reason, p.global_position.z])
		await lab.clear()

func _turning_roof() -> void:
	# A carrier driven round a 60 m circle at 20 m/s (6.7 m/s² sideways), the
	# player idle on its deck for 10 s, then running along it.
	_floor()
	var radius := 60.0
	var speed := 20.0
	var v := _puppet("carrier", Transform3D(Basis(), Vector3(radius, 0, 0)), Vector3(0, 0, -speed), Vector3(0, speed / radius, 0))
	var p := lab.spawn_player(v.global_transform * Vector3(0.4, 3.81, -3.0), 0.0, Vector3(0, 0, -speed))
	await lab.ticks(20)
	var start := v.global_transform.affine_inverse() * p.global_position
	var detached := 0
	var deep := 0.0
	for i in 1200:
		await physics_frame
		# The puppet's velocity turns with it.
		v.held = -v.global_transform.basis.z * speed
		if not p.on_ground or p.ground != v:
			detached += 1
		deep = maxf(deep, Lab.depth_inside(p, v))
	var drift := ((v.global_transform.affine_inverse() * p.global_position) - start).length()
	worst = maxf(worst, deep)
	check.at_most("turning roof: an idle player's feet drift in 10 s (m)", drift, 0.05)
	check.ok("turning roof: never detached, never sunk in", detached == 0 and deep <= TOLERANCE, "detached ticks %d depth %.3f" % [detached, deep])
	await lab.clear()

# --- 3. the random bot in the real game -------------------------------------

## A random view can miss every anchor. Give the grapple loadout a
## deliberate opening shot, then keep measuring the pull under random input.
func _aim_hook(game: Game, p: Player) -> void:
	var anchor := game.start_vehicle
	for v in game.traffic.vehicles:
		if v != anchor and is_instance_valid(v) and v.global_position.distance_to(p.global_position) < 25.0:
			anchor = v
			break
	var aim := (anchor.to_global(anchor.hull.aabb.get_center()) - game.abilities.eye()).normalized()
	var yaw := p.yaw
	var pitch := p.pitch
	p.yaw = atan2(-aim.x, -aim.z)
	p.pitch = asin(aim.y)
	game.abilities.press("ability")
	p.yaw = yaw
	p.pitch = pitch

func _random_bot() -> void:
	var game: Game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await physics_frame
	var seconds := 1200.0 if full else 200.0
	var plan: Array = []                  # [track, road made safe, loadout ({}: the bot does not touch the powers)]
	for id in Tracks.IDS:
		plan.append([id, false, {}])
		plan.append([id, true, {}])
	var loadouts := [["air_dash", "stomp"], ["spring_heels", "pulse_launcher"], ["jet_burst", "slow_motion"], ["grapple", "truck_call"], ["air_dash", "airbag"], ["grapple", "stomp"]]
	for id in Tracks.IDS:
		for safe: bool in [false, true]:
			var l: Array = loadouts[(plan.size() - Tracks.IDS.size() * 2) % loadouts.size()]
			plan.append([id, safe, {"ability": l[0], "tool": l[1]}])
	var power_uses := {}
	var presets_run := {}
	game.abilities.used.connect(func(_slot: String, id: String) -> void: power_uses[id] = int(power_uses.get(id, 0)) + 1)
	var ticks_each := int(seconds / T / float(plan.size()))
	var total := 0
	var deepest := 0.0
	var crushes := 0
	var eye_closest := INF
	var eye_where := ""
	var attempts := 0
	var failures: Array[String] = []
	var run_seed := 1
	for entry: Array in plan:
		var safe_road: bool = entry[1]
		var with_powers := not (entry[2] as Dictionary).is_empty()
		game.loadout_override = entry[2]
		Tuning.shared().apply_preset(Tuning.ORDER[(Tuning.ORDER.size() - 1 + run_seed) % Tuning.ORDER.size()])      # each run on the next preset
		presets_run[Tuning.shared().label()] = int(presets_run.get(Tuning.shared().label(), 0)) + 1
		game.load_track(entry[0])
		game.set_bot("random", run_seed)
		(game.bot as RandomBot).powers = with_powers
		run_seed += 1
		var first_attempt := game.attempts
		var pending_tick := -1              # a depth over tolerance that only a crush may explain, within a few ticks
		var pending := ""
		for i in ticks_each:
			await physics_frame
			total += 1
			var p := game.player
			if not is_instance_valid(p):
				continue
			if i == 4 and game.abilities.ability == "grapple":
				_aim_hook(game, p)
			if with_powers and i % 240 == 120:
				game.abilities.give_pickup(["nitro", "shield", "coin_magnet", "freeze"][(i / 240) % 4])     # the slot is kept busy too
			if safe_road and game.road.body.collision_layer != Layers.STATIC_SAFE:
				game.road.body.collision_layer = Layers.STATIC_SAFE     # traffic may run the player down; the fall into a gap still kills
			if p.collision_layer != Layers.PLAYER or p.collision_mask != Layers.PLAYER_MASK or (p.get_node("Capsule") as CollisionShape3D).disabled:
				failures.append("track %s tick %d: the player's collision was switched off" % [entry[0], i])
			if not p.alive and p.death_reason == "crushed":
				crushes += 1 if pending_tick >= 0 else 0
				pending_tick = -1
				continue
			var deep := 0.0
			var who := ""
			var eye := INF
			var eye_body := ""
			for body: Node3D in _nearby(game, p):
				var d := Lab.depth_inside(p, body)
				if d > deep:
					deep = d
					who = String(body.name)
				# The eye at this tick: the camera's offset from the feet, on the body's position now
				# (the camera node itself is placed between two ticks, as everything drawn is).
				var e := Lab.body_sdf(body, body.global_transform.affine_inverse() * (p.global_position + game.camera.eye_offset))
				if e < eye:
					eye = e
					eye_body = String(body.name)
			if p.alive and eye < eye_closest:
				eye_closest = eye
				eye_where = "track %s%s seed %d tick %d: eye %.3f m from %s; feet %s eye %s; ground %s, crouched %s, sliding %s, thrown %.2f, capsule depth %.3f" % [
					entry[0], " safe road" if safe_road else "", run_seed - 1, i, eye, eye_body, str(p.global_position.snappedf(0.01)), str((p.global_position + game.camera.eye_offset).snappedf(0.01)),
					str(p.on_ground), str(p.crouched), str(p.sliding), p.thrown_time, deep]
			if deep <= TOLERANCE:
				deepest = maxf(deepest, deep)
			elif pending_tick < 0:
				pending_tick = i
				pending = "track %s%s seed %d tick %d: %.3f m inside %s (alive %s)" % [entry[0], " safe road" if safe_road else "", run_seed - 1, i, deep, who, p.alive]
			if pending_tick >= 0 and i - pending_tick > 6:
				failures.append(pending)
				pending_tick = -1
			if deep >= Player.RADIUS:
				failures.append("track %s seed %d tick %d: the capsule's axis is inside %s" % [entry[0], run_seed - 1, i, who])
		attempts += game.attempts - first_attempt
	game.set_bot("")
	game.loadout_override = {}
	worst = maxf(worst, deepest)
	check.fact("bot_game_seconds", snappedf(float(total) * T, 0.1))
	check.fact("bot_attempts", attempts)
	check.fact("bot_runs_per_preset", presets_run)
	check.ok("random bot: its runs took turns on every movement preset", presets_run.size() == Tuning.ORDER.size(), str(presets_run))
	check.at_least("random bot: game time covered (s)", float(total) * T, seconds - 1.0)
	check.fact("bot_power_uses", power_uses)
	var unused: Array[String] = []
	for id: String in AbilityData.items() + ["nitro", "shield", "coin_magnet", "freeze"]:
		if int(power_uses.get(id, 0)) == 0 and id != "airbag":      # the Airbag goes off only on a deadly touch
			unused.append(id)
	check.ok("random bot: every power, tool and pickup was used in those runs", unused.is_empty(), "never used: %s" % str(unused))
	check.ok("random bot on tracks a, b, c (road deadly, and road safe so traffic runs the player down; then again pressing the powers, tools and pickups of six loadouts): never inside a vehicle, wreck or cargo box", failures.is_empty(), "deepest %.3f m, %d attempts  %s" % [deepest, attempts, str(failures.slice(0, 5))])
	check.fact("bot_crushes", crushes)
	check.at_least("random bot: the camera's eye never comes closer to a solid than its near plane (m, near plane 0.05)", eye_closest, 0.08)
	check.fact("eye_closest_where", eye_where)
	game.queue_free()
	await physics_frame

## Vehicles, wrecks and loose cargo close enough to matter.
func _nearby(game: Game, p: Player) -> Array:
	var out: Array = []
	for v in game.traffic.vehicles:
		if is_instance_valid(v) and v.global_position.distance_squared_to(p.global_position) < 15.0 * 15.0:
			out.append(v)
	for c in get_nodes_in_group("cargo"):
		if (c as Node3D).global_position.distance_squared_to(p.global_position) < 4.0 * 4.0:
			out.append(c)
	return out
