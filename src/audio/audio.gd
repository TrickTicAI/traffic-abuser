## The one entry point every sound goes through: `play(id)` with an event id of
## the sound bible. assets/audio/manifest.json (tools/audio/build_manifest.py)
## says which files an id has, its bus, priority, 2D or 3D, gain, variations
## and loop rules. An id with no file is silent and logged once, never an error,
## so a final file is a drop-in (see the design notes, "Sound and
## music").
##
## What it does with a call:
##   - picks a variation at random, never the same file twice in a row, with a
##     random pitch and gain inside the id's ranges;
##   - places 3D sounds in the world (`at`, or `follow` a node), so a threat
##     from behind is heard from behind;
##   - keeps each budget's limit (player 8, hazards 12, crashes 6, ...): a full
##     budget steals its lowest-priority, quietest sound, or drops the new one;
##     priority 1 is never stolen and never dropped; an id retriggered within
##     50 ms is dropped (footsteps excepted);
##   - holds loops by key (`hold`/`release`): wind, engines, slides, warnings.
## It owns the buses, the adaptive music (`music`, with the beat clock) and
## the narrator (`narrator`).
##
## Test hook: every call is counted in `counts` and listed in `calls`, and
## `played` is emitted, whether or not a file exists and whether or not there
## is an audio device (headless runs use the dummy driver, which plays
## nothing). Timing uses the frames' delta (game time), never the wall clock.
class_name Audio
extends Node

signal played(id: String)

const MANIFEST := "res://assets/audio/manifest.json"
const SFX_DIR := "res://assets/audio/sfx/"
const RETRIGGER := 0.05               # seconds: the same id again this soon is dropped
const CRASH_RETRIGGER := 0.25         # the same crash id on the same body
const STEAL_FADE := 0.03
const MAX_CALLS := 4000               # `calls` keeps this many
const UNIT_SIZE := 8.0
const DEBRIS_UNIT := 4.0
const MAX_DISTANCE := 120.0

## Buses: name, parent, default gain (dB). The settings drive Master, Music,
## Effects and Voice; the rest are the bible's mix inside Effects. Interface
## sits under Effects, so the effects volume covers menus too.
const BUSES := [
	["Music", "Master", 0.0], ["MusicDrums", "Music", 0.0],
	["Effects", "Master", 0.0], ["Player", "Effects", 0.0], ["World", "Effects", -2.0],
	["Vehicles", "Effects", -4.0], ["Hazards", "Effects", 0.0], ["Ambience", "Effects", -8.0],
	["Interface", "Effects", -4.0], ["Voice", "Master", 0.0],
]
## Buses whose sounds stop while the game is paused (the rest keep playing).
const PAUSABLE := ["Player", "World", "Vehicles", "Hazards", "Ambience"]
## Ducking: source -> {bus: dB}. Smoothed with the attack and release below.
const DUCKS := {
	"warning": {"Music": -4.0, "Vehicles": -3.0},
	"voice": {"Music": -6.0, "World": -3.0, "Vehicles": -3.0, "Ambience": -3.0},
	"death": {"World": -10.0, "Vehicles": -10.0},       # lifted at the restart
	"death_music": {"Music": -6.0},                     # lifted when the music rejoins on a bar
	"pause": {"Music": -6.0},
	"crash": {"Music": -3.0, "Ambience": -6.0},
	"finish": {"World": -6.0, "Vehicles": -6.0},
	"checkpoint": {"Music": -3.0, "Vehicles": -4.0, "Ambience": -3.0},
}
## Music low-pass while a source is on (Hz).
const MUFFLE := {"death_music": 600.0, "pause": 1000.0}
const DUCK_ATTACK := 0.08
const DUCK_RELEASE := 0.4

static var _shared: Audio = null
## True once an Audio node has been in the tree in this run (tests/check.gd
## uses it to require the mixer handshake of every test that had sound).
static var was_in_tree := false

