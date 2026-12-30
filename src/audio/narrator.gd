## The narrator: plays a line by its story id (the design notes,
## parsed into assets/audio/lines.json by tools/audio/parse_lines.py) on the
## Voice bus, with a subtitle when subtitles are on. One voice channel, so two
## lines never overlap; the rules are the story document's section 6:
##
##   priority  0 cards and story moments  1 Dispatch events  2 mid-level lines
##             3 finish and results       4 intro            5 death quips
##             6 checkpoint, Flow, near miss, idle         7 restart, retry
##   busy      0 waits up to 4 s, 1 and 2 up to 1.5 s, 3 for the channel; 4 to 7 drop
##   cut       a death (5) or a finish (3) cuts a playing priority 6 line; nothing
##             else interrupts, so a death quip never talks over a story line
##   gaps      2 s of silence before a 5 to 7 line; one priority 6 line per 8 s;
##             6 s between a Spectator and a Dispatch reaction
##   restart   restart() cuts the line with a 60 ms fade, removes its subtitle on
##             the same frame and drops everything waiting
##   ducking   a line of 0.8 s or more ducks the music 6 dB (Audio "voice" duck)
##
## The Commentary setting filters what plays: "full" everything, "less" every
## second trigger of the frequent kinds (deaths, reactions, restarts, mid-level
## and Dispatch event lines), "story" only priority 0, "off" nothing.
##
## A line without an audio file still shows its subtitle, for about the time it
## would take to say (three words a second). Timing runs on the frames' delta
## (game time), never the wall clock; a test sets `manual` and calls advance().
class_name Narrator
extends Node

signal line_started(id: String)
signal line_ended(id: String, cut: bool)

const LINES := "res://assets/audio/lines.json"
const VOICE_DIR := "res://assets/audio/voice/"
const WAIT := {0: 4.0, 1: 1.5, 2: 1.5, 3: 30.0}
const SILENCE_BEFORE_REACTION := 2.0
const PRIORITY6_EVERY := 8.0
const CROSS_SPEAKER_GAP := 6.0
const CUT_FADE := 0.06
const OPENING_GAIN_DB := 2.5
const SUBTITLE_EXTRA := 0.3
const NO_DUCK_UNDER := 0.8
const HEARD_AT := 0.9
## Kinds that "Less" thins to every second trigger.
const LESS_THINNED := ["death", "reaction", "restart", "mid", "dispatch_event"]
const AMBER := Color(1.0, 0.68, 0.12)

var audio: Audio
var lines := {}                       # id -> {speaker, text, category, priority, bank}
## Where commentary and subtitles come from (a GameSettings, or anything with
## those two fields); when null, the fields below are used.
var settings: Object = null
var commentary := "full"
var subtitles := true
var manual := false                   # a test drives advance() itself
var time := 0.0
var current := {}                     # the line playing: {id, speaker, priority, category, started, until, length, audio}
var log: Array[Dictionary] = []       # {id, outcome, t}: what happened to every request (read by tests)
var heard := {}                       # priority 0 lines heard to 90 %
var subtitle_text := ""               # what the subtitle shows now ("" when hidden)
var subtitle_speaker := ""
var plate: SubtitlePlate              # the subtitle on screen (src/audio/subtitle_plate.gd)

var _incoming: Array[Dictionary] = []
var _seq := 0
var _last_end := -INF
var _last_end_by := {}                # speaker -> time their last line ended
var _last_p6 := -INF
var _less := {}                       # category -> triggers seen under "less"
var _bags := {}                       # bank -> ids left to draw
var _recent := {}                     # bank -> last three drawn
var _rng := RandomNumberGenerator.new()
var _player: AudioStreamPlayer
var _fade_left := 0.0
var _fade_from_db := 0.0
var _sub_until := 0.0
var _layer: CanvasLayer

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 12
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(LINES))
	if data is Dictionary:
		lines = data.lines
	else:
		push_warning("Narrator: %s is missing; no lines" % LINES)

func _ready() -> void:
	_player = AudioStreamPlayer.new()
	# Avoid decoding a whole voice line on the frame when the cue fires.
	if OS.has_feature("web"):
		_player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	_player.bus = "Voice"
	add_child(_player)
	_build_subtitle()

func _process(dt: float) -> void:
	if not manual:
		advance(dt)

# --- Requests ------------------------------------------------------------------

## Ask for a line. Options: delay (seconds before it may start), subtitle
## (false: someone else shows the text). Returns "unknown", "filtered" or
## "queued"; what happened in the end is in `log`.
func say(id: String, opts := {}) -> String:
	var line: Dictionary = lines.get(id, {})
	if line.is_empty():
		_note(id, "unknown")
		return "unknown"
	if not allowed(line):
		_note(id, "filtered")
		return "filtered"
	_seq += 1
	var at := time + float(opts.get("delay", 0.0))
	var p := int(line.priority)
	# A broadcast waits out the final level call even if a story moment
	# delayed it. Never let a timer discard the closing card.
	var deadline := INF if line.category == "card" else at + float(WAIT.get(p, 0.0))
	_incoming.append({"id": id, "line": line, "at": at, "deadline": deadline, "seq": _seq, "opts": opts})
	return "queued"

