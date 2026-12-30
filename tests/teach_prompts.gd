## the first five minutes (src/teach.gd): each move's prompt
## shows at the moment it is first needed, in the player's own bindings, goes
## when the move is done, and never shows again once done. In the contact lab
## (one bus at 25 m/s on the road; the prompts asked for in any level):
##
##   jump         on the roof as the run begins; Space ends it
##   double_jump  coming down short (nothing under the arc); Space ends it
##   dash         then, the double jump spent: Shift ends it
##   (none)       the same fall again: everything is taught
##   climb        hands on the bus's side; the climb ends it
##   slide        on a flatbed's deck at speed, the slide key ends it
## It also shows a rebound key and a toggled slide in the wording, that the
## prompt is not shown with no player, nor recorded on an automated run, and
## that a prompt not answered goes after SHOW_MAX seconds (counted in ticks),
## and that one whose moment passes at once (a landing right after it shows)
## still stays SHOW_MIN seconds, long enough to read.
extends SceneTree

var check := Check.new("teach_prompts")
var lab: ContactLab
var teach: Teach
var taught := GameSettings.new()

func _initialize() -> void:
	await process_frame
	Tuning.pin(Tuning.of(Tuning.DEFAULT))
	lab = ContactLab.open(self)
	InputGlyphs.use(InputGlyphs.KBM)
	await lab.load_target("double", 25.0)
	teach = lab.game.teach
	teach.forced = true
	teach.everywhere = true
	teach.settings = taught
	await _jump()
	await _short()
	await _climb()
	await _slide()
	await _wording()
	await _quiet()
	await _linger()
	lab.release_keys()
	lab.game.queue_free()
	await process_frame
	check.finish(self)

func _jump() -> void:
	var p := await _on_bus()
	await lab.ticks(4)
	check.ok("on the roof as the run begins: %s" % lab.game.hud.prompt_text, teach.showing == "jump" and lab.game.hud.prompt_text == "Press Space to jump to the next roof")
	lab.key("jump", true)
	await lab.ticks(3)
	lab.key("jump", false)
	await lab.ticks(3)
	check.ok("the jump ends it and it is taught", teach.showing == "" and lab.game.hud.prompt_text == "" and taught.taught.has("jump"), "%s %s" % [teach.showing, taught.taught])
	await lab.ticks(90)
	check.ok("...and never shown again (on the next roof either)", _shown("jump") == 1 and p.alive)

func _short() -> void:
	var p := await _falling()
	var shown := await _until(func() -> bool: return teach.showing != "", 60)
	check.ok("coming down short with nothing under the arc: %s" % lab.game.hud.prompt_text, shown and teach.showing == "double_jump" and lab.game.hud.prompt_text == "Press Space again in the air to double jump")
	lab.key("jump", true)
	await lab.ticks(3)
	lab.key("jump", false)
	await lab.ticks(2)
	check.ok("the double jump ends it and is taught", taught.taught.has("double_jump"), str(taught.taught))
	shown = await _until(func() -> bool: return teach.showing == "dash", 60)
	check.ok("then, the double jump spent, the power: %s" % lab.game.hud.prompt_text, shown and lab.game.hud.prompt_text == "Press Shift in the air to dash")
	lab.key("ability", true)
	await lab.ticks(3)
	lab.key("ability", false)
	await lab.ticks(2)
	check.ok("the dash ends it and is taught", teach.showing == "" and taught.taught.has("dash"), str(taught.taught))
	var before := teach.log.size()
	p = await _falling()
	await lab.ticks(60)
	check.ok("the same fall again: no prompt (%d new)" % (teach.log.size() - before), teach.log.size() == before)

func _climb() -> void:
	var seen := []
	var watch := func() -> void:
		if teach.showing != "" and not seen.has(lab.game.hud.prompt_text):
			seen.append(lab.game.hud.prompt_text)
	physics_frame.connect(watch)
	var r := await lab.meet("left", 0.5, 1.2, "climb", 6.0, 0.0, 30)
	physics_frame.disconnect(watch)
	check.ok("hands on the bus's side: %s; the climb ends it (%s, %s)" % [seen, r.hold_end, r.takeoff],
		seen == ["Hold W and press Space to climb up"] and r.takeoff == "climb" and taught.taught.has("climb"), ContactLab.row("double", r))

func _slide() -> void:
	await lab.load_target("flatbed", 25.0)
	teach = lab.game.teach
	teach.forced = true
	teach.everywhere = true
	teach.settings = taught
	lab.game.run_ticks = int((Teach.SLIDE_AFTER + 1.0) * Engine.physics_ticks_per_second)
	var p := await _on_deck(9.0)
	var shown := await _until(func() -> bool: return teach.showing == "slide", 90)
	check.ok("on a deck at speed, after %.0f s of the run: %s" % [Teach.SLIDE_AFTER, lab.game.hud.prompt_text], shown and lab.game.hud.prompt_text == "Hold Ctrl to slide")
	lab.key("slide", true)
	await lab.ticks(6)
	lab.key("slide", false)
	await lab.ticks(2)
	check.ok("the slide ends it and is taught; every move is taught now", p.stats.slides >= 1 and teach.showing == "" and taught.taught.has("slide") and teach.all_taught(), str(taught.taught))