var events := {}                      # id -> manifest entry
var bible_ids: Array = []
var budgets := {}                     # budget -> limit
var counts := {}                      # id -> calls
var calls: Array[Dictionary] = []     # {id, t, frame, [at]}: the test hook
var silent := {}                      # ids called that had nothing to play (logged once each)
var muted := false                    # counting goes on; nothing starts
var reviewing := false                # the --sound-review run owns the speakers
var music: AdaptiveMusic
var narrator: Narrator
var clock: BeatClock:                 # what beat it is (the music's clock, driven by the level's simulation time)
	get:
		return music.clock if music != null else null
var time := 0.0                       # seconds of frames since this node started (game time)
var rng := RandomNumberGenerator.new()

var _web_loops := {}                  # one looping resource per sound, separate from one-shots
var _streams := {}                    # file -> AudioStream
var _last_file := {}                  # id -> last file played
var _last_time := {}                  # id (or id@owner) -> time last started
var _instances: Array[Dictionary] = []   # one-shots playing: {p, id, budget, pri, vol, until, follow}
var _loops := {}                      # key -> {p, id, vol, follow}
var _pool_2d: Array[AudioStreamPlayer] = []
var _pool_3d: Array[AudioStreamPlayer3D] = []
var _fades: Array[Dictionary] = []    # {p, from, to, t, dur, stop}
var _duck_on := {}                    # source -> true
var _duck_hold := {}                  # source -> time it switches off by itself
var _bus_gain := {}                   # bus -> current duck dB
var _muffle := 20000.0
var _scheduled: Array[Dictionary] = []   # {at, id, opts, tag}
var _paused := false
var _review: Dictionary = {}

## The Audio node in the tree, or null.
static func shared() -> Audio:
	return _shared if is_instance_valid(_shared) else null

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	rng.seed = 1
	setup_buses()
	load_manifest()
	music = AdaptiveMusic.new()
	music.name = "Music"
	music.audio = self
	add_child(music)
	narrator = Narrator.new()
	narrator.name = "Narrator"
	narrator.audio = self
	add_child(narrator)

func _enter_tree() -> void:
	_shared = self
	was_in_tree = true
	MixGuard.install(get_tree())      # before any sound plays: see src/audio/mix_guard.gd

func _exit_tree() -> void:
	if _shared == self:
		_shared = null

## The bible's buses, created once (any order of callers is fine).
static func setup_buses() -> void:
	for b: Array in BUSES:
		if AudioServer.get_bus_index(String(b[0])) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, String(b[0]))
			AudioServer.set_bus_send(i, String(b[1]))
			if not String(b[0]) in ["Music", "Effects", "Voice"]:
				AudioServer.set_bus_volume_db(i, float(b[2]))
			_add_effects(i, String(b[0]))
	var master := AudioServer.get_bus_index("Master")
	if AudioServer.get_bus_effect_count(master) == 0:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -1.0
		AudioServer.add_bus_effect(master, lim)

static func _add_effects(i: int, bus_name: String) -> void:
	# Effect 0 on every bus: the duck (an amplifier at 0 dB); then a low-pass
	# that stays off until something muffles the bus.
	var amp := AudioEffectAmplify.new()
	amp.volume_db = 0.0
	AudioServer.add_bus_effect(i, amp)
	if bus_name in ["Music", "MusicDrums"]:
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 20000.0
		AudioServer.add_bus_effect(i, lp)
		AudioServer.set_bus_effect_enabled(i, 1, false)

func load_manifest() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	if not data is Dictionary:
		push_warning("Audio: %s is missing or unreadable; every sound is silent" % MANIFEST)
		return
	events = data.events
	bible_ids = data.bible.ids
	budgets = data.budgets

func has_event(id: String) -> bool:
	return events.has(id)

## The files an id plays now: its own, else its stand-in's (with the stand-in's pitch).
func files_of(id: String, part := "") -> Array:
	var e: Dictionary = events.get(id, {})
	if e.is_empty():
		return []
	if part != "" and e.has("parts"):
		var p: Array = (e.parts as Dictionary).get(part, [])
		if not p.is_empty():
			return p
		if part != "start":
			return []
	var own: Array = e.get("files", [])
	if own.is_empty() and part == "" and e.has("parts"):
		own = (e.parts as Dictionary).get("start", [])
	if own.is_empty() and e.has("stand_in"):
		return files_of(String(e.stand_in.id))
	return own

