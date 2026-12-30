## Greybox only. Gold always means cargo, cyan means delivery, red means
## danger. All cues use the fight's clock so pause and retry agree with play.
class_name ArenaView
extends Node3D

const GOLD := Color("ffbc26")
const BLUE := Color("00eaff")
const AMBER := Color("ff7426")
const RED := Color("ff304d")
const STEEL := Color("394254")
const PALE := Color("99a5b8")

class FightPanel extends HudBox:
	var fight: ArenaFight
	func _init() -> void:
		super("score", END, START)
	func measure() -> Vector2:
		return Vector2(210, 93) * r
	func _paint() -> void:
		if not fight:
			return
		HudLayout.draw_plate(self, Rect2(Vector2.ZERO, size), BLUE, "right", r)
		var title := "FLYWHEEL    %d / %d" % [fight.stage + 1, fight.arena.stages.size()]
		HudLayout.draw_text(self, Vector2(12, 7)*r, title, px(19), HudLayout.INK, HudLayout.bold())
		_meter(35, int(fight.spec().hp), fight.hp, RED)
		HudLayout.draw_text(self, Vector2(12, 48)*r, "SHELLS  %d/%d" % [fight.cargo, fight.arena.capacity], px(16), GOLD, HudLayout.bold())
		_meter(72, fight.arena.capacity, fight.cargo, GOLD)
		var status := "SHIELD" if fight.shield else "EXPOSED"
		HudLayout.draw_text(self, Vector2(122, 49)*r, status, px(14), BLUE if fight.shield else RED, HudLayout.bold())
	func _meter(y: float, total: int, full: int, colour: Color) -> void:
		var w := 186.0 / total
		for i in total:
			draw_rect(Rect2(Vector2(12 + w*i, y)*r, Vector2(w-3, 10)*r), colour if i < full else STEEL)

class Alert extends HudBox:
	var title := ""
	var colour := BLUE
	func _init() -> void:
		super("subtitle", MIDDLE, START)
	func measure() -> Vector2:
		if title == "":
			return Vector2.ZERO
		return Vector2(HudLayout.text_width(title, px(19), HudLayout.bold()) + 32*r, 40*r)
	func _paint() -> void:
		HudLayout.draw_plate(self, Rect2(Vector2.ZERO, size), colour, "left", r)
		HudLayout.draw_text(self, Vector2(14, 7)*r, title, px(19), colour, HudLayout.bold(), size.x - 24*r)

var run: ArenaRun
var panel := FightPanel.new()
var alert := Alert.new()
var machine := Node3D.new()
var eye: Node3D
var lens: Node3D
var marks := {}
var warning := Node3D.new()
var shots := Node3D.new()
var message := ""
var until := 0.0
var guard_until := 0.0
var fired_until := 0.0
var last_roof := ""
var guide := Node3D.new()
var label := Label3D.new()
var hot := StandardMaterial3D.new()
var charging := StandardMaterial3D.new()
var victory := 0.0

func build(p_run: ArenaRun) -> void:
	run = p_run
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(panel)
	layer.add_child(alert)
	add_child(machine)
	add_child(warning)
	add_child(shots)
	add_child(guide)
	for signum in [-1, 1]:
		var arrow := _box(guide, Vector3(0.85, 0.17, 0.18), Vector3(0.31*signum, 0, 0), Color.WHITE, true)
		arrow.rotation.z = signum * 0.6
	guide.add_child(label)
	label.position.y = 0.75
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.014
	label.outline_size = 14
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.albedo_color = RED
	charging.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	charging.albedo_color = AMBER
	var radius := run.plan.arena.radius
	machine.position = run.plan.arena.centre
	for i in 8:
		var tower := Node3D.new()
		machine.add_child(tower)
		tower.rotation.y = i * TAU / 8
		_box(tower, Vector3(10, 37, 9), Vector3(0, 3, -11), STEEL)
		_box(tower, Vector3(10, 2, 9.4), Vector3(0, 15, -11), PALE)
		_box(tower, Vector3(8, 8, 8), Vector3(0, 24, -11), PALE)
		_box(tower, Vector3(3, 4, radius*0.43), Vector3(0, 10, -radius*0.51), STEEL)
		_box(tower, Vector3(6, 9, 6), Vector3(0, 11, -radius*0.72), PALE)
		_box(tower, Vector3(4, 1, 6.2), Vector3(0, 10, -radius*0.72), STEEL)
	_box(machine, Vector3(19, 65, 19), Vector3(0, 6, 0), STEEL)
	eye = _box(machine, Vector3(11, 10, 8), Vector3(radius*0.78, 13, 0), STEEL)
	_box(eye, Vector3(10, 8, 1), Vector3(0, 0, 4), PALE)
	lens = _box(eye, Vector3(8, 6, 1), Vector3(0, 0, 5), Color("996cff"), true)
	_box(lens, Vector3(4, 4, 1), Vector3(0, 0, 0.5), Color.WHITE, true)
	_box(lens, Vector3(2, 2, 1), Vector3(0, 0, 1), STEEL)
	eye.rotation.x = 0.2
	_box(machine, Vector3(radius*0.5, 5, 5), Vector3(radius*0.52, 13, 0), STEEL)
	# A moving rhythm against which to judge speed on the open edge.
	for i in 64:
		var f := run.road.frame(run.plan.path.length*i/64.0, run.road.half_width())
		_box(self, Vector3(0.25, 1.0, 0.25), f.origin, PALE)
		_box(self, Vector3(0.28, 0.2, 0.28), f.origin + Vector3.UP*0.55, PALE)

