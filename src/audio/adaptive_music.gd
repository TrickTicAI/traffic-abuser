## The adaptive music: a world track's stems (drums, bass, harmony, lead)
## played together, with layers brought in and out by Flow 0 to 4 (sound
## bible, "Music"). The beat belongs to the level's simulation clock (`clock`,
## a BeatClock); the music follows it:
##
##   calm()        the world waits at the start: a quiet bed (harmony, a bass
##                 hint, a faint pulse), free-running
##   start_run()   the first input: the stems jump to the clock's position
##                 (beat 0 is a downbeat) and play the Flow 0 mix
##   set_flow(n)   layer changes start on the next beat; rises fade in 0.4 s,
##                 drops in 1.5 s
##   drop()        a death: muffled and 6 dB down (the Audio "death_music" duck); the
##                 music keeps its place, nothing waits for it
##   restart(run)  control is already back; the music rejoins the clock on the
##                 next bar (seeks if it drifted, lifts the death duck), or goes
##                 calm when the world waits again
##   finish()      fades out in 0.3 s; the finish stinger is an effect
##   cue(name)     a level's music event: "last_stretch" tightens the music
##                 (Flow 3's layers at least) until the attempt ends
##
## While running it also checks on each bar that the stems are where the clock
## says (within DRIFT seconds) and re-seeks them on a bar line when they are not.
## Nothing here is timed by the audio clock or the wall clock.
class_name AdaptiveMusic
extends Node

const TRACK := "res://assets/audio/music/world1.json"
const DIR := "res://assets/audio/music/"
const STEMS := ["drums", "bass", "harmony", "lead"]
const MIX_DB := -6.0                  # the bible's Music bus default, under the settings' volume
const OFF := -80.0
## Flow -> stem gains (dB). Sound bible, "Music".
const LAYERS := {
	0: {"drums": -12.0, "bass": 0.0, "harmony": 0.0, "lead": OFF},
	1: {"drums": -4.0, "bass": 0.0, "harmony": 0.0, "lead": OFF},
	2: {"drums": 0.0, "bass": 0.0, "harmony": 0.0, "lead": OFF},
	3: {"drums": 0.0, "bass": 0.0, "harmony": 0.0, "lead": -9.0},
	4: {"drums": 0.0, "bass": 0.0, "harmony": 0.0, "lead": 0.0},
}
const DRUM_CUTOFF := {0: 400.0, 1: 2000.0, 2: 20000.0, 3: 20000.0, 4: 20000.0}
const CALM := {"drums": -26.0, "bass": -10.0, "harmony": -3.0, "lead": OFF}
const RISE := 0.4
const DROP := 1.5
const STATE_FADE := 0.6
const FINISH_FADE := 0.3
const DRIFT := 0.08                   # seconds the stems may be off the clock before a re-seek on a bar

var audio: Audio
var clock := BeatClock.new()
var state := "off"                    # off, calm, run, finished
var flow := 0
var loop_seconds := 72.0
var track := {}
var _loaded := ""
var stems := {}                       # stem -> AudioStreamPlayer
var pending_rejoin := false
var rejoins: Array[int] = []          # bars on which the music rejoined the clock (read by tests)
var seeks := 0
var flow_changes: Array[Dictionary] = []   # {flow, beat}: when each layer change started (tests)
var floor_flow := 0                   # layers never below this Flow (a level's last stretch)
var cues: Array[String] = []          # cues heard (tests)
const LAST_STRETCH_FLOW := 3

var _target := {}
var _current := {}
var _rate := {}                       # dB per second toward the target
var _cutoff := 20000.0
var _pending_flow := -1
var _flow_beat := 0
var _last_bar := 0

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for s: String in STEMS:
		_target[s] = OFF
		_current[s] = OFF
		_rate[s] = 100.0

func _ready() -> void:
	select_world(1)

func select_world(world: int) -> void:
	var path := DIR + "world2.json" if world == 2 else TRACK
	if path == _loaded:
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		push_warning("AdaptiveMusic: %s is missing; no music" % path)
		return
	for old: AudioStreamPlayer in stems.values():
		old.stop()
		old.queue_free()
	stems.clear()
	_loaded = path
	state = "off"
	floor_flow = 0
	track = data
	clock.bpm = float(track.bpm)
	clock.beats_per_bar = int(track.beats_per_bar)
	loop_seconds = float(track.loop_seconds)
	for s: String in STEMS:
		_current[s] = OFF
		var file := String((track.stems as Dictionary).get(s, ""))
		var stream := load(DIR + file) as AudioStream if file != "" else null
		if stream == null:
			continue
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		var p := AudioStreamPlayer.new()
		# Sample playback on the web can block a frame while seeking all
		# four long tracks on a bar boundary. Stream just the music.
		if OS.has_feature("web"):
			p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		p.name = "Stem_" + s
		p.stream = stream
		p.bus = "MusicDrums" if s == "drums" else "Music"
		p.volume_db = OFF
		add_child(p)
		stems[s] = p

## The quiet bed while the world waits for the first input.
func calm() -> void:
	pending_rejoin = false
	if audio != null:
		audio.set_duck("death_music", false)
	if state == "off" or state == "finished" or not _playing():
		_seek(0.0)
	state = "calm"
	flow = 0
	_pending_flow = -1
	_go(CALM, STATE_FADE)
	_cutoff = DRUM_CUTOFF[0]

