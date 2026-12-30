## Audio test: the manifest covers the sound bible and every file it maps
## loads; the entry point's variations, retrigger rule, budgets, priorities,
## loops and ducking; the narrator's queue, priorities, cuts, gaps, Commentary
## filter and subtitles; the line bank and the voice files; the beat clock
## locked to the simulation across a pause, a death and restarts, and the
## music following it (Flow layers on the beat, rejoining on the next bar).
## Headless runs use the dummy audio driver, which plays nothing: the test
## reads calls, states and gains, never sound, and steps frames, never a clock.
extends SceneTree

const T := 1.0 / 120.0

var check := Check.new("audio")

func _initialize() -> void:
	await process_frame
	GameSettings.path = "user://audio_test_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	_manifest()
	_line_bank()
	await _entry_point()
	await _narrator_rules()
	await _broadcast_timing()
	await _clock_and_music()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	check.finish(self)

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _ticks(n: int) -> void:
	for i in n:
		await physics_frame

# --- Manifest and files ---------------------------------------------------------

func _manifest() -> void:
	var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Audio.MANIFEST))
	var ids: Array = m.bible.ids
	var events: Dictionary = m.events
	var unique := {}
	for id: String in ids:
		unique[id] = true
	check.ok("manifest: the sound bible's 164 ids, each once", ids.size() == 164 and unique.size() == 164, "%d ids, %d unique" % [ids.size(), unique.size()])
	var missing: Array = ids.filter(func(id: String) -> bool: return not events.has(id))
	check.ok("manifest: every bible id has an entry", missing.is_empty(), ", ".join(missing))
	var extra: Array = events.keys().filter(func(id: String) -> bool: return not unique.has(id))
	var marked := extra.all(func(id: String) -> bool: return bool(events[id].extension))
	check.ok("manifest: ids beyond the bible are marked as the game's own", marked, ", ".join(extra))
	var bad: Array[String] = []
	var mapped := 0
	var listed := {}
	var keys_ok := true
	for id: String in events:
		var e: Dictionary = events[id]
		for k in ["bus", "priority", "space", "gain_db", "loop", "budget", "pitch_range", "gain_range", "files"]:
			if not e.has(k):
				keys_ok = false
		if AudioServer.get_bus_index(String(e.bus)) < 0 and String(e.bus) != "":
			pass
		var files: Array = (e.files as Array).duplicate()
		for part: String in (e.get("parts", {}) as Dictionary):
			files.append_array(e.parts[part])
		if not files.is_empty():
			mapped += 1
		for f: String in files:
			listed[f] = true
			var path := Audio.SFX_DIR + f
			var s := load(path) as AudioStream if ResourceLoader.exists(path) else null
			if s == null or s.get_length() <= 0.0:
				bad.append(f)
		if e.has("stand_in") and not events.has(String(e.stand_in.id)):
			bad.append("stand-in of " + id)
	check.ok("manifest: every entry has bus, priority, space, gain, loop, budget and ranges", keys_ok)
	check.ok("manifest: every mapped file exists and loads as a sound", bad.is_empty(), ", ".join(bad))
	check.fact("ids_mapped", mapped)
	var orphans: Array[String] = []
	for f in DirAccess.get_files_at(Audio.SFX_DIR):
		if (f.ends_with(".wav") or f.ends_with(".ogg")) and not listed.has(f):
			orphans.append(f)
	check.ok("manifest: no file in the folder is left out", orphans.is_empty(), ", ".join(orphans))
	var sources: Dictionary = m.sources
	check.ok("manifest: every file has its source recorded", listed.keys().all(func(f: String) -> bool: return sources.has(f)))
	for id in ["roof_leave", "roof_catch", "double_jump", "double_jump_ready", "hazard_warn", "death", "death_road", "death_fall", "player_crush", "horn"]:
		check.ok("manifest: the readability cue '%s' has a file" % id, not (events[id].files as Array).is_empty())
	var music: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AdaptiveMusic.TRACK))
	var lengths: Array[float] = []
	for stem in AdaptiveMusic.STEMS:
		var s := load(AdaptiveMusic.DIR + String(music.stems[stem])) as AudioStream
		lengths.append(s.get_length() if s != null else 0.0)
	check.ok("music: four stems load, each one loop long (72 s)", lengths.all(func(x: float) -> bool: return absf(x - float(music.loop_seconds)) < 0.01), str(lengths))
	check.ok("music: a beat is a whole number of samples (160 BPM at 48 kHz)", int(music.samples_per_beat) * int(music.bpm) == int(music.sample_rate) * 60)

