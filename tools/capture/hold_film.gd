## Scripted film of the hold, from the runner's eye, for comparing two builds
## (tools/capture/hold-film.sh runs it under Xvfb with Movie Maker, once per
## scenario and build, and joins the pairs side by side).
##
##   godot --path <project> --fixed-fps 30 --write-movie x.avi \
##       --script <this file> -- --scenario=back --label="after: this branch"
##
## The real Game on a straight road with real, driven trucks at 25 m/s, the
## shipped movement preset, and the real input actions pressed by this script
## on counted physics ticks (tests/edge_lab.gd, which both builds have).
## Nothing waits on a clock and nothing is random; the same keys on the same
## ticks in every build. Every picture says that it is scripted, which build
## it is, and what is pressed.
##
##   back   a jump from a van that falls short of the double trailer ahead:
##          W held, jump at the van's front edge, jump again PRESS seconds
##          after the trailer's back is touched
##   side   a van with a double trailer ahead in the lane on each side: W
##          held, looking a little to one side, jump at the van's front
##          edge; PRESS seconds after that trailer's side is touched, the key
##          away from it and jump; PRESS seconds after the next trailer's
##          side is touched, jump again (the key now points at that trailer)
##
## Prints one "FILM ..." line per step and "FILM_RESULT {...}" at the end
## (lead_frames: frames drawn before the scenario begins, frames: of it; alive, on, on_target,
## fired, touched_below; TA_FILM_TRACE=1 adds the runner's place every 4 ticks). It
## reads only what the first build of the controller already had, so the same
## file films an older checkout.
extends SceneTree

const SPEED := 25.0
const PRESS := 54                   # physics ticks from the touch to the press: 0.45 s, a person's reaction with time to spare
const BACK_GAP := 7.25              # metres from the van's nose to the trailer's back
const DOUBLE_REAR := 11.94          # metres from a double trailer's middle to its back
const VAN_HALF := 3.5
const SIDE_GAP := 3.0               # metres from the van's nose to the backs of the two trailers ahead
const SIDE_YAW := 0.168             # radians the runner looks aside of straight ahead as he runs off the van

var lab: EdgeLab
var caption: Label
var build := ""
var result := {}

func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			args[a.substr(2, a.find("=") - 2)] = a.substr(a.find("=") + 1)
	build = String(args.get("label", ""))
	var scenario := String(args.get("scenario", "back"))
	await process_frame
	lab = EdgeLab.make(self, Tuning.DEFAULT)
	_overlay()
	await physics_frame
	match scenario:
		"back": await _back()
		"side": await _side()
		_: push_error("unknown scenario " + scenario)
	result.frames = Engine.get_process_frames() - int(result.get("lead_frames", 0))
	print("FILM_RESULT ", JSON.stringify(result))
	lab.game.queue_free()
	await process_frame
	quit()

func _overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	root.add_child(layer)
	caption = Label.new()
	caption.position = Vector2(24, 20)
	caption.add_theme_font_size_override("font_size", 26)
	caption.add_theme_color_override("font_color", Color(1, 1, 1))
	caption.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	caption.add_theme_constant_override("outline_size", 8)
	layer.add_child(caption)

func _say(text: String) -> void:
	if not result.has("lead_frames"):
		result.lead_frames = Engine.get_process_frames()   # drawn before the scenario begins, for cutting the movie
	caption.text = "SCRIPTED, %s\n%s" % [build, text]
	print("FILM ", text)

## TA_FILM_TRACE=1: one line per fourth tick, relative to a truck.
func _trace(i: int, truck: Vehicle) -> void:
	if OS.get_environment("TA_FILM_TRACE") == "" or i % 4 != 0:
		return
	var p := lab.game.player
	print("TRACE %d local %s rel_v %s ground %s hold %s" % [i, str(lab.local(truck).snappedf(0.01)), str(lab.relative_velocity(truck).snappedf(0.1)),
		String((p.ground as Node).name) if p.on_ground and p.ground is Node else "-", str(_held())])

func _held() -> bool:
	return bool(lab.game.player.get("face_hold")) if lab.game.player.get("face_hold") != null else false

## Plays on after the scenario's last key until the runner has stood for a
## second or has been dead for one, and notes how it ended.
func _finish(target: Vehicle) -> void:
	var p := lab.game.player
	var stood := 0
	var dead := 0
	for i in 600:
		await physics_frame
		_trace(1000 + i, target)
		if not p.alive:
			dead += 1
			if dead == 1:
				_say("dead: " + p.death_reason)
			if dead >= 120:
				break
		elif p.on_ground:
			stood += 1
			if stood == 1:
				lab.release_keys()
				_say("standing on the %s" % (String((p.ground as Vehicle).kind) if p.ground is Vehicle else "?"))
			if stood >= 120:
				break
		else:
			stood = 0
	result.alive = p.alive
	result.on = String((p.ground as Node).name) if p.alive and p.ground is Node else ""
	result.on_target = p.alive and p.ground == target
	result.fired = lab.jumps.duplicate()