## True when an id makes a sound (own files or a stand-in).
func has_sound(id: String) -> bool:
	return not files_of(id).is_empty() or not files_of(id, "loop").is_empty()

func stream(file: String) -> AudioStream:
	if _streams.has(file):
		return _streams[file]
	var s := load(SFX_DIR + file) as AudioStream
	_streams[file] = s
	return s

# --- One-shots -----------------------------------------------------------------

## Play an event. Options (all optional):
##   at: Vector3        where a 3D sound is (default: the listener)
##   follow: Node3D     a 3D sound that moves with this node
##   volume_db: float   added to the id's gain
##   pitch: float       multiplies the pitch
##   variation: int     play this variation (1-based) instead of a random one
##   owner: Object      the body it belongs to (crash retrigger rule)
##   delay: float       start this many seconds later (game time); `tag` names it for cancel()
## Returns true when a sound started.
func play(id: String, opts := {}) -> bool:
	if opts.has("delay") and float(opts.delay) > 0.0:
		var later := opts.duplicate()
		later.erase("delay")
		_scheduled.append({"at": time + float(opts.delay), "id": id, "opts": later, "tag": String(opts.get("tag", ""))})
		return false
	_count(id, opts)
	var e: Dictionary = events.get(id, {})
	if e.is_empty():
		_silent(id, "is not in the manifest")
		return false
	if muted or (reviewing and not opts.get("review", false)):
		return false
	var key := id
	if opts.has("owner") and opts.owner is Object and is_instance_valid(opts.owner):
		key = "%s@%d" % [id, (opts.owner as Object).get_instance_id()]
	var window := CRASH_RETRIGGER if String(e.budget) == "crashes" and key != id else RETRIGGER
	if not id.begins_with("step_") and time - float(_last_time.get(key, -INF)) < window:
		return false
	var file := _pick(id, int(opts.get("variation", 0)))
	calls[-1]["file"] = file
	if file == "":
		_silent(id, "has no file")
		return false
	var s := stream(file)
	if s == null:
		_silent(id, "file %s does not load" % file)
		return false
	var pri := int(e.priority)
	var budget := String(e.budget)
	var vol := float(e.gain_db) + float(opts.get("volume_db", 0.0)) + rng.randf_range(-1.0, 1.0) * float(e.gain_range)
	var pitch := float(opts.get("pitch", 1.0)) * (1.0 + rng.randf_range(-1.0, 1.0) * float(e.pitch_range))
	if (e.get("files", []) as Array).is_empty() and e.has("stand_in"):
		pitch *= float(e.stand_in.get("pitch", 1.0))
	var is_3d := String(e.space) == "3D" and (opts.has("at") or opts.has("follow"))
	if not _make_room(budget, pri, vol):
		return false
	if id in ["hazard_warn", "horn", "strap_snap"]:
		set_duck("warning", true, 0.55)
	_last_time[key] = time
	var p: Node = _player(is_3d)
	_setup(p, s, String(e.bus), vol, pitch)
	if is_3d:
		var p3 := p as AudioStreamPlayer3D
		p3.unit_size = DEBRIS_UNIT if budget == "debris" else (22.0 if budget == "hazards" else UNIT_SIZE)
		p3.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP if opts.has("follow") else AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		p3.global_position = (opts.follow as Node3D).global_position if opts.has("follow") and is_instance_valid(opts.follow) else Vector3(opts.get("at", Vector3.ZERO))
	(p as Variant).play()
	_instances.append({"p": p, "id": id, "budget": budget, "pri": pri, "vol": vol, "is_3d": is_3d,
		"until": time + s.get_length() / maxf(pitch, 0.05), "follow": opts.get("follow", null)})
	return true

## Cancel delayed plays with this tag (a restart cancels the old attempt's).
func cancel(tag: String) -> void:
	_scheduled = _scheduled.filter(func(s: Dictionary) -> bool: return s.tag != tag)

## One-shots of an id playing now (by this node's clock).
func playing(id := "") -> int:
	_prune()
	var n := 0
	for i in _instances:
		if id == "" or i.id == id:
			n += 1
	return n

