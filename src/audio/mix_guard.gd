## Keeps the engine's mixer from reading a sound's volumes after the main
## thread freed them. Installed by Audio for the whole run; it costs one lock
## and unlock of the audio driver per frame.
##
## The defect is in the engine (Godot 4.7.2, servers/audio/audio_server.cpp).
## Every change of a playing sound's volume, pan or bus replaces that
## playback's "bus details" (bus names and volumes) with a new block: an
## AudioStreamPlayer3D does it on every physics frame, a wind or engine loop
## on every tick. The old block is freed by AudioServer::update() at the end
## of the next frame (_cleanup_lists). The mixer, on the audio driver's
## thread, loads the block's address and copies it in _mix_step with nothing
## that keeps it alive. A mix held up between the load and the end of the copy
## for longer than a frame (its thread lost the core) copies freed memory: a
## bus name that is no longer a name. The game then dies on the audio thread
## (signal 11 in AudioServer::thread_find_bus_index; the engine's crash
## handler adds "The caller thread can't call the function
## propagate_notification()", because it notifies the scene tree from that
## thread), or it damages the heap and dies a little later somewhere else.
## At a display's frame rate the mix must stall for more than a frame (17 ms
## at 60 frames a second) at exactly that copy; headless at --fixed-fps a
## frame takes a fraction of a millisecond, and on a busy host it happened
## (tests/edge_jumps, 2026-12-07).
##
## The fix: the audio drivers mix while they hold the driver's lock
## (AudioDriver::lock, which is AudioServer.lock()), and none sleeps with it
## (read in the engine's source for WASAPI, PulseAudio, ALSA and the headless
## dummy driver: the ones this game runs on).
## Taking that lock once per frame means no mix that began before this point
## of the frame is still running. What the last frame replaced is freed at
## the end of this frame, after the handshake, and a mix that starts later
## loads the block that replaced it. So no mix holds a block across the frame
## that frees it, however long the mix is stalled. The wait is at most the
## rest of one mix step.
## tools/audio/mix_race.sh shows the crash without the guard and none with it.
class_name MixGuard
extends RefCounted

## Frames the handshake has run on (tests read it: it must advance every
## frame, paused or not).
static var handshakes := 0
## Off only for tools/audio/mix_race.gd, to show the crash.
static var enabled := true

static var _tree_id := 0

## Install the per-frame handshake on this scene tree (once; later calls do nothing).
static func install(tree: SceneTree) -> void:
	if tree == null or tree.get_instance_id() == _tree_id:
		return
	_tree_id = tree.get_instance_id()
	# process_frame is emitted once every frame, also while the tree is paused.
	tree.process_frame.connect(MixGuard._handshake)

static func installed(tree: SceneTree) -> bool:
	return tree != null and tree.get_instance_id() == _tree_id and tree.process_frame.is_connected(MixGuard._handshake)

static func _handshake() -> void:
	if not enabled:
		return
	AudioServer.lock()            # waits for a mix in flight, at most one mix step
	AudioServer.unlock()
	handshakes += 1
