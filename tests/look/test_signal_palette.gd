## Colour and comfort: the signal palette, the
## colour-blind setting, Reduce flashing and the non-colour cues of the
## signal audit (the design notes, "Signals without colour").
##   - palette: in each colour-blind mode the four world roles (danger, warn,
##     go, info) and the HUD's good and bad stay far apart (CIELAB distance)
##     under the colour vision the mode is for (Machado 2009 simulation); every
##     lamp colour of the game maps to its role;
##   - the colours actually used change, live, when the setting changes: a
##     hazard's lamps, the laser's beam (the art's), its aim line and light, the
##     gap lamps, the roof outlines and the landing ring, the hazard beacon,
##     the HUD's split and the death strip;
##   - flashing: measured on the real lamps (the laser's warning lamps, the
##     beacon over a vehicle in trouble, a fuel tanker's strobe) and on every
##     strobe's helper, the flashes a second and the contrast, normal and with
##     Reduce flashing (at most 3 a second and never darker than 0.55 of full);
##     an explosion peaks lower;
##   - non-colour cues: the laser's warning is dashes and its live beam one
##     bar; a pulling-away roof edge grows; the landing ring on the road has a
##     cross; a split and a finish carry a sign; the toll glyphs the palette
##     recolours are the art's LED surfaces (arrow, bar, cross).
## Plays the above-road fixture's high laser (over the rider's head) and
## counts physics ticks; nothing waits on a clock.
extends "res://tests/level/check.gd"

const FIXTURE := preload("res://tests/level/hazards3/fixtures/above_road.gd")
const TICK := 1.0 / 120.0
const ROLES := ["danger", "warn", "go", "info"]

var lab: Lab

func _initialize() -> void:
	await process_frame
	SignalPalette.configure("normal", false)
	_palette_checks()
	_flash_helper_checks()
	_settings_checks()
	await _hud_checks()
	await _world_checks()
	SignalPalette.configure("normal", false)
	done()

func _palette_checks() -> void:
	for m: String in ["red_green", "blue_yellow"]:
		var kinds: Array = ["protan", "deutan"] if m == "red_green" else ["tritan"]
		var pal: Dictionary = SignalPalette.PALETTES[m]
		var worst := INF
		var pair := ""
		var hud_worst := INF
		for kind: String in kinds + [""]:
			for i in ROLES.size():
				for j in range(i + 1, ROLES.size()):
					var d := SignalPalette.distance(pal[ROLES[i]], pal[ROLES[j]], kind)
					if d < worst:
						worst = d
						pair = "%s-%s %s" % [ROLES[i], ROLES[j], kind]
			hud_worst = minf(hud_worst, SignalPalette.distance(pal.good, pal.bad, kind))
		ok(worst >= 30.0, "%s: danger, warn, go and info at least 30 apart with %s colour vision and normal (closest %.1f, %s)" % [m, "/".join(kinds), worst, pair])
		ok(hud_worst >= 30.0, "%s: the HUD's good and bad at least 30 apart (%.1f)" % [m, hud_worst])
	var normal: Dictionary = SignalPalette.PALETTES.normal
	print("FACT normal palette, red and green with deuteranopia: %.1f apart" % SignalPalette.distance(normal.danger, normal.go, "deutan"))
	# Every lamp colour of the game plays its role.
	var lamps := {"danger": [Hazard.LAMP_RED, Color(1.0, 0.12, 0.2), Color(1.0, 0.12, 0.08), Color(1.0, 0.15, 0.05), RoofEdges.AWAY_COLOUR, LandingMarker.DEADLY_COLOUR],
		"warn": [Hazard.LAMP_AMBER, LevelGapMarks.AMBER, Color(1.0, 0.56, 0.04), Color(1.0, 0.75, 0.1), Color(1.0, 0.42, 0.05), RoofEdges.TRAIL_COLOUR, Color(1.0, 0.6, 0.05)],
		"go": [Color(0.15, 1.0, 0.35), Color(0.25, 1.0, 0.45), LandingMarker.SAFE_COLOUR],
		"info": [LevelGapMarks.CYAN, LevelGapEdges.CYAN],
		"": [LevelGapMarks.WHITE, RoofEdges.LEAD_COLOUR, Hazard.BLACK, Hazard.GREY]}
	var wrong: Array[String] = []
	for role: String in lamps:
		for c: Color in lamps[role]:
			if SignalPalette.role_of(c) != role:
				wrong.append("%s is '%s', not '%s'" % [c, SignalPalette.role_of(c), role])
	ok(wrong.is_empty(), "every lamp colour of the game maps to its role: %s" % [wrong])
	SignalPalette.configure("red_green", false)
	ok(SignalPalette.swap(Hazard.LAMP_RED).is_equal_approx(SignalPalette.colour("danger")) and SignalPalette.swap(LevelGapMarks.WHITE) == LevelGapMarks.WHITE,
		"red-green: a red lamp becomes the palette's danger, a white one stays")
	SignalPalette.configure("normal", false)
	ok(SignalPalette.swap(Hazard.LAMP_RED) == Hazard.LAMP_RED, "normal: a lamp keeps its own colour")