## Sounds playing in a budget now.
func in_budget(budget: String) -> int:
	_prune()
	var n := 0
	for i in _instances:
		if i.budget == budget:
			n += 1
	return n

func _make_room(budget: String, pri: int, vol: float) -> bool:
	_prune()
	var limit := int(budgets.get(budget, 8))
	var mine: Array[Dictionary] = []
	for i in _instances:
		if i.budget == budget:
			mine.append(i)
	if mine.size() < limit or pri == 1:
		return true
	var victim: Dictionary = {}
	for i in mine:
		if int(i.pri) == 1 or int(i.pri) < pri:
			continue
		if victim.is_empty() or int(i.pri) > int(victim.pri) or (int(i.pri) == int(victim.pri) and _loudness(i) < _loudness(victim)):
			victim = i
	if victim.is_empty():
		return false
	_fade(victim.p, STEAL_FADE, true)
	_instances.erase(victim)
	return true

func _loudness(i: Dictionary) -> float:
	var v := float(i.vol)
	if bool(i.is_3d):
		var listener := _listener()
		var d := maxf(((i.p as Node3D).global_position - listener).length(), 1.0)
		v -= 20.0 * log(d / UNIT_SIZE) / log(10.0)
	return v

func _listener() -> Vector3:
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	return cam.global_position if cam != null else Vector3.ZERO

func _prune() -> void:
	_instances = _instances.filter(func(i: Dictionary) -> bool: return float(i.until) > time and is_instance_valid(i.p))

func _pick(id: String, variation: int) -> String:
	var list := files_of(id)
	if list.is_empty():
		return ""
	if variation > 0:
		return String(list[mini(variation, list.size()) - 1])
	if list.size() == 1:
		return String(list[0])
	var last := String(_last_file.get(id, ""))
	var choice := last
	while choice == last:
		choice = String(list[rng.randi_range(0, list.size() - 1)])
	_last_file[id] = choice
	return choice

func _player(is_3d: bool) -> Node:
	var busy := {}
	for i in _instances:
		busy[i.p] = true
	for f in _fades:
		busy[f.p] = true
	if is_3d:
		for p in _pool_3d:
			if not busy.has(p):
				return p
		var p3 := AudioStreamPlayer3D.new()
		p3.max_distance = MAX_DISTANCE
		p3.panning_strength = 0.8
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p3)
		_pool_3d.append(p3)
		return p3
	for p in _pool_2d:
		if not busy.has(p):
			return p
	var p2 := AudioStreamPlayer.new()
	add_child(p2)
	_pool_2d.append(p2)
	return p2

func _setup(p: Node, s: AudioStream, bus: String, vol: float, pitch: float) -> void:
	_fades = _fades.filter(func(f: Dictionary) -> bool: return f.p != p)
	p.set("stream", s)
	p.set("bus", bus)
	p.set("volume_db", vol)
	p.set("pitch_scale", clampf(pitch, 0.05, 4.0))
	p.set("stream_paused", _paused and bus in PAUSABLE)

func _count(id: String, opts: Dictionary) -> void:
	counts[id] = int(counts.get(id, 0)) + 1
	var c := {"id": id, "t": snappedf(time, 0.001), "frame": Engine.get_physics_frames()}
	if opts.has("at"):
		c.at = opts.at
	elif opts.has("follow") and is_instance_valid(opts.follow):
		c.at = (opts.follow as Node3D).global_position
	calls.append(c)
	if calls.size() > MAX_CALLS:
		calls = calls.slice(calls.size() - MAX_CALLS)
	played.emit(id)

func _silent(id: String, why: String) -> void:
	if silent.has(id):
		return
	silent[id] = why
	print("Audio: '%s' %s; it is silent" % [id, why])

# --- Loops ---------------------------------------------------------------------

