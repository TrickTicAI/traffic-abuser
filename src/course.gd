## What Game runs: a road with traffic that can rebuild itself at a section
## (the start, or a checkpoint) and that knows what happens along the way.
##
## Game only calls these methods and reads these properties, so any Node3D
## with the same members works (the level system's LevelRun). This class is the
## base of the core's own courses (TrackCourse) and a convenient base for others.
##
##   build(game)             make the road and statics as children; set `road`
##   place(section) -> Vehicle   clear and rebuild the traffic of that section
##                           (0 is the start) and return the vehicle the
##                           player starts on; set `traffic`
##   begin()                 the tick of the first input (level restarts only)
##   tick(player, dt)        every running physics tick, after Game has updated
##                           game.run_time and game.player_s
##   signals                 checkpoint_reached(index, seconds), finished(seconds), failed(reason)
##   properties              id, title, road, traffic, finish_s, kill_depth,
##                           restart_section (the section a retry returns to),
##                           start_local (optional: where on the start vehicle
##                           the player stands, in its frame; Vector3.INF = the
##                           vehicle's own stand point), collectibles (optional:
##                           the course's coins and pickups, a Collectibles; Game
##                           banks them at a checkpoint and pays them at the finish)
class_name Course
extends Node3D

@warning_ignore("unused_signal")
signal checkpoint_reached(index: int, seconds: float)
@warning_ignore("unused_signal")
signal finished(seconds: float)
@warning_ignore("unused_signal")
signal failed(reason: String)

var id := ""
var title := ""
var road: Road
var traffic: Traffic
var finish_s := 0.0
var kill_depth := 25.0
var restart_section := 0
var start_local := Vector3.INF
var collectibles: Collectibles = null

func build(_game: Node) -> void:
	pass

func place(_section: int) -> Vehicle:
	return null

func begin() -> void:
	pass

func tick(_player: Player, _dt: float) -> void:
	pass
