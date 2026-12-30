## The game's first scene (project.godot run/main_scene). Started with run
## flags (any user argument after `--` except --menus, and none with
## --first-run-demo) it hands over to the
## Game scene at once, as App did, so tests, bots, recordings and the build
## checks start a run exactly as before. Otherwise it puts the loading sign up
## on the first frame and loads the menus (App) on a loader thread while the
## sign's indicator moves, then hands over to them.
##
## Loading the menus means compiling their scripts and the level system's
## (about 0.65 s on the machine without a graphics card), after the engine's
## own start (about 0.7 s there), before which only the engine's boot splash
## can show.
extends Control

const APP_SCENE := "res://src/ui/app.tscn"
const GAME_SCENE := "res://main.tscn"

var sign_screen: LoadingScreen

func _ready() -> void:
	if _run_flags():
		get_tree().change_scene_to_file.call_deferred(GAME_SCENE)
		return
	set_anchors_preset(Control.PRESET_FULL_RECT)
	sign_screen = LoadingScreen.new()
	add_child(sign_screen)
	sign_screen.open_game("LOADING")
	if ResourceLoader.load_threaded_request(APP_SCENE) != OK:
		get_tree().change_scene_to_file.call_deferred(APP_SCENE)
		set_process(false)
		return
	if OS.has_environment("TA_LOAD_TIMES"):
		_report_drawn()

func _process(_dt: float) -> void:
	var status := ResourceLoader.load_threaded_get_status(APP_SCENE)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	set_process(false)
	var scene := ResourceLoader.load_threaded_get(APP_SCENE) as PackedScene
	if scene != null:
		get_tree().change_scene_to_packed.call_deferred(scene)
	else:
		get_tree().change_scene_to_file.call_deferred(APP_SCENE)

## What App.has_run_flags() says, without loading App (--first-run-demo
## plays from the menus, with its own arguments).
static func _run_flags() -> bool:
	if "--first-run-demo" in OS.get_cmdline_user_args():
		return false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a != "--menus":
			return true
	return false

func _report_drawn() -> void:
	await RenderingServer.frame_post_draw
	print("TA_LOAD " + JSON.stringify({"what": "boot_sign", "drawn_ms": Time.get_ticks_msec()}))