func _line_bank() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Narrator.LINES))
	var lines: Dictionary = data.lines
	check.at_least("line bank: lines parsed from the story document", float(lines.size()), 400.0)
	var ok := true
	for id: String in lines:
		var l: Dictionary = lines[id]
		if String(l.text) == "" or not String(l.speaker) in ["spectator", "dispatch"] or not data.categories.has(String(l.category)):
			ok = false
	check.ok("line bank: every line has text, a speaker and a known category", ok)
	check.ok("line bank: the stable ids the design names are there", lines.has("w1.l3.intro.b") and lines.has("death.road.04") and lines.has("dispatch.gate"))
	check.ok("line bank: Dispatch speaks its own lines", String(lines["dispatch.gate"].speaker) == "dispatch" and String(lines["card.w3.close.1"].speaker) == "dispatch")
	check.ok("line bank: priorities follow the story document (story 0, intro 4, death 5, restart 7)",
		int(lines["story.w1.l8.reroute"].priority) == 0 and int(lines["w1.l1.intro.a"].priority) == 4 and int(lines["death.road.04"].priority) == 5 and int(lines["restart.01"].priority) == 7)
	var files_ok := true
	var count := 0
	for f in DirAccess.get_files_at(Narrator.VOICE_DIR + "spectator"):
		if not f.ends_with(".ogg"):
			continue
		count += 1
		var id := f.get_basename()
		var rec: Variant = JSON.parse_string(FileAccess.get_file_as_string(Narrator.VOICE_DIR + "spectator/" + id + ".json"))
		var s := load(Narrator.VOICE_DIR + "spectator/" + f) as AudioStream
		if not lines.has(id) or s == null or not rec is Dictionary or String(rec.text) != String(lines[id].text) or String(rec.voice) == "" or String(rec.model) == "":
			files_ok = false
			print("  voice file problem: " + f)
	check.ok("voice: every voice file is a known line, loads, and has its text, voice and model recorded", files_ok and count > 0, "%d files" % count)
	check.ok("voice: level 1-1's intros have files", ResourceLoader.exists(Narrator.VOICE_DIR + "spectator/w1.l1.intro.a.ogg") and ResourceLoader.exists(Narrator.VOICE_DIR + "spectator/w1.l1.intro.c.ogg"))
	check.fact("voice_files", count)

# --- The entry point -------------------------------------------------------------