## Start (or keep) a loop under `key`: the id's loop part, or its files when
## the id itself loops. An id whose only file is a one-shot plays it once.
## Options as play(), plus volume_db and pitch, which set_loop() changes later.
func hold(key: String, id: String, opts := {}) -> bool:
	if _loops.has(key):
		set_loop(key, opts)
		return true
	var e: Dictionary = events.get(id, {})
	_count(id, opts)
	if e.is_empty():
		_silent(id, "is not in the manifest")
		return false
	if muted or (reviewing and not opts.get("review", false)):
		return false
	var list := files_of(id, "loop") if String(e.loop) == "set" else files_of(id)
	var looping := true
	if list.is_empty() and String(e.loop) == "set":
		list = files_of(id)                    # only a one-shot draft: play it once
		looping = false
	if list.is_empty():
		_silent(id, "has no file")
		_loops[key] = {"p": null, "id": id, "base": 0.0, "follow": null, "looping": true, "stand_pitch": 1.0}   # held, silent
		return false
	var s := stream(String(list[rng.randi_range(0, list.size() - 1)]))
	if s == null:
		_silent(id, "file does not load")
		_loops[key] = {"p": null, "id": id, "base": 0.0, "follow": null, "looping": true, "stand_pitch": 1.0}
		return false
	if looping:
		# A held warning must never turn a later one-shot of that file into a loop.
		if OS.has_feature("web"):
			if not _web_loops.has(s):
				var loop := s.duplicate() as AudioStream
				_set_loop_flag(loop)
				_web_loops[s] = loop
			s = _web_loops[s]
		else:
			s = s.duplicate() as AudioStream
			_set_loop_flag(s)
	var is_3d := String(e.space) == "3D" and (opts.has("at") or opts.has("follow"))
	var p: Node
	if is_3d:
		var p3 := AudioStreamPlayer3D.new()
		p3.max_distance = MAX_DISTANCE
		# A changing set of nearby engines would otherwise prepare whole
		# four-second samples as traffic crosses the listener's position.
		if OS.has_feature("web"):
			p3.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		p3.panning_strength = 0.8
		p3.unit_size = 26.0 if String(e.bus) == "Hazards" else UNIT_SIZE
		p3.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
		p = p3
	else:
		p = AudioStreamPlayer.new()
	add_child(p)
	var pitch := float(opts.get("pitch", 1.0))
	if (e.get("files", []) as Array).is_empty() and e.has("stand_in"):
		pitch *= float(e.stand_in.get("pitch", 1.0))
	var base := float(e.gain_db)
	_setup(p, s, String(e.bus), base + float(opts.get("volume_db", 0.0)), pitch)
	if is_3d:
		(p as AudioStreamPlayer3D).global_position = (opts.follow as Node3D).global_position if opts.has("follow") and is_instance_valid(opts.follow) else Vector3(opts.get("at", Vector3.ZERO))
	var from := float(opts.get("from", 0.0))
	(p as Variant).play(fmod(from, maxf(s.get_length(), 0.01)))
	_loops[key] = {"p": p, "id": id, "base": base, "follow": opts.get("follow", null), "looping": looping,
		"stand_pitch": pitch / float(opts.get("pitch", 1.0)) if float(opts.get("pitch", 1.0)) != 0.0 else 1.0}
	if looping and String(e.loop) == "set" and e.has("parts"):
		_play_part(id, "start", _loops[key])
	if opts.has("fade_in"):
		var target := base + float(opts.get("volume_db", 0.0))
		p.set("volume_db", -60.0)
		_fades.append({"p": p, "from": -60.0, "to": target, "t": 0.0, "dur": float(opts.fade_in), "stop": false})
	return true

## Change a held loop: volume_db (added to the id's gain), pitch, at.
func set_loop(key: String, opts: Dictionary) -> void:
	var l: Dictionary = _loops.get(key, {})
	if l.is_empty() or not is_instance_valid(l.p):
		return
	if opts.has("volume_db"):
		l.p.set("volume_db", float(l.base) + float(opts.volume_db))
	if opts.has("pitch"):
		l.p.set("pitch_scale", clampf(float(opts.pitch) * float(l.stand_pitch), 0.05, 4.0))
	if opts.has("at") and l.p is AudioStreamPlayer3D:
		(l.p as AudioStreamPlayer3D).global_position = opts.at