## Flashes a second in `samples` (brightness at 120 a second): the times it
## rises through the middle of its range, when the range is at least a tenth
## of the peak (smaller changes are not flashes).
static func flashes_per_second(samples: Array[float]) -> float:
	var hi := -INF
	var lo := INF
	for b in samples:
		hi = maxf(hi, b)
		lo = minf(lo, b)
	if samples.size() < 2 or hi <= 0.0 or (hi - lo) < 0.1 * hi:
		return 0.0
	var mid := (hi + lo) * 0.5
	var n := 0
	for i in range(1, samples.size()):
		if samples[i - 1] < mid and samples[i] >= mid:
			n += 1
	return float(n) / (float(samples.size()) * TICK)

static func contrast(samples: Array[float]) -> float:
	var hi := -INF
	var lo := INF
	for b in samples:
		hi = maxf(hi, b)
		lo = minf(lo, b)
	return lo / hi if hi > 0.0 else 1.0

func _flash_helper_checks() -> void:
	# Every strobe's rate in the game (fleet indicators 1.5, hazard lamps 2.5,
	# beacons and hazard lights 3, headlights and full beams 5, runaway, dump
	# and cross deadline strobes 6).
	for hz: float in [1.5, 2.5, 3.0, 5.0, 6.0]:
		for reduced: bool in [false, true]:
			SignalPalette.configure("normal", reduced)
			var bl: Array[float] = []
			var pu: Array[float] = []
			for i in 1200:
				bl.append(1.0 if SignalPalette.blink(i * TICK, hz) else 0.0)
				pu.append(SignalPalette.pulse(i * TICK, hz))
			if reduced:
				ok(flashes_per_second(bl) == 0.0 and flashes_per_second(pu) <= 3.0 and contrast(pu) >= 0.55,
					"reduce flashing, a %.1f-a-second strobe: a blink holds steady, a pulse swells %.2f times a second, never below %.2f of full" % [hz, flashes_per_second(pu), contrast(pu)])
			else:
				ok(absf(flashes_per_second(bl) - hz) < 0.2 and absf(flashes_per_second(pu) - hz) < 0.2,
					"normal, a %.1f-a-second strobe flashes %.2f times a second" % [hz, flashes_per_second(bl)])
	SignalPalette.configure("normal", false)

func _settings_checks() -> void:
	var s := GameSettings.new()
	ok(s.colour_mode == "normal" and not s.reduce_flashing and is_equal_approx(s.subtitle_size, 1.0), "the defaults: colour-blind signals off, flashing as designed, subtitle size 100 %")
	s.set_value("colour_mode", "purple")
	ok(s.colour_mode == "normal", "an unknown colour mode falls back to normal")
	s.set_value("colour_mode", "blue_yellow")
	s.set_value("reduce_flashing", true)
	SignalPalette.apply(s)
	ok(SignalPalette.mode == "blue_yellow" and SignalPalette.reduce_flashing, "the run's settings set the palette and the flash rule")
	var file := "user://test_signal_palette.cfg"
	s.save_to(file)
	var back := GameSettings.new()
	back.load_from(file)
	ok(back.colour_mode == "blue_yellow" and back.reduce_flashing, "they are saved and loaded")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	SignalPalette.configure("normal", false)