## Whether the Commentary setting lets this line through (counts "less" triggers).
func allowed(line: Dictionary) -> bool:
	var mode := _commentary()
	if mode == "off":
		return false
	if mode == "story":
		return int(line.priority) == 0
	if mode == "less" and String(line.category) in LESS_THINNED:
		var n := int(_less.get(line.category, 0)) + 1
		_less[line.category] = n
		return n % 2 == 1
	return true

## Draw the next line of a bank without repeats (a shuffled bag; on refill the
## last three drawn cannot come first). Returns "" for an empty bank.
func pick(bank: String) -> String:
	var left: Array = _bags.get(bank, [])
	if left.is_empty():
		var all: Array = []
		for id: String in lines:
			if String(lines[id].bank) == bank:
				all.append(id)
		if all.is_empty():
			return ""
		all.sort()
		for i in range(all.size() - 1, 0, -1):
			var j := _rng.randi_range(0, i)
			var t: Variant = all[i]
			all[i] = all[j]
			all[j] = t
		var recent: Array = _recent.get(bank, [])
		if all.size() > recent.size():
			var front := all.filter(func(x: Variant) -> bool: return not x in recent)
			var back := all.filter(func(x: Variant) -> bool: return x in recent)
			all = front + back
		left = all
	var id := String(left.pop_front())
	_bags[bank] = left
	var r: Array = _recent.get(bank, [])
	r.append(id)
	if r.size() > 3:
		r.pop_front()
	_recent[bank] = r
	return id

## The first line of a bank in id order (the `.01` line that names the rule).
func first_of(bank: String) -> String:
	var all: Array = []
	for id: String in lines:
		if String(lines[id].bank) == bank:
			all.append(id)
	all.sort()
	return String(all[0]) if not all.is_empty() else ""

func busy() -> bool:
	return not current.is_empty()

## A restart: the playing line is cut (60 ms fade, subtitle gone this frame) and
## nothing waiting survives. Priority 0 lines cut this way stay unheard.
func restart() -> void:
	for c in _incoming:
		_note(String(c.id), "dropped:restart")
	_incoming.clear()
	if not current.is_empty():
		_end(true)
	_hide_subtitle()

func stop() -> void:
	_incoming.clear()
	current = {}
	if _player != null:
		_player.stop()
		_player.stream = null
	_hide_subtitle()

# --- The channel ---------------------------------------------------------------

func advance(dt: float) -> void:
	time += dt
	if _fade_left > 0.0 and _player != null:
		_fade_left -= dt
		_player.volume_db = lerpf(-60.0, _fade_from_db, clampf(_fade_left / CUT_FADE, 0.0, 1.0))
		if _fade_left <= 0.0:
			_player.stop()
			_player.volume_db = 0.0
	if not current.is_empty():
		if int(current.priority) == 0 and time >= float(current.started) + HEARD_AT * float(current.length):
			heard[current.id] = true
		if time >= float(current.until):
			_end(false)
	if _sub_until > 0.0 and time >= _sub_until:
		_hide_subtitle()
	_resolve()

func _resolve() -> void:
	var ready_now: Array[Dictionary] = []
	for c in _incoming:
		if time >= float(c.at):
			ready_now.append(c)
	if ready_now.is_empty():
		return
	ready_now.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.line.priority) < int(b.line.priority) or (int(a.line.priority) == int(b.line.priority) and int(a.seq) < int(b.seq)))
	for c in ready_now:
		var p := int(c.line.priority)
		var cut_for_it := false
		if not current.is_empty() and (p == 5 or p == 3) and int(current.priority) == 6:
			_end(true)
			cut_for_it = true
		if current.is_empty():
			var why := "" if cut_for_it else _gap_rule(c.line)
			if why == "":
				_incoming.erase(c)
				_start(c)
				continue
			if p >= 4:
				_incoming.erase(c)
				_note(String(c.id), "dropped:" + why)
				continue
		if p <= 3 and time <= float(c.deadline):
			continue                          # waits for the channel
		_incoming.erase(c)
		_note(String(c.id), "dropped:busy" if not current.is_empty() else "dropped:late")

func _gap_rule(line: Dictionary) -> String:
	var p := int(line.priority)
	if p >= 5 and time - _last_end < SILENCE_BEFORE_REACTION:
		return "gap"
	if p == 6 and time - _last_p6 < PRIORITY6_EVERY:
		return "gap6"
	if p >= 5:
		var other := "spectator" if String(line.speaker) == "dispatch" else "dispatch"
		if time - float(_last_end_by.get(other, -INF)) < CROSS_SPEAKER_GAP:
			return "speaker_gap"
	return ""