## Stop a held loop with a fade (seconds); plays the id's end part if it has one.
func release(key: String, fade := 0.04) -> void:
	var l: Dictionary = _loops.get(key, {})
	if l.is_empty():
		return
	_loops.erase(key)
	if is_instance_valid(l.p):
		_fade(l.p, fade, true, true)
	var e: Dictionary = events.get(String(l.id), {})
	if not e.is_empty() and e.has("parts") and not (e.parts.get("end", []) as Array).is_empty() and not muted:
		_play_part(String(l.id), "end", l)

func _play_part(id: String, part: String, l: Dictionary) -> void:
	var list := files_of(id, part)
	if list.is_empty():
		return
	var s := stream(String(list[0]))
	if s == null:
		return
	var e: Dictionary = events[id]
	var p: Node = _player(l.p is AudioStreamPlayer3D)
	_setup(p, s, String(e.bus), float(e.gain_db), 1.0)
	if p is AudioStreamPlayer3D and l.p is AudioStreamPlayer3D and is_instance_valid(l.p):
		(p as AudioStreamPlayer3D).global_position = (l.p as AudioStreamPlayer3D).global_position
	(p as Variant).play()
	_instances.append({"p": p, "id": id, "budget": String(e.budget), "pri": int(e.priority), "vol": float(e.gain_db),
		"is_3d": p is AudioStreamPlayer3D, "until": time + s.get_length(), "follow": null})

func is_held(key: String) -> bool:
	return _loops.has(key)

## Keys of the loops held now, optionally only those starting with `prefix`.
func held(prefix := "") -> Array[String]:
	var out: Array[String] = []
	for k: String in _loops:
		if k.begins_with(prefix):
			out.append(k)
	return out

## Release every loop whose key starts with `prefix` ("" for all).
func release_all(prefix := "", fade := 0.04) -> void:
	for k in held(prefix):
		release(k, fade)

static func _set_loop_flag(s: AudioStream) -> void:
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	elif s is AudioStreamWAV:
		var w := s as AudioStreamWAV
		if w.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_begin = 0
			w.loop_end = int(w.get_length() * float(w.mix_rate))

# --- Fades, ducking, pause -----------------------------------------------------

func _fade(p: Node, dur: float, stop: bool, free_after := false) -> void:
	if not is_instance_valid(p):
		return
	_fades = _fades.filter(func(f: Dictionary) -> bool: return f.p != p)
	_fades.append({"p": p, "from": float(p.get("volume_db")), "to": -60.0, "t": 0.0, "dur": maxf(dur, 0.001), "stop": stop, "free": free_after})

## Turn a duck source on or off (DUCKS); `hold` seconds switches it off by itself.
func set_duck(source: String, on: bool, hold := 0.0) -> void:
	if on:
		_duck_on[source] = true
		if hold > 0.0:
			_duck_hold[source] = time + hold
	else:
		_duck_on.erase(source)
		_duck_hold.erase(source)

func ducked(source: String) -> bool:
	return _duck_on.has(source)

## The game paused or resumed: world and player sounds pause, the music is muffled.
func set_paused(on: bool) -> void:
	_paused = on
	set_duck("pause", on)
	for p in _pool_2d + _pool_3d:
		p.stream_paused = on and String(p.bus) in PAUSABLE
	for k: String in _loops:
		var p: Node = _loops[k].p
		if is_instance_valid(p):
			p.set("stream_paused", on and String(p.get("bus")) in PAUSABLE)

## Silence everything now (quitting, or a test tearing down).
func stop_all() -> void:
	muted = true
	_scheduled.clear()
	for k in _loops.keys():
		var p: Node = _loops[k].p
		if is_instance_valid(p):
			p.call("stop")
			p.queue_free()
	_loops.clear()
	_instances.clear()
	_fades.clear()
	for p in _pool_2d + _pool_3d:
		p.stop()
		p.stream = null
	music.stop()
	narrator.stop()

