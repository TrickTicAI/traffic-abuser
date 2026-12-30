## Shows the engine's mixer race that MixGuard closes (src/audio/mix_guard.gd),
## and that the guard closes it. Not part of the test suite: whether the crash
## comes in a given run is up to the host's scheduler, so one clean run proves
## nothing. The suite checks instead that the guard is installed and runs on
## every frame (tests/audio.gd, and tests/check.gd for every test with sound).
##
## It plays many looping tones and changes every one's volume on every frame,
## with frames as fast as the machine makes them. The crash needs the audio
## thread to lose its core in the middle of a mix while the main thread keeps
## running: tools/audio/mix_race.sh arranges that on two cores (the main
## thread alone on one, every other thread on the second with three busy
## loops).
##
##   tools/audio/mix_race.sh 0 120     # no guard: the engine dies
##   tools/audio/mix_race.sh 1 120     # the guard: MIX_RACE {"survived": true, ...}
##
## Without the guard the mixer reads a freed block of volumes and bus names.
## What follows depends on what the freed memory holds by then: signal 11 on
## the audio thread in AudioServer::thread_find_bus_index (what tests/edge_jumps
## hit), signal 11 on the main thread when it frees a block, or the C library
## stopping the game with "corrupted size vs. prev_size", "malloc(): corrupted
## top size" or "corrupted double-linked list".
##   --seconds=N   wall-clock seconds to run (default 60)
##   --players=N   looping sounds (default 600)
##   --guard=0|1   the per-frame handshake (default 1)
extends SceneTree

var players: Array[AudioStreamPlayer] = []
var seconds := 60.0
var frames := 0
var began := 0

func _initialize() -> void:
	var count := 600
	var guard := true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seconds="):
			seconds = float(a.trim_prefix("--seconds="))
		elif a.begins_with("--players="):
			count = int(a.trim_prefix("--players="))
		elif a.begins_with("--guard="):
			guard = a.trim_prefix("--guard=") != "0"
	MixGuard.enabled = guard
	MixGuard.install(self)
	# A short looping tone: cheap to mix, so the mixer spends more of its time
	# on the bookkeeping this is about.
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	var data := PackedByteArray()
	data.resize(2 * 2205)
	for i in 2205:
		data.encode_s16(2 * i, int(sin(TAU * 220.0 * float(i) / 22050.0) * 2000.0))
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = 2205
	for i in count:
		var p := AudioStreamPlayer.new()
		p.stream = stream
		root.add_child(p)
		players.append(p)
	began = Time.get_ticks_msec()
	print("mix_race: %d sounds, guard %s, %.0f s" % [count, "on" if guard else "off", seconds])

func _process(_dt: float) -> bool:
	frames += 1
	if frames == 2:                       # the tree runs now: a sound can play
		for i in players.size():
			players[i].play()
	# Every volume change replaces that playback's bus details in the engine.
	var db := -30.0 + float(frames % 16)
	for p in players:
		p.volume_db = db
	if float(Time.get_ticks_msec() - began) / 1000.0 < seconds:
		return false
	print("MIX_RACE ", JSON.stringify({"survived": true, "frames": frames, "handshakes": MixGuard.handshakes, "guard": MixGuard.enabled}))
	for p in players:
		p.stop()
		p.stream = null
	return true