func _back() -> void:
	await lab.load_road([EdgeLab.vehicle("van", 1, 300.0, SPEED), EdgeLab.vehicle("double", 1, 300.0 + VAN_HALF + BACK_GAP + DOUBLE_REAR, SPEED)])
	var target: Vehicle = lab.game.traffic.vehicles[1]
	var p := lab.game.player
	var roof_y := 4.0
	var back := target.hull.aabb.end.z + Player.RADIUS + 0.08
	lab.look(lab.yaw_out("front"))
	_say("on a van at 25 m/s; a double trailer ahead, too far for the jump")
	await lab.ticks(120)
	var top := lab.top_named("")
	lab.key("forward", true)
	_say("W held")
	var jumped := false
	var touch := -1
	for i in 900:
		await physics_frame
		_trace(i, target)
		if not p.alive:
			break
		if not jumped and lab.to_edge("front", top) <= 0.1 and p.on_ground:
			jumped = true
			lab.key("jump", true)
			_say("W held, jump at the van's edge")
		elif jumped and touch < 0 and i % 3 == 0:
			lab.key("jump", false)
		if jumped and touch < 0 and not p.on_ground and lab.local(target).z <= back:
			touch = i
			result.touched_below = snappedf(roof_y - lab.local(target).y, 0.01)
			_say("W held: the trailer's back, %.1f m under its roof%s" % [float(result.touched_below), " (caught: holding)" if _held() else ""])
		if touch >= 0 and i == touch + 24 and _held():
			_say("W held: holding the trailer's back, riding with it, sliding down slowly")
		if touch >= 0 and i - touch >= PRESS:
			lab.key("jump", true)
			_say("W held, jump pressed %.2f s after the touch" % (float(PRESS) / 120.0))
			await lab.ticks(4)
			lab.key("jump", false)
			break
	await _finish(target)

func _side() -> void:
	# A van in the middle lane; ahead of it a double trailer in the lane on each side, the lane between them empty.
	var ahead := 300.0 + VAN_HALF + SIDE_GAP + DOUBLE_REAR
	await lab.load_road([EdgeLab.vehicle("van", 1, 300.0, SPEED), EdgeLab.vehicle("double", 2, ahead, SPEED), EdgeLab.vehicle("double", 0, ahead, SPEED)])
	var first: Vehicle = lab.game.traffic.vehicles[1]
	var next: Vehicle = lab.game.traffic.vehicles[2]
	var p := lab.game.player
	var right := (lab.mine.global_transform.affine_inverse() * first.global_position).x > 0.0
	var away := "left" if right else "right"
	var away_key := "A" if right else "D"
	var side := first.hull.aabb.size.x * 0.5 + Player.RADIUS + 0.08
	var front := lab.yaw_out("front")
	lab.look(front + (-SIDE_YAW if right else SIDE_YAW))
	_say("on a van at 25 m/s; two double trailers ahead, one in the lane on each side")
	await lab.ticks(120)
	var top := lab.top_named("")
	lab.key("forward", true)
	_say("W held, looking at the side of the trailer on the %s" % ("right" if right else "left"))
	var jumped := false
	var touch := -1
	for i in 900:
		await physics_frame
		_trace(i, first)
		if not p.alive:
			break
		if not jumped and lab.to_edge("front", top) <= 0.1 and p.on_ground:
			jumped = true
			lab.key("jump", true)
			_say("W held, jump at the van's edge")
		elif jumped and touch < 0 and i % 3 == 0:
			lab.key("jump", false)
		if jumped and touch < 0 and not p.on_ground and absf(lab.local(first).x) <= side:
			touch = i
			result.touched_below = snappedf(4.0 - lab.local(first).y, 0.01)
			lab.look(front)
			_say("W held: the trailer's side, %.1f m under its roof%s" % [float(result.touched_below), " (caught: holding)" if _held() else ""])
		if touch >= 0 and i == touch + 24 and _held():
			_say("W held: holding the trailer's side, riding with it, sliding down slowly")
		if touch >= 0 and i - touch >= PRESS:
			lab.key("forward", false)
			lab.key(away, true)
			lab.key("jump", true)
			_say("%s (away from the trailer) and jump, %.2f s after the touch" % [away_key, float(PRESS) / 120.0])
			await lab.ticks(4)
			lab.key("jump", false)
			break
	# Across the empty lane, the key still held: now it points at the next trailer.
	touch = -1
	for i in 600:
		await physics_frame
		_trace(500 + i, next)
		if not p.alive or p.on_ground:
			break
		if touch < 0 and absf(lab.local(next).x) <= side:
			touch = i
			result.next_below = snappedf(4.0 - lab.local(next).y, 0.01)
			_say("%s held: the next trailer's side, %.1f m under its roof" % [away_key, float(result.next_below)])
		if touch >= 0 and i == touch + 12:
			result.next_held = _held()
			if _held():
				_say("%s held: holding the next trailer's side, riding with it" % away_key)
		if touch >= 0 and i - touch >= PRESS:
			lab.key("jump", true)
			_say("%s held (toward this trailer now), jump pressed %.2f s after the touch" % [away_key, float(PRESS) / 120.0])
			await lab.ticks(4)
			lab.key("jump", false)
			break
	await _finish(next)