func _wording() -> void:
	check.ok("a gamepad's wording", Teach.wording(InputGlyphs.PAD) == {"jump": "Press A to jump to the next roof", "double_jump": "Press A again in the air to double jump",
		"climb": "Push L-stick up and press A to climb up", "slide": "Hold B to slide", "slide_toggle": "Press B to slide", "dash": "Press X in the air to dash"}, str(Teach.wording(InputGlyphs.PAD)))
	var settings := GameSettings.new()
	Bindings.setup(settings)
	Bindings.set_binding(settings, "jump", "kbm", 0, "key:%d" % KEY_E)
	check.ok("a rebound key is the one named: %s" % Teach.wording(InputGlyphs.KBM).jump, String(Teach.wording(InputGlyphs.KBM).jump) == "Press E to jump to the next roof")
	Bindings.reset_all(settings)
	check.ok("and back: %s" % Teach.wording(InputGlyphs.KBM).jump, String(Teach.wording(InputGlyphs.KBM).jump) == "Press Space to jump to the next roof")

func _quiet() -> void:
	var fresh := GameSettings.new()
	teach.settings = fresh
	teach.forced = false
	lab.game.automated = true
	var before := teach.log.size()
	await _on_deck()
	lab.key("jump", true)
	await lab.ticks(3)
	lab.key("jump", false)
	await lab.ticks(30)
	check.ok("an automated run, not forced: no prompt and nothing recorded", teach.log.size() == before and fresh.taught.is_empty(), str(fresh.taught))
	lab.game.automated = false
	teach.forced = true
	lab.release_keys()
	await lab.load_target("double", 25.0)
	teach = lab.game.teach
	teach.forced = true
	teach.everywhere = true
	teach.settings = fresh
	_on_bus()
	await lab.ticks(4)
	check.ok("forced again: the jump prompt for the new settings", teach.showing == "jump")
	var ticks := await _count_until(func() -> bool: return teach.showing == "", int(Teach.SHOW_MAX * 120.0) + 60)
	check.ok("left unanswered it goes after %.0f s (%d ticks)" % [Teach.SHOW_MAX, ticks], absi(ticks - int(Teach.SHOW_MAX * 120.0)) <= 3)

## A prompt whose moment has already passed (the double jump's, shown to a
## runner standing on a roof: what a landing a tick after it shows leaves)
## stays SHOW_MIN seconds, long enough to read, instead of going the next
## tick, and is not taught. (Shown directly: the lab's respawn would reset the
## run under it.)
func _linger() -> void:
	var fresh := GameSettings.new()
	fresh.taught = ["jump", "climb", "slide"]
	teach.settings = fresh
	await _on_bus()
	await lab.ticks(8)
	var idle := teach.showing == ""
	teach._show("double_jump")
	var ticks := await _count_until(func() -> bool: return teach.showing == "", int(Teach.SHOW_MAX * 120.0) + 60)
	check.ok("a prompt whose moment has passed stays %.1f s (gone after %d ticks) and is not taught" % [Teach.SHOW_MIN, ticks],
		idle and absi(ticks - int(Teach.SHOW_MIN * 120.0)) <= 3 and not fresh.taught.has("double_jump"), str(fresh.taught))

# --- places ----------------------------------------------------------------------

func _on_bus() -> Player:
	var t := lab.target
	var at := t.to_global(Vector3(0, t.hull.aabb.end.y + 0.04, 4))
	var frame := t.velocity_at(at)
	var p := lab.respawn(at, frame, frame, 0.0)
	lab.game.apply_loadout()
	return p

## A runner 16 m beside the bus and 12 m up, coming down, the roof left 3 m above.
func _falling() -> Player:
	var t := lab.target
	var at := t.to_global(Vector3(-16, 12, 0))
	var frame := t.velocity_at(at)
	var p := lab.respawn(at, frame + Vector3.DOWN * 2.0, frame, 0.0)
	lab.game.apply_loadout()
	teach._left_y = at.y + 3.0
	return p

## The runner at the back of a flatbed's deck (11 m long), running forward
## along it at `speed` m/s with the stick pushed.
func _on_deck(speed := 11.0) -> Player:
	var t := lab.target
	var at := t.to_global(Vector3(0, 1.44, 3.9))
	var frame := t.velocity_at(at)
	var ahead := t.global_basis * Vector3(0, 0, -1)
	var p := lab.respawn(at, frame + ahead * speed, frame, atan2(-ahead.x, -ahead.z))
	lab.key("forward", true)
	await lab.ticks(10)
	return p

func _shown(move: String) -> int:
	return teach.log.filter(func(e: Dictionary) -> bool: return e.move == move).size()

func _until(cond: Callable, ticks: int) -> bool:
	for i in ticks:
		if cond.call():
			return true
		await physics_frame
	return cond.call()

func _count_until(cond: Callable, ticks: int) -> int:
	for i in ticks:
		if cond.call():
			return i
		await physics_frame
	return ticks