## The run starts (first input): bar 1 on the clock's beat 0.
func start_run() -> void:
	state = "run"
	floor_flow = 0
	pending_rejoin = false
	flow = 0
	_pending_flow = -1
	if audio != null:
		audio.set_duck("death_music", false)
	_seek(position_for(clock.seconds()))
	_last_bar = clock.bar()
	_go(LAYERS[0], RISE)
	_cutoff = DRUM_CUTOFF[0]

## Flow 0..4 from the runner; the change starts on the next beat.
func set_flow(level: int) -> void:
	level = clampi(maxi(level, floor_flow), 0, 4)
	if state != "run" or level == (flow if _pending_flow < 0 else _pending_flow):
		return
	_pending_flow = level
	_flow_beat = clock.beat() + 1

## A death: the music drops under a low-pass and keeps its place.
func drop() -> void:
	if audio != null:
		audio.set_duck("death_music", true)
	_pending_flow = -1

## A new attempt. `running`: it continues from a checkpoint with the clock
## going (rejoin on the next bar); else the world waits again (calm).
func restart(running: bool) -> void:
	flow = 0
	floor_flow = 0
	_pending_flow = -1
	if not running:
		calm()
		return
	if state != "run":
		start_run()
		return
	pending_rejoin = true
	_last_bar = clock.bar()
	_go(LAYERS[0], DROP)
	_cutoff = DRUM_CUTOFF[0]

## A level's music event (its `action` of type "music").
func cue(name: String) -> void:
	cues.append(name)
	if name == "last_stretch" and state == "run":
		floor_flow = LAST_STRETCH_FLOW
		set_flow(flow if _pending_flow < 0 else _pending_flow)

func finish() -> void:
	state = "finished"
	pending_rejoin = false
	_pending_flow = -1
	_go({"drums": OFF, "bass": OFF, "harmony": OFF, "lead": OFF}, FINISH_FADE)

func stop() -> void:
	state = "off"
	for p: AudioStreamPlayer in stems.values():
		p.stop()
		p.stream = null

## Where in the loop the music should be at simulation time `t`.
func position_for(t: float) -> float:
	return fposmod(t, loop_seconds)

## The stems' playback position (seconds into the loop), or -1 with no stems.
func playback_position() -> float:
	var p: AudioStreamPlayer = stems.get("drums", stems.values()[0] if not stems.is_empty() else null)
	if p == null or not p.playing:
		return -1.0
	return fposmod(p.get_playback_position() + AudioServer.get_time_since_last_mix(), loop_seconds)

## Seconds the music is off the clock (wrapped into half a loop either way).
func drift() -> float:
	var at := playback_position()
	if at < 0.0:
		return INF
	var d := at - position_for(clock.seconds())
	return wrapf(d, -loop_seconds * 0.5, loop_seconds * 0.5)

## Stem gains the music is heading for (dB, before MIX_DB).
func target(stem: String) -> float:
	return float(_target.get(stem, OFF))

func _physics_process(_dt: float) -> void:
	if state != "run":
		return
	var bar := clock.bar()
	if bar != _last_bar:
		_last_bar = bar
		if pending_rejoin or absf(drift()) > DRIFT:
			_rejoin(bar)
	if _pending_flow >= 0 and clock.beat() >= _flow_beat:
		var up := _pending_flow > flow
		flow = _pending_flow
		_pending_flow = -1
		if "--audio-trace" in OS.get_cmdline_user_args():
			print("TA_MIX %.3f Flow %d" % [audio.time, flow])
		flow_changes.append({"flow": flow, "beat": clock.beat()})
		_go(LAYERS[flow], RISE if up else DROP)
		_cutoff = DRUM_CUTOFF[flow]

func _rejoin(bar: int) -> void:
	if pending_rejoin or absf(drift()) > DRIFT:
		_seek(position_for(clock.seconds()))
	pending_rejoin = false
	rejoins.append(bar)
	if audio != null:
		audio.set_duck("death_music", false)

func _seek(at: float) -> void:
	seeks += 1
	for p: AudioStreamPlayer in stems.values():
		p.play(at)

func _playing() -> bool:
	for p: AudioStreamPlayer in stems.values():
		if p.playing:
			return true
	return false

func _go(gains: Dictionary, seconds: float) -> void:
	for s: String in STEMS:
		_target[s] = float(gains.get(s, OFF))
		_rate[s] = maxf(absf(float(_target[s]) - maxf(float(_current[s]), -40.0)) / maxf(seconds, 0.01), 1.0)

func _process(dt: float) -> void:
	for s: String in STEMS:
		var cur := maxf(float(_current[s]), -40.0) if float(_target[s]) > float(_current[s]) else float(_current[s])
		cur = move_toward(cur, float(_target[s]), float(_rate[s]) * dt)
		if float(_target[s]) <= OFF + 1.0 and cur <= -40.0:
			cur = OFF
		_current[s] = cur
		var p: AudioStreamPlayer = stems.get(s, null)
		if p != null:
			p.volume_db = MIX_DB + cur
	var i := AudioServer.get_bus_index("MusicDrums")
	if i >= 0 and AudioServer.get_bus_effect_count(i) > 1:
		(AudioServer.get_bus_effect(i, 1) as AudioEffectLowPassFilter).cutoff_hz = _cutoff
		AudioServer.set_bus_effect_enabled(i, 1, _cutoff < 18000.0)