func reset() -> void:
	panel.fight = run.fight
	marks.clear()
	for node in [shots, warning]:
		for c in node.get_children():
			c.free()
	victory = 0
	fired_until = 0
	guard_until = 0
	last_roof = run.fight.spec().start
	guide.hide()
	machine.position = run.plan.arena.centre
	machine.rotation.y = run.plan.path.heading(run.plan.arena.roofs[run.fight.spec().start].s) + 0.78
	notice("LAND ON GOLD   /   TAKE A SHELL")

func decorate(v: Vehicle, key: String) -> void:
	var mount := Node3D.new()
	v.add_child(mount)
	mount.position = ArenaRun.roof_centre(v)
	marks[key] = mount
	var caution := Node3D.new()
	caution.name = "Caution"
	mount.add_child(caution)
	caution.hide()
	for z in [-2, -1, 0, 1, 2]:
		for side in [-1, 1]:
			var stripe := _box(caution, Vector3(1.35, 0.08, 0.24), Vector3(0.56*side, 0.14, z), AMBER, true)
			stripe.rotation.y = -0.42 * side
	var dock := run.plan.arena.targets.has(key)
	var item := run.plan.arena.items.has(key)
	var colour := BLUE if dock else (GOLD if item else PALE)
	for side in [-1, 1]:
		_box(mount, Vector3(0.13, 0.09, 5), Vector3(side*1.17, 0.05, 0), colour, true)
	_box(mount, Vector3(2.5, 0.3, 0.12), Vector3(0, -0.15, 2.6), colour, true)
	if item:
		var shell := _box(mount, Vector3(0.54, 0.95, 0.54), Vector3(0, 1.2, 0), GOLD, true)
		shell.name = "Shell"
		_box(shell, Vector3(1, 0.2, 1), Vector3(0, -0.6, 0), GOLD, true)
		_box(shell, Vector3(0.52, 0.32, 0.52), Vector3(0, 0.7, 0), Color.WHITE, true)
	if dock:
		_box(mount, Vector3(1.6, 0.6, 1.3), Vector3(-0.8, 0.25, -3.75), STEEL)
		_box(mount, Vector3(0.6, 0.6, 2.8), Vector3(-1.55, 0.8, -4.45), BLUE, true).rotation = Vector3(0.55, 0.85, 0)
		var sign := Label3D.new()
		mount.add_child(sign)
		sign.text = "CANNON"
		sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sign.position = Vector3(0, 3, -2.5)
		sign.pixel_size = 0.022
		sign.modulate = BLUE
		sign.outline_size = 12
		sign.name = "Sign"
		sign.visible = false

func strip(key: String) -> void:
	if is_instance_valid(marks.get(key)):
		marks[key].queue_free()
	marks.erase(key)

func notice(text: String) -> void:
	message = text
	until = run.fight.time + 1.6
	alert.title = text
	alert.colour = BLUE

func volley(v: Vehicle, count: int) -> void:
	fired_until = run.fight.time + 0.6
	sound("pulse_fire")
	var bonus := "    +    SHIELD" if count >= run.fight.arena.recharge else ""
	notice("CANNON    /    %d HIT%s%s" % [count, "S" if count > 1 else "", bonus])
	for i in count:
		var bolt := _box(shots, Vector3.ONE*0.85, Vector3.ZERO, GOLD, true)
		bolt.set_meta("launch", run.fight.time + 0.1*i)
		bolt.set_meta("from", v.to_global(Vector3(-1.6, 5, -4)))

func sound(id: String) -> void:
	if run._game is Game:
		(run._game as Game).feel.audio.play(id)

func impact(blocked: bool) -> void:
	if blocked:
		guard_until = run.fight.time + 1.3
	sound("shield_block" if blocked else "explosion")
	var g := run._game as Game
	g.camera.add_shake(0.26)

func update_world(roof: String) -> void:
	var f := run.fight
	if roof != "":
		last_roof = roof
	machine.rotation.y = run.plan.path.heading(run.player_s) + 0.78
	for key: String in marks:
		var mount := marks[key] as Node3D
		if not is_instance_valid(mount):
			continue
		var caution := mount.get_node("Caution") as Node3D
		caution.visible = f.marked.has(key) and f.time < f.due
		var shell := mount.get_node_or_null("Shell") as Node3D
		if shell:
			shell.visible = f.available(key)
			shell.position.y = 1.0 + 0.12*sin(4.0*f.time)
			shell.rotation.y = 3*f.time
		var sign := mount.get_node_or_null("Sign") as Label3D
		if sign:
			var distance := mount.global_position.distance_to(run._player.global_position)
			sign.visible = distance > 9 and distance < 53 and key != f.arena.after(last_roof)
	_point_ahead()
	_warn()
	lens.scale = Vector3.ONE * (1.0 if f.attack == "" else 1.0 + 0.15*sin(f.time*16))
	_animate_shots(f.time)
	_prompt(roof)