func _start(c: Dictionary) -> void:
	var line: Dictionary = c.line
	var id := String(c.id)
	var stream := voice_stream(id, String(line.speaker))
	var length := stream.get_length() if stream != null else estimate(String(line.text))
	current = {"id": id, "speaker": String(line.speaker), "priority": int(line.priority), "category": String(line.category),
		"started": time, "until": time + length, "length": length, "audio": stream != null}
	if int(line.priority) == 6:
		_last_p6 = time
	_fade_left = 0.0
	if stream != null and _player != null and not (audio != null and audio.muted):
		_player.stream = stream
		# Only the first call at the start of each Night Shift level.
		var opening := id.begins_with("w1.") and id.ends_with(".intro.a")
		_player.volume_db = OPENING_GAIN_DB if opening else 0.0
		_player.play()
	if audio != null and length >= NO_DUCK_UNDER:
		audio.set_duck("voice", true)
	if bool(c.opts.get("subtitle", true)) and _subtitles_on():
		_show_subtitle(String(line.speaker), String(line.text), time + length + SUBTITLE_EXTRA)
	_note(id, "played" if stream != null else "played:subtitle_only")
	line_started.emit(id)

func _end(cut: bool) -> void:
	var id := String(current.id)
	_last_end = time
	_last_end_by[String(current.speaker)] = time
	if not cut and int(current.priority) == 0:
		heard[id] = true
	if cut:
		_note(id, "cut")
		_fade_from_db = _player.volume_db if _player != null else 0.0
		_fade_left = CUT_FADE
		_hide_subtitle()
		if int(current.priority) == 0:
			heard.erase(id)
	current = {}
	if audio != null:
		audio.set_duck("voice", false)
	line_ended.emit(id, cut)

## The voice file of a line, or null (then the line is subtitle-only).
func voice_stream(id: String, speaker: String) -> AudioStream:
	var path := "%s%s/%s.ogg" % [VOICE_DIR, speaker, id]
	if not ResourceLoader.exists(path):
		return null
	return load(path) as AudioStream

## Seconds a line without a file is shown: about three words a second.
static func estimate(text: String) -> float:
	var words := text.split(" ", false).size()
	return maxf(1.2, float(words) / 3.0 + 0.4)

## Ids with a voice file, in line-bank order.
func lines_with_audio() -> Array:
	var out: Array = []
	for id: String in lines:
		if ResourceLoader.exists("%s%s/%s.ogg" % [VOICE_DIR, String(lines[id].speaker), id]):
			out.append(id)
	return out

## Play a line now, past every rule (the --sound-review run). Returns its length.
func review_line(id: String) -> float:
	if not current.is_empty():
		_end(true)
	var line: Dictionary = lines.get(id, {})
	if line.is_empty():
		return 0.0
	_seq += 1
	_start({"id": id, "line": line, "at": time, "deadline": time, "seq": _seq, "opts": {}})
	return float(current.length)

func _commentary() -> String:
	if settings != null:
		var v: Variant = settings.get("commentary")
		if v != null:
			return String(v)
	return commentary

func _subtitles_on() -> bool:
	if settings != null:
		var v: Variant = settings.get("subtitles")
		if v != null:
			return bool(v)
	return subtitles

func _note(id: String, outcome: String) -> void:
	log.append({"id": id, "outcome": outcome, "t": snappedf(time, 0.001)})
	if log.size() > 2000:
		log = log.slice(log.size() - 2000)

## The last outcome logged for an id ("" when never asked).
func outcome_of(id: String) -> String:
	for i in range(log.size() - 1, -1, -1):
		if String(log[i].id) == id:
			return String(log[i].outcome)
	return ""

# --- Subtitles -----------------------------------------------------------------

## The subtitle is a SubtitlePlate (src/audio/subtitle_plate.gd) in the HUD's
## subtitle slot: the speaker's name, then the line, on a plate.
func _build_subtitle() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 20
	_layer.name = "Subtitles"
	add_child(_layer)
	plate = SubtitlePlate.new()
	_layer.add_child(plate)

func _show_subtitle(speaker: String, text: String, until: float) -> void:
	subtitle_speaker = speaker
	subtitle_text = ("DISPATCH  " + text) if speaker == "dispatch" else text
	_sub_until = until
	if plate != null:
		plate.show_line(speaker, text, maxf(until - time, 0.0))

func _hide_subtitle() -> void:
	subtitle_text = ""
	subtitle_speaker = ""
	_sub_until = 0.0
	if plate != null and plate.text != "":
		plate.hide_line()