func _entry_point() -> void:
	var a := Audio.new()
	root.add_child(a)
	await _frames(2)
	check.ok("entry point: Audio.shared() is the node in the tree", Audio.shared() == a)
	# The engine's mixer must not read volumes the main thread freed: Audio
	# installs the per-frame handshake (src/audio/mix_guard.gd) before any sound.
	check.ok("mix guard: installed by Audio on entering the tree, and on", MixGuard.installed(self) and MixGuard.enabled)
	var shakes := MixGuard.handshakes
	var frame := Engine.get_process_frames()
	await _frames(10)
	check.ok("mix guard: one handshake with the mixer on every frame", MixGuard.handshakes - shakes == Engine.get_process_frames() - frame and MixGuard.handshakes - shakes == 10, "%d handshakes in %d frames" % [MixGuard.handshakes - shakes, Engine.get_process_frames() - frame])
	for bus in ["Master", "Music", "Effects", "Voice", "Interface", "Player", "World", "Vehicles", "Hazards", "Ambience"]:
		check.ok("buses: %s exists" % bus, AudioServer.get_bus_index(bus) >= 0)
	check.ok("buses: Interface goes through Effects (the effects volume covers it)", AudioServer.get_bus_send(AudioServer.get_bus_index("Interface")) == "Effects")
	var missing := a.world_one_missing()
	check.ok("World 1 review: every shared and Night Shift effect has its own file", missing.is_empty(), str(missing))
	# Silent ids: counted, logged once, never an error.
	var before := a.silent.size()
	a.events["test_silence"] = {"files": [], "budget": "vehicles"}
	check.ok("silent id: plays nothing", not a.play("test_silence"))
	a.time += 1.0
	a.play("test_silence")
	check.ok("silent id: counted every time, logged once", int(a.counts.get("test_silence", 0)) == 2 and a.silent.size() == before + 1)
	check.ok("unknown id: nothing, no error", not a.play("no_such_sound"))
	# Variations: never the same file twice in a row.
	var files: Array[String] = []
	for i in 24:
		a.time += 0.3
		a.play("step_metal")
		files.append(String(a.calls[-1].get("file", "")))
	var repeats := 0
	for i in range(1, files.size()):
		if files[i] == files[i - 1]:
			repeats += 1
	var distinct := {}
	for f in files:
		distinct[f] = true
	check.ok("variations: never the same file twice in a row", repeats == 0 and distinct.size() == 4, "%d repeats, %d files" % [repeats, distinct.size()])
	# Retrigger within 50 ms is dropped (footsteps exempt).
	a.time += 1.0
	var first := a.play("jump")
	var again := a.play("jump")
	a.time += 0.02
	var step_a := a.play("step_metal")
	var step_b := a.play("step_metal")
	check.ok("retrigger: the same id within 50 ms is dropped, footsteps are not", first and not again and step_a and step_b)
	# Each engine has its own recording.
	a.time += 1.0
	check.ok("engine_van plays its own file", a.play("engine_van") and String(a.calls[-1].file) == "engine_van.ogg")
	# Budgets: 6 crashes at most; priority 1 is never dropped; a full budget steals.
	a.time += 10.0
	var started := 0
	for i in 10:
		var owner := Node3D.new()
		root.add_child(owner)
		if a.play("crash_small", {"at": Vector3(float(i) * 5.0, 0.0, -20.0), "owner": owner}):
			started += 1
		owner.queue_free()
		a.time += 0.06
	check.ok("budget: crashes play 6 at once at most", a.in_budget("crashes") <= 6, "%d playing, %d started" % [a.in_budget("crashes"), started])
	a.time += 10.0
	for id in ["jump", "double_jump", "wall_kick", "land_soft", "land_hard", "step_metal", "ledge_assist", "double_jump_ready"]:
		a.play(id)
	var player_n := a.in_budget("player")
	check.ok("budget: the player's budget fills to 8", player_n == 8, str(player_n))
	check.ok("priority 1: plays over a full budget (never dropped)", a.play("roof_leave") and a.in_budget("player") == 9)
	a.time += 0.06
	a.play("jump")
	check.ok("budget: a priority 2 sound steals a priority 2 sound, the budget does not grow", a.in_budget("player") == 9 and a.playing("roof_leave") == 1)
	# Loops by key.
	check.ok("loops: hold starts a loop", a.hold("wind:test", "wind_slow", {"volume_db": -6.0}) and a.is_held("wind:test"))
	a.release("wind:test")
	check.ok("loops: release stops it", not a.is_held("wind:test"))
	# Ducking: a voice line ducks the music 6 dB, then lets go.
	a.set_duck("voice", true)
	await _frames(90)
	check.close("ducking: voice ducks the music 6 dB", a.bus_duck("Music"), -6.0, 0.3)
	a.set_duck("voice", false)
	await _frames(300)
	check.close("ducking: and releases it", a.bus_duck("Music"), 0.0, 0.3)
	check.ok("calls: listed with the frame for tests", a.calls.size() > 30 and a.calls[-1].has("frame"))
	a.stop_all()
	a.queue_free()
	await _frames(3)

# --- Narrator -------------------------------------------------------------------

class Prefs extends RefCounted:
	var commentary := "full"
	var subtitles := true