func _prompt(roof: String) -> void:
	var f := run.fight
	alert.colour = BLUE
	alert.title = "TAKE GOLD TO A BLUE CANNON" if f.cargo == 0 else "LAND ON BLUE TO FIRE"
	if f.time < until:
		alert.title = message
	if f.attack == "pulse":
		var ahead := f.wave_distance(run.player_s)
		if ahead > -0.5:
			alert.title = "JUMP THE BAR"
			if roof != "" and f.wait_for_bar(run.player_s, roof):
				alert.title = "WAIT FOR THE BAR"
			elif roof != "" and ahead < 46:
				alert.title = "JUMP NOW"
			alert.colour = AMBER if f.time < f.due else RED.lightened(0.25)
	elif f.attack != "" and f.spec().get("fork", false) and f.arena.after(last_roof) == f.last_fork:
		var side := "LEFT" if f.arena.roofs[f.landing(last_roof)].side < 0 else "RIGHT"
		alert.title = "DODGE " + side + ("   /   PRESS" if f.attack == "press" else "   /   LASER")
		alert.colour = AMBER
	elif f.attack != "" and f.marked.has(last_roof) and f.time >= fired_until:
		var t := maxf(0.0, f.due - f.time)
		alert.title = ("LASER   /   LEAVE THIS ROOF" if f.attack == "laser" else "PRESS   /   CLEAR THE STRIPES") + "    %.1f" % t
		alert.colour = AMBER if t > 0 else RED.lightened(0.25)
	if f.time < guard_until:
		alert.title = "SHIELD BROKE   /   FIRE %d TO REFILL" % f.arena.recharge
		alert.colour = GOLD
	if f.leaving.has(roof):
		alert.title = "TRUCK LEAVING   /   JUMP"
		alert.colour = GOLD
	if f.won():
		notice("FLYWHEEL DOWN")

## Offer a landing even while the player learns the first jump. The
## unmarked fork takes priority over a shell under the second press.
func _point_ahead() -> void:
	guide.hide()
	var f := run.fight
	if f.won() or last_roof == "":
		return
	var key := f.landing(last_roof)
	var next := run.body_of(key)
	if next == null or f.marked.has(key) or f.gone.has(key):
		return
	var distance := next.global_position.distance_to(run._player.global_position)
	if distance < 6 or distance > 28:
		return
	var item := f.available(key) and f.cargo < f.arena.capacity
	var dock := f.arena.targets.has(key)
	label.text = "SHELL" if item else ("FIRE" if dock and f.cargo > 0 else "")
	if key != f.arena.after(last_roof):
		label.text = "SAFE"
	label.modulate = GOLD if item else BLUE
	guide.global_transform = next.global_transform.translated_local(ArenaRun.roof_centre(next) + Vector3(0, 2.45 + 0.12*sin(f.time*5), 0))
	guide.show()

func _warn() -> void:
	for i in run.threats.size():
		var part := run.threats[i]
		if warning.get_child_count() <= i:
			_box(warning, Vector3.ONE, Vector3.ZERO, RED, true)
		var n := warning.get_child(i) as MeshInstance3D
		n.show()
		n.global_transform = part.frame.scaled_local(part.size)
		n.material_override = hot if part.active else charging
	for i in range(run.threats.size(), warning.get_child_count()):
		(warning.get_child(i) as Node3D).hide()

func _animate_shots(t: float) -> void:
	for bolt: Node3D in shots.get_children():
		var u := (t - float(bolt.get_meta("launch"))) / 0.34
		bolt.visible = u >= 0
		if u >= 1:
			bolt.queue_free()
			sound("pulse_hit")
			continue
		var start: Vector3 = bolt.get_meta("from")
		bolt.global_position = start.lerp(lens.global_position, u) + Vector3.UP * 3*sin(PI*u)

func _process(dt: float) -> void:
	var game := run._game as Game
	if not game or not run.fight:
		return
	# Leave checkpoint and retry lines in the shared HUD. A voice cue
	# temporarily claims the top slot for its own subtitle.
	alert.visible = game.state != Game.State.DEAD and not game.paused
	alert.slot = "subtitle" if game.feel.audio.narrator.subtitle_text.is_empty() else "notice"
	if run.fight.won() and not game.paused:
		victory += dt
		_animate_shots(run.fight.time + victory)
		if victory > 0.55:
			machine.position.y = move_toward(machine.position.y, -45, dt*36)

func _box(parent: Node, dimensions: Vector3, at: Vector3, colour: Color, bright := false) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	if bright:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat
	n.mesh = mesh
	parent.add_child(n)
	n.position = at
	return n