func _process(dt: float) -> void:
	time += dt
	for i in range(_scheduled.size() - 1, -1, -1):
		var s: Dictionary = _scheduled[i]
		if time >= float(s.at):
			_scheduled.remove_at(i)
			play(String(s.id), s.opts)
	for f in _fades.duplicate():
		if not is_instance_valid(f.p):
			_fades.erase(f)
			continue
		f.t = float(f.t) + dt
		var k := clampf(float(f.t) / float(f.dur), 0.0, 1.0)
		f.p.set("volume_db", lerpf(float(f.from), float(f.to), k))
		if k >= 1.0:
			_fades.erase(f)
			if bool(f.stop):
				f.p.call("stop")
				if bool(f.get("free", false)):
					f.p.queue_free()
	for i in _instances:
		if i.follow != null and is_instance_valid(i.follow) and i.p is AudioStreamPlayer3D:
			(i.p as AudioStreamPlayer3D).global_position = (i.follow as Node3D).global_position
	for k: String in _loops:
		var l: Dictionary = _loops[k]
		if l.id in ["gantry_warn", "laser_charge", "falling_whistle", "tanker_leak", "bridge_bell", "hammer_creak", "roadblock_alarm"]:
			set_duck("warning", true, 0.15)
		if l.follow != null and is_instance_valid(l.follow) and l.p is AudioStreamPlayer3D:
			(l.p as AudioStreamPlayer3D).global_position = (l.follow as Node3D).global_position
	_update_ducks(dt)
	if not _review.is_empty():
		_review_step(dt)

func _update_ducks(dt: float) -> void:
	for source: String in _duck_hold.keys():
		if time >= float(_duck_hold[source]):
			set_duck(source, false)
	var want := {}
	for source: String in _duck_on:
		for bus: String in DUCKS.get(source, {}):
			want[bus] = float(want.get(bus, 0.0)) + float(DUCKS[source][bus])
	for bus: String in ["Music", "World", "Vehicles", "Ambience"]:
		var target := float(want.get(bus, 0.0))
		var cur := float(_bus_gain.get(bus, 0.0))
		var tau := DUCK_ATTACK if target < cur else DUCK_RELEASE
		cur = target if absf(target - cur) < 0.05 else lerpf(cur, target, 1.0 - exp(-dt / tau))
		_bus_gain[bus] = cur
		var i := AudioServer.get_bus_index(bus)
		if i >= 0 and AudioServer.get_bus_effect_count(i) > 0:
			(AudioServer.get_bus_effect(i, 0) as AudioEffectAmplify).volume_db = cur
	var cut := 20000.0
	for source: String in _duck_on:
		if MUFFLE.has(source):
			cut = minf(cut, float(MUFFLE[source]))
	_muffle = cut if cut < _muffle else lerpf(_muffle, cut, 1.0 - exp(-dt / DUCK_RELEASE))
	var m := AudioServer.get_bus_index("Music")
	if m >= 0 and AudioServer.get_bus_effect_count(m) > 1:
		(AudioServer.get_bus_effect(m, 1) as AudioEffectLowPassFilter).cutoff_hz = _muffle
		AudioServer.set_bus_effect_enabled(m, 1, _muffle < 18000.0)

## The current duck of a bus (dB), for tests.
func bus_duck(bus: String) -> float:
	return float(_bus_gain.get(bus, 0.0))

# --- Review: every mapped event once, in order ---------------------------------

## Everything shared counts for Night Shift, including every new id by
## default. Only later worlds' exclusive ambience and machinery are exempt.
const LATER_ONLY := [
	"impact_rock", "impact_ice", "crusher_prime", "crusher_slam", "crusher_rise",
	"vent_pressure", "steam_blast", "gust_warn", "gust_loop", "ice_slip",
	"magnet_powerup", "magnet_hum", "magnet_grab", "magnet_release",
	"drone_rotor", "drone_lock", "drone_shot", "shot_whizz", "drone_down",
	"power_down", "power_up", "conveyor_loop",
	"amb_w2_canyon", "amb_w2_detail", "amb_w3_blizzard", "amb_w3_detail",
	"amb_w4_refinery", "amb_w4_detail", "amb_w5_terminal", "amb_w5_detail",
]