func _narrator_rules() -> void:
	var n := Narrator.new()
	n.manual = true
	var prefs := Prefs.new()
	n.settings = prefs
	root.add_child(n)
	await _frames(1)
	var step := func(seconds: float) -> void:
		for i in int(round(seconds / T)):
			n.advance(T)
	# An intro with a voice file plays it; the subtitle shows its text.
	n.say("w1.l1.intro.a")
	step.call(T)
	check.ok("narrator: a line with a file plays it", String(n.current.get("id", "")) == "w1.l1.intro.a" and bool(n.current.audio))
	check.close("narrator: opening voice gets a small lift", n._player.volume_db, 2.5, 0.01)
	check.ok("narrator: its subtitle shows the line's text", n.subtitle_text == String(n.lines["w1.l1.intro.a"].text))
	check.close("narrator: the line lasts as long as its file", float(n.current.length), (load(Narrator.VOICE_DIR + "spectator/w1.l1.intro.a.ogg") as AudioStream).get_length(), 0.01)
	step.call(1.0)
	# A death quip never talks over another line; a story line waits for the channel.
	n.say("death.road.04")
	n.say("story.w1.l8.reroute")
	step.call(T)
	check.ok("narrator: a death quip is dropped while a line plays", n.outcome_of("death.road.04") == "dropped:busy" and String(n.current.id) == "w1.l1.intro.a")
	check.ok("narrator: a story line waits (priority 0)", n.outcome_of("story.w1.l8.reroute") == "queued" or n.outcome_of("story.w1.l8.reroute") == "")
	step.call(float(n.current.until) - n.time + 0.1)
	check.ok("narrator: the story line starts when the channel frees", String(n.current.get("id", "")) == "story.w1.l8.reroute")
	n.say("death.crush.01")
	step.call(T)
	check.ok("narrator: a death quip never talks over a story line", n.outcome_of("death.crush.01") == "dropped:busy" and String(n.current.id) == "story.w1.l8.reroute")
	step.call(float(n.current.until) - n.time + 3.0)
	# A death cuts a priority 6 line.
	n.say("check.01")
	step.call(T)
	check.ok("narrator: a checkpoint line plays when the channel is free", String(n.current.get("id", "")) == "check.01")
	check.close("narrator: checkpoint voice is back at normal gain", n._player.volume_db, 0.0, 0.01)
	n.say("death.fall.02")
	step.call(T)
	check.ok("narrator: a death cuts a priority 6 line", n.outcome_of("check.01") == "cut" and String(n.current.get("id", "")) == "death.fall.02")
	step.call(10.0)
	# Same tick: the lower priority number wins, the other reaction is dropped.
	n.say("near.01")
	n.say("w1.l2.intro.a")
	step.call(T)
	check.ok("narrator: two lines on one tick, the higher priority plays", String(n.current.get("id", "")) == "w1.l2.intro.a" and n.outcome_of("near.01") == "dropped:busy")
	step.call(10.0)
	# Gaps: a reaction needs 2 s of silence after a line.
	n.say("w1.l2.intro.b")
	step.call(T)
	step.call(float(n.current.until) - n.time + 0.5)
	n.say("near.02")
	step.call(T)
	check.ok("narrator: a reaction 0.5 s after a line is dropped (2 s gap)", n.outcome_of("near.02") == "dropped:gap")
	step.call(10.0)
	# A restart cuts the line and its subtitle at once, and drops what waits.
	n.say("w1.l3.intro.a")
	step.call(T)
	n.say("story.w2.l8.empty")
	n.restart()
	check.ok("narrator: a restart cuts the line and removes its subtitle on the same frame", n.outcome_of("w1.l3.intro.a") == "cut" and n.subtitle_text == "" and not n.busy())
	check.ok("narrator: a restart drops the lines waiting", n.outcome_of("story.w2.l8.empty") == "dropped:restart")
	step.call(10.0)
	# Commentary.
	prefs.commentary = "story"
	check.ok("commentary story only: an intro is filtered", n.say("w1.l4.intro.a") == "filtered")
	check.ok("commentary story only: a story line passes", n.say("story.w2.l8.empty") == "queued")
	step.call(10.0)
	prefs.commentary = "off"
	check.ok("commentary off: even a story line is filtered", n.say("story.w4.l8.fire") == "filtered")
	prefs.commentary = "less"
	var outcomes: Array[String] = []
	for id in ["death.road.05", "death.road.06", "death.road.07", "death.road.08"]:
		outcomes.append(n.say(id))
	check.ok("commentary less: every second death trigger is filtered", outcomes.count("filtered") == 2, str(outcomes))
	check.ok("commentary less: intros still play", n.say("w1.l5.intro.a") == "queued")
	prefs.commentary = "full"
	n.restart()
	step.call(10.0)
	# Subtitles off: the line plays, no subtitle.
	prefs.subtitles = false
	n.say("w1.l6.intro.a")
	step.call(T)
	check.ok("subtitles off: the line plays without a subtitle", n.busy() and n.subtitle_text == "")
	prefs.subtitles = true
	n.restart()
	# Dispatch subtitles are labelled.
	step.call(10.0)
	n.say("dispatch.gate")
	step.call(T)
	check.ok("subtitles: Dispatch is labelled", n.subtitle_text.begins_with("DISPATCH  "))
	n.restart()
	# Use a test-only id so recording the last story line never removes fallback coverage.
	n.lines["test.unrecorded"] = n.lines["story.w1.l8.reroute"].duplicate()
	n.say("test.unrecorded")
	step.call(1.0)
	check.ok("narrator: a missing recording shows its subtitle for the estimated reading time",
		String(n.current.get("id", "")) == "test.unrecorded" and not bool(n.current.audio)
		and n.subtitle_text == String(n.lines["test.unrecorded"].text)
		and is_equal_approx(float(n.current.length), Narrator.estimate(n.subtitle_text)))
	n.restart()
	# Banks draw without repeats.
	var drawn := {}
	for i in 12:
		drawn[n.pick("death.road")] = true
	var last3: Array = (n._recent["death.road"] as Array).duplicate()
	var next := n.pick("death.road")
	check.ok("line bank: a bank is drawn without repeats until empty", drawn.size() == 12)
	check.ok("line bank: on refill the last three drawn do not come first", next != "" and not next in last3, "%s after %s" % [next, last3])
	check.ok("line bank: the .01 line names the rule", n.first_of("death.road") == "death.road.01")
	n.queue_free()
	await _frames(2)