func _hud_checks() -> void:
	var hud := Hud.new()
	root.add_child(hud)
	await process_frame
	SignalPalette.configure("red_green", false)
	hud.show_split(1, 12.0, -0.3)
	var good_sign := hud.clock.split.contains("-0.30") and hud.clock.split_colour.is_equal_approx(SignalPalette.colour("good"))
	hud.show_split(1, 12.0, 0.4)
	var bad_sign := hud.clock.split.contains("+0.40") and hud.clock.split_colour.is_equal_approx(SignalPalette.colour("bad"))
	ok(good_sign and bad_sign, "red-green: a split ahead of the best is the palette's good (blue) with a minus, behind it bad (orange) with a plus")
	hud.show_finish(50.0, 51.0)
	ok(hud.finish_text.contains("NEW BEST") and hud.finish_text.contains("-1.00"), "a better finish says NEW BEST with a minus, not only a colour: %s" % hud.finish_text.replace("\n", " / "))
	hud.show_death("CRUSHED")
	ok(hud.banner.main_colour.is_equal_approx(SignalPalette.colour("bad")) and hud.banner.main == "CRUSHED", "the cause of death is a word, in the palette's bad")
	hud.set_double_jump(false, true)
	var spent := not hud.cue_left.available
	hud.set_double_jump(true, true)
	ok(spent and hud.cue_left.available, "the double-jump cue is a filled wing or a hollow one, not a colour")
	hud.queue_free()
	SignalPalette.configure("normal", false)