func world_one_missing() -> Array[String]:
	var missing: Array[String] = []
	var ids: Array = bible_ids.filter(func(id: String) -> bool: return id not in LATER_ONLY)
	ids.append_array(events.keys().filter(func(id: String) -> bool: return id not in LATER_ONLY))
	ids.append_array(GameSounds.ABILITY_SOUNDS.values())
	for kit: Dictionary in GameSounds.HAZARD_SOUNDS.values():
		ids.append_array(kit.values())
	var seen := {}
	for id: String in ids:
		if id in seen:
			continue
		seen[id] = true
		var e: Dictionary = events.get(id, {})
		if e.is_empty() or e.has("stand_in") or not has_sound(id):
			missing.append(id)
			continue
		for part: String in (["start", "loop", "end"] if e.loop == "set" and e.has("parts") else [""]):
			var files := files_of(id, part)
			if files.is_empty() or files.any(func(f: String) -> bool:
				return (f.get_basename() != id and not f.begins_with(id + "_")) or not ResourceLoader.exists(SFX_DIR + f)):
				missing.append(id)
				break
	return missing

## Play every id that has a sound, one after another, then every voice line
## with a file, printing each and finally the silent ids. `done` is called at
## the end (the game quits there).
func start_review(done: Callable) -> void:
	var missing := world_one_missing()
	print("SOUND_REVIEW World 1 missing or borrowed: %d %s" % [missing.size(), ", ".join(missing)])
	reviewing = true
	narrator.restart()
	release_all()
	var ids: Array = []
	var stand: Array = []
	var quiet: Array = []
	for id: String in events:
		var e: Dictionary = events[id]
		var own: bool = not (e.get("files", []) as Array).is_empty() or e.has("parts")
		if own:
			ids.append(id)
		elif e.has("stand_in"):
			stand.append(id)
		else:
			quiet.append(id)
	var lines := narrator.lines_with_audio()
	print("SOUND_REVIEW start: %d ids with files, %d on a stand-in, %d silent, %d voice lines" % [ids.size(), stand.size(), quiet.size(), lines.size()])
	_review = {"queue": ids, "lines": lines, "stand": stand, "quiet": quiet, "wait": 0.5, "done": done, "key": ""}

func _review_step(dt: float) -> void:
	_review.wait = float(_review.wait) - dt
	if float(_review.wait) > 0.0:
		return
	if String(_review.key) != "":
		release(String(_review.key), 0.2)
		_review.key = ""
	var queue: Array = _review.queue
	if not queue.is_empty():
		var id := String(queue.pop_front())
		var e: Dictionary = events[id]
		var files := files_of(id)
		var front := _listener() + Vector3(0.0, 0.0, -4.0)
		var seconds := 0.0
		if String(e.loop) in ["loop", "set"]:
			_review.key = "review:" + id
			hold(String(_review.key), id, {"review": true, "at": front})
			seconds = 2.5
		else:
			play(id, {"review": true, "variation": 1, "at": front})
			for f: String in files:
				var s := stream(f)
				seconds = maxf(seconds, s.get_length() if s != null else 0.5)
			if files.size() > 1:
				# the other variations follow, one each
				for v in range(1, files.size()):
					_scheduled.append({"at": time + seconds * float(v) + 0.25 * float(v), "id": id, "opts": {"review": true, "variation": v + 1, "at": front}, "tag": "review"})
				seconds = seconds * float(files.size()) + 0.25 * float(files.size() - 1)
		print("SOUND_REVIEW %.2f %s  %s" % [time, id, ", ".join(files)])
		_review.wait = seconds + 0.5
		return
	var lines: Array = _review.lines
	if not lines.is_empty():
		var lid := String(lines.pop_front())
		var length := narrator.review_line(lid)
		print("SOUND_REVIEW %.2f voice %s" % [time, lid])
		_review.wait = length + 0.6
		return
	print("SOUND_REVIEW stand-in (borrowing another id's file): " + ", ".join(_review.stand))
	print("SOUND_REVIEW silent (no file): " + ", ".join(_review.quiet))
	var done: Callable = _review.done
	_review = {}
	reviewing = false
	if done.is_valid():
		done.call()