# A stream of known duration tests playback timing independently of the recorded cast.
class CardNarrator extends Narrator:
	var take := AudioStreamWAV.new()

	func voice_stream(id: String, speaker: String) -> AudioStream:
		if id in [Broadcast.OPEN, Broadcast.CLOSE, Broadcast.DRY_OPEN, Broadcast.DRY_CLOSE] and speaker == "spectator":
			return take
		return super.voice_stream(id, speaker)

func _broadcast_timing() -> void:
	var audio := Audio.new()
	var n := CardNarrator.new()
	n.manual = true
	n.audio = audio
	n.take.mix_rate = 8000
	n.take.format = AudioStreamWAV.FORMAT_8_BITS
	var samples := PackedByteArray()
	samples.resize(25 * n.take.mix_rate)
	n.take.data = samples
	audio.narrator.free()
	audio.narrator = n
	audio.add_child(n)
	root.add_child(audio)
	var card := Broadcast.new()
	root.add_child(card)
	var settings := GameSettings.new()
	settings.subtitles = false
	for id in [Broadcast.OPEN, Broadcast.CLOSE, Broadcast.DRY_OPEN, Broadcast.DRY_CLOSE]:
		card.present(audio, id, settings)
		n.advance(1.0)
		check.ok("%s plays its recording without forced captions" % id,
			n.current.get("id") == id and n._player.stream == n.take and not card._caption.get_parent().visible)
		n.advance(24.9)
		check.ok("%s stays up through the last spoken second" % id, card.visible and n.busy())
		n.advance(0.2)
		check.ok("%s dismisses when the recording ends" % id, not card.visible and not n.busy())
	card.queue_free()
	audio.queue_free()
	await _frames(2)

# --- Beat clock and music in the real game ---------------------------------------