func _world_checks() -> void:
	lab = Lab.make(self)
	var run := LevelRun.create(FIXTURE.make("high"))
	ok(run.problems.is_empty(), "the high-laser fixture loads: %s" % [run.problems])
	root.add_child(run)
	run.build()
	await physics_frame
	var start := run.place(0)
	var player := lab.spawn_player(start.global_transform * (start.stand_point() + Vector3.UP * 0.01), 0.0, start.linear_velocity)
	player.kill_height = -1000.0
	run.begin()
	var hz := run.hazards.call("hazard", run.plan.hazards[0].id) as Hazard
	var lamp: MeshInstance3D = hz.lamps()[0]
	var aim := hz.get("aim") as Node3D
	var beam := hz.get("beam") as MeshInstance3D
	# The laser's warning is dashes, its live beam one bar.
	var dashes := aim.get_child_count()
	var dash_len := ((aim.get_child(0) as MeshInstance3D).mesh as BoxMesh).size.x
	ok(dashes >= 3 and dash_len < 0.9 / float(dashes), "the laser's warning is an aim line of %d dashes with gaps (each %.2f of a %.2f step); its live beam is one solid bar" % [dashes, dash_len, 1.0 / float(dashes)])
	# Normal: the warning lamps flash at the hazard rate, the beam is the art's own.
	# (Its first warning comes about 9.6 s in; the second, with the settings on, about 12.6 s and 15.6 s.)
	var normal := await _watch(run, player, hz, lamp, 12.0)
	ok(int(normal.warn_ticks) > 0 and absf(float(normal.rate) - Hazard.FLASH_HZ) < 0.6 and float(normal.contrast) < 0.1,
		"normal: the laser's warning lamps flash %.2f times a second, on and off (%d warning ticks)" % [float(normal.rate), int(normal.warn_ticks)])
	ok(beam.material_override == null, "normal: the live beam keeps the art's own material")
	# Live: red-green and Reduce flashing switched on mid-run.
	SignalPalette.configure("red_green", true)
	var cb := await _watch(run, player, hz, lamp, 7.0)
	var danger := SignalPalette.colour("danger")
	var warn := SignalPalette.colour("warn")
	ok(float(cb.rate) <= 3.0 and float(cb.contrast) >= 0.55 and int(cb.warn_ticks) > 0,
		"reduce flashing: the warning lamps swell %.2f times a second, never below %.2f of full (%d warning ticks)" % [float(cb.rate), float(cb.contrast), int(cb.warn_ticks)])
	ok((cb.warn_colour as Color).is_equal_approx(SignalPalette.swap(lamp.get_meta("color"))) and (cb.live_colour as Color).is_equal_approx(danger),
		"red-green: the lamp is the palette's colour while it warns (%s) and its danger while live (%s)" % [cb.warn_colour, cb.live_colour])
	var beam_mat := beam.material_override as StandardMaterial3D
	ok(beam_mat != null and beam_mat.albedo_color.is_equal_approx(danger) and beam_mat.emission.is_equal_approx(danger), "red-green: the live beam (the art's) is drawn in the palette's danger, %s" % (beam_mat.albedo_color if beam_mat else Color()))
	var aim_mat := (aim.get_child(0) as MeshInstance3D).material_override as StandardMaterial3D
	ok(aim_mat.albedo_color.is_equal_approx(warn), "red-green: the aim dashes are the palette's warn, %s" % aim_mat.albedo_color)
	ok((cb.light_on as Color).is_equal_approx(danger) and (cb.light_warn as Color).is_equal_approx(warn), "red-green: the beam's light throws danger when on and warn while it charges")
	# The beacon over a vehicle in trouble.
	var van := run.body_of("start.start#0")
	SignalPalette.configure("normal", false)
	var beacon := HazardBeacon.attach(van, null)
	await process_frame
	var b0 := _beacon(beacon)
	SignalPalette.configure("red_green", true)
	var b1 := _beacon(beacon)
	ok(absf(float(b0.rate) - HazardBeacon.BLINK_HZ) < 0.3 and float(b0.contrast) < 0.1, "normal: the beacon blinks %.2f times a second" % float(b0.rate))
	ok(float(b1.rate) <= 3.0 and float(b1.contrast) >= 0.55, "reduce flashing: the beacon swells %.2f times a second, never below %.2f" % [float(b1.rate), float(b1.contrast)])
	ok((beacon.get("_mat") as StandardMaterial3D).albedo_color.is_equal_approx(warn), "red-green: the beacon is the palette's warn")
	beacon.queue_free()
	# A fuel tanker's strobe quickens to 6 a second; with Reduce flashing it swells, still quickening.
	var blasts := run.hazards.get("blasts") as Node3D
	for reduced: bool in [false, true]:
		SignalPalette.configure("normal", reduced)
		var first: Array[float] = []
		var last: Array[float] = []
		for i in 240:
			var since := float(i) * TICK
			blasts.call("_flash", "probe", van, since)
			var holder := van.get_node("BlastWarning")
			var mi := holder.get_child(0) as MeshInstance3D
			var e := (mi.material_override as StandardMaterial3D).emission_energy_multiplier if mi.material_override else 0.0
			(first if i < 120 else last).append(e)
		if reduced:
			ok(flashes_per_second(last) <= 3.0 and contrast(first + last) >= 0.55 and flashes_per_second(last) >= flashes_per_second(first),
				"reduce flashing: the tanker's strobe swells %.2f then %.2f times a second, never below %.2f" % [flashes_per_second(first), flashes_per_second(last), contrast(first + last)])
		else:
			ok(flashes_per_second(last) > 3.0, "normal: the tanker's strobe quickens to %.1f a second in its last second" % flashes_per_second(last))
	(van.get_node("BlastWarning") as Node).queue_free()
	blasts.set("_flashers", {})
	SignalPalette.configure("normal", true)
	blasts.call("_fireball", "probe", van.global_position + Vector3.UP * 40.0, 15.0)
	var fb: Array = blasts.get("fireballs")
	var peak := (fb[-1].light as OmniLight3D).light_energy if not fb.is_empty() else 0.0
	ok(is_equal_approx(peak, 12.0 * SignalPalette.REDUCED_PEAK), "reduce flashing: an explosion's light peaks at half (%.1f)" % peak)
	blasts.call("reset")
	# The roof outlines (developer aid): a pulling-away back edge grows, and takes the palette's danger.
	SignalPalette.configure("red_green", true)
	var edges := RoofEdges.decorate(van)
	var fwd := -van.global_transform.basis.z
	edges.update_pull(Vector3.ZERO, van.global_position - fwd * 40.0, true)
	var strip: MeshInstance3D = edges.trailing[0] if not edges.trailing.is_empty() else null
	ok(edges.pulling_away and strip != null and is_equal_approx(strip.scale.y, RoofEdges.AWAY_GROW) and (strip.material_override as StandardMaterial3D).albedo_color.is_equal_approx(danger),
		"a roof pulling away: its back edge grows %.1f times and is the palette's danger, blink or not" % RoofEdges.AWAY_GROW)
	edges.update_pull(van.linear_velocity, van.global_position - fwd * 40.0, true)
	ok(not edges.pulling_away and strip != null and is_equal_approx(strip.scale.y, 1.0) and (strip.material_override as StandardMaterial3D).albedo_color.is_equal_approx(warn),
		"a roof keeping pace: its back edge is thin and the palette's warn")
	# The landing ring: a cross on the road; its colours follow the palette.
	var marker := LandingMarker.new()
	root.add_child(marker)
	var cross: Node3D = marker.get("_cross")
	ok(cross.get_child_count() == 2 and (marker.get("_deadly_material") as StandardMaterial3D).albedo_color.is_equal_approx(danger)
		and (marker.get("_safe_material") as StandardMaterial3D).albedo_color.is_equal_approx(SignalPalette.colour("go")), "the landing ring: a cross over the road, danger and go in the palette")
	marker.queue_free()
	# The gap lamps: their colour and, with Reduce flashing, a shallower pulse; back when it is off.
	var gap := LevelGapMarks.lamp(LevelGapMarks.AMBER, 4.0, 1.2, 0.0)
	var c_rg: Color = gap.get_shader_parameter("color")
	var low_rg := float(gap.get_shader_parameter("low"))
	SignalPalette.configure("normal", false)
	var c_n: Color = gap.get_shader_parameter("color")
	ok(c_rg.is_equal_approx(warn) and low_rg >= SignalPalette.REDUCED_FLOOR and c_n.is_equal_approx(LevelGapMarks.AMBER) and is_equal_approx(float(gap.get_shader_parameter("low")), 0.45),
		"a gap lamp: the palette's warn and a pulse no deeper than %.2f with the settings on, amber and 0.45 with them off" % SignalPalette.REDUCED_FLOOR)
	await physics_frame
	run.tick(player, TICK)
	ok(beam.material_override == null, "normal again: the beam is the art's own")
	# The toll glyphs the palette recolours are the art's LED surfaces.
	var bay := Hazard.model("w1_toll_bay")
	var leds: Array[String] = []
	if bay != null:
		for key: String in ["go", "stop", "wait"]:
			var mi := bay.find_child("light_bar_" + key, true, false) as MeshInstance3D
			if mi != null and mi.mesh != null:
				for i in mi.mesh.get_surface_count():
					var m := mi.mesh.surface_get_material(i)
					if m != null and m.resource_name.ends_with("_led"):
						leds.append(key + ":" + m.resource_name)
		bay.free()
	ok(leds.size() == 3, "the toll signal's go (arrow), stop (cross) and wait (bar) glyphs each have an LED surface to recolour: %s" % [leds])
	run.queue_free()
	lab.release_all()

