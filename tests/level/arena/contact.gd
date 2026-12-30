## Regression for the first Flywheel verdict. Stand on a real roof or at
## wave height, but out of the drawn box. There must be no hit at a distance.
extends SceneTree

func _initialize() -> void:
	var c := Check.new("contact")
	var def := LevelBuilder.from_script("res://src/level/arena/flywheel.gd")
	var a := LevelPlan.make(def).arena
	var roof := a.path.frame(25, -3.6).translated_local(Vector3.UP * 3.2)
	var feet := roof.origin
	var press := ArenaStrike.on_roof("press", roof, 0)
	c.ok("directly under a high press is safe", not press.touches(feet, Player.HEIGHT))
	c.ok("clearance is measured to the head", not press.touches(feet, Player.SLIDE_HEIGHT))
	press = ArenaStrike.on_roof("press", roof, ArenaStrike.PRESS_DROP)
	c.ok("press meets runner", press.touches(feet, Player.HEIGHT))
	c.ok("above the press is safe", not press.touches(feet + Vector3.UP*3, Player.HEIGHT))
	c.ok("adjacent lane is safe", not press.touches(feet + roof.basis.x*3.6, Player.HEIGHT))
	c.ok("behind it on the same lane is safe", not press.touches(feet + roof.basis.z*4, Player.HEIGHT))
	for attack in ["press", "laser", "pulse"]:
		var f := ArenaFight.new(a, ["laser", "press", "pulse"].find(attack))
		var start := String(f.spec().start)
		if attack == "laser":
			f.land(a.items[0])
			f.land(start)
		f.advance(1, start, 25)
		var elapsed := float(f.spec().warn)
		var part := ArenaStrike.on_roof(attack, roof, 0.35) if attack != "pulse" else ArenaStrike.wave(a.path, 25, 13, 0.35)
		var parts: Array[ArenaStrike] = [part]
		c.ok(attack + " never hits during countdown", f.contact(parts, feet, Player.HEIGHT) == "")
		f.advance(elapsed + 0.35, "", 25)
		var far := a.path.frame(45, -3.6).translated_local(Vector3.UP*3.2).origin
		c.ok(attack + " distant runner at the same height is safe", f.contact(parts, far, Player.HEIGHT) == "" and f.shield)
		c.ok(attack + " jumped clear", not part.touches(feet + Vector3.UP*3.3, Player.HEIGHT))
		c.ok(attack + " first contact breaks shield", f.contact(parts, feet, Player.HEIGHT) == "blocked" and not f.shield)
		c.ok(attack + " continuous contact only hits once", f.contact(parts, feet, Player.HEIGHT) == "")
		f.strike()
		f.advance(float(f.spec().rest) + 0.1, start, 25)
		f.advance(elapsed + 0.35, "", 25)
		c.ok(attack + " still safe at a distance without shield", f.contact(parts, far, Player.HEIGHT) == "")
		c.ok(attack + " separate second contact is lethal", f.contact(parts, feet, Player.HEIGHT) == attack)
		f.land(a.items[1])
		f.land(start)
		c.ok(attack + " delivery restores shield", f.shield)
	var bar := ArenaStrike.wave(a.path, 25, 13, 0.1)
	c.ok("jump clears the low bar", not bar.touches(feet + Vector3.UP, Player.HEIGHT))
	c.ok("bar has a finite width", not bar.touches(feet + roof.basis.x*11, Player.HEIGHT))
	c.finish(self)