func _clock_and_music() -> void:
	var game: Game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await _ticks(2)
	var audio: Audio = game.feel.audio
	var music := audio.music
	var clock := audio.clock
	check.ok("clock: the world waits, the clock is at zero, the music is calm", game.state == Game.State.READY and clock.seconds() == 0.0 and music.state == "calm")
	Input.action_press("move_forward")
	await _ticks(2)
	Input.action_release("move_forward")
	check.ok("music: the first input starts the run on the clock's beat 0", game.state == Game.State.RUNNING and music.state == "run")
	await _ticks(240)
	var locked := clock.seconds() == game.run_time and clock.beat() == floori(game.run_time * 160.0 / 60.0 + 1e-6)
	check.ok("clock: reads the simulation clock (the run timer)", locked, "%.4f s, beat %d" % [clock.seconds(), clock.beat()])
	# Pause: the clock stops with the simulation.
	var at := clock.seconds()
	var beat := clock.beat()
	game.set_paused(true)
	var shakes := MixGuard.handshakes
	var frame := Engine.get_process_frames()
	await _ticks(150)
	check.ok("clock: stands still while paused", clock.seconds() == at and clock.beat() == beat)
	# Paused, the music and the menus still play and change volume.
	check.ok("mix guard: the handshake goes on every frame while paused", MixGuard.handshakes - shakes == Engine.get_process_frames() - frame and MixGuard.handshakes > shakes, "%d handshakes in %d frames" % [MixGuard.handshakes - shakes, Engine.get_process_frames() - frame])
	check.ok("pause: the pause sound plays and the music is muffled", int(audio.counts.get("ui_pause_in", 0)) == 1 and audio.ducked("pause"))
	game.set_paused(false)
	await _ticks(60)
	check.close("clock: after the pause it runs on from where it stopped", clock.seconds() - at, 60.0 * T, 1e-6)
	check.ok("pause: the resume sound plays", int(audio.counts.get("ui_pause_out", 0)) == 1 and not audio.ducked("pause"))
	# Flow: layers change on the next beat.
	var requested := clock.beat()
	game.player.flow = 2
	var waited := 0
	while music.flow != 2 and waited < 120:
		await _ticks(1)
		waited += 1
	var changed_on := int(music.flow_changes[-1].beat) if not music.flow_changes.is_empty() else -1
	check.ok("music: Flow 2 changes the layers on the next beat", music.flow == 2 and changed_on in [requested + 1, requested + 2],
		"asked on beat %d, changed on beat %d" % [requested, changed_on])
	check.ok("music: Flow 2 has full drums and no lead", music.target("drums") == 0.0 and music.target("lead") == AdaptiveMusic.OFF)
	check.ok("sound: Flow up plays flow_up", int(audio.counts.get("flow_up", 0)) >= 1)
	game.player.flow = 3
	waited = 0
	while music.flow != 3 and waited < 120:
		await _ticks(1)
		waited += 1
	check.ok("music: Flow 3 introduces the lead 9 dB below full", music.flow == 3 and music.target("lead") == -9.0)
	game.player.flow = 4
	waited = 0
	while music.flow != 4 and waited < 120:
		await _ticks(1)
		waited += 1
	check.ok("music: Flow 4 brings the lead in", music.target("lead") == 0.0)
	# A death: the clock stops, the music drops, the retry is not delayed.
	game.player.die("road")
	await _ticks(1)
	var dead_at := clock.seconds()
	check.ok("death: the music drops (low-pass, -6 dB)", audio.ducked("death_music"))
	await _ticks(60)
	check.ok("clock: stops while the runner is dead (the timer does)", clock.seconds() == dead_at)
	game.course.set("restart_section", 1)        # as if the checkpoint had been reached
	game.restart()
	check.ok("retry: control returns at once, from the checkpoint", game.state == Game.State.RUNNING and game.restart_ticks == 0, str(game.restart_ticks))
	check.ok("retry: the clock is the simulation's again", clock.seconds() == game.run_time)
	check.ok("retry: the music waits for the next bar to rejoin", music.pending_rejoin and audio.ducked("death_music"))
	var bar0 := clock.bar()
	var rejoined_on := -1
	var bar_crossed := -1
	for i in 600:
		await _ticks(1)
		if bar_crossed < 0 and clock.bar() != bar0:
			bar_crossed = clock.bar()
		if not music.pending_rejoin:
			rejoined_on = music.rejoins[-1]
			break
	check.ok("retry: the music rejoins on the next bar of the clock", rejoined_on >= 0 and rejoined_on == bar_crossed and rejoined_on == bar0 + 1, "bar %d -> rejoined on %d" % [bar0, rejoined_on])
	check.ok("retry: the death drop is lifted when it rejoins", not audio.ducked("death_music"))
	check.ok("retry: the restart sound played", int(audio.counts.get("restart_whoosh", 0)) >= 1)
	# A level restart: the world waits again, the clock is at zero, the music calm.
	game.restart_level()
	check.ok("restart level: the clock is back at zero and the music is calm", clock.seconds() == 0.0 and music.state == "calm" and game.state == Game.State.READY)
	check.ok("restart level: its own sound", int(audio.counts.get("restart_level", 0)) == 1)
	game.load_level("res://levels/w2/06_devils_draft.gd", "standard")
	await _ticks(2)
	check.ok("Dry Run selects its four stems, clock and canyon ambience",
		music.stems.size() == 4 and clock.bpm == 144 and music.loop_seconds == 80 and audio.is_held("canyon"))
	for stem: String in music.stems:
		var stream := (music.stems[stem] as AudioStreamPlayer).stream
		check.ok("Dry Run seamless " + stem, stream.resource_path.ends_with("world2_" + stem + ".ogg") and absf(stream.get_length() - 80.0) < 0.01)
	music.select_world(1)
	check.ok("Back to the port tempo", clock.bpm == 160 and music.stems.size() == 4)
	audio.stop_all()
	game.queue_free()
	await _frames(4)