## Tick the run for `seconds`, sampling the first warning lamp's brightness
## while the laser warns, its colour while warning and live, and the beam's light.
func _watch(run: LevelRun, player: Player, hz: Hazard, lamp: MeshInstance3D, seconds: float) -> Dictionary:
	var samples: Array[float] = []
	var out := {"warn_ticks": 0, "warn_colour": Color(), "live_colour": Color(), "light_on": Color(), "light_warn": Color()}
	var light := hz.get("_beam_light") as OmniLight3D
	for i in int(seconds / TICK):
		await physics_frame
		run.tick(player, TICK)
		var m := lamp.material_override as StandardMaterial3D
		if hz.state == "warn":
			out.warn_ticks = int(out.warn_ticks) + 1
			samples.append(m.emission_energy_multiplier if m.emission_energy_multiplier > 1.0 else 0.0)
			if m.emission_energy_multiplier > 1.0:
				out.warn_colour = m.emission
			out.light_warn = light.light_color
		elif hz.state == "active":
			out.live_colour = m.emission
			out.light_on = light.light_color
	out.rate = flashes_per_second(samples)
	out.contrast = contrast(samples)
	return out

## Step a beacon five seconds and measure its blink.
func _beacon(beacon: HazardBeacon) -> Dictionary:
	var samples: Array[float] = []
	for i in 600:
		beacon._physics_process(TICK)
		var bar := beacon.get("_bar") as MeshInstance3D
		samples.append((beacon.get("_mat") as StandardMaterial3D).emission_energy_multiplier if bar.visible else 0.0)
	return {"rate": flashes_per_second(samples), "contrast": contrast(samples)}
