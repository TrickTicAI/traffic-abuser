## The Coin Magnet on a level of the level system. That system keeps its own
## coins (LevelRun.coins, a LevelCoins: `places` is where each coin that can
## be taken is now, `nodes` its model; LevelRun.score.coin(id) takes one), so
## here the magnet is done from outside, after the level's own tick: a coin
## within the magnet's radius is drawn toward the runner at the magnet's speed
## and taken when it arrives. On a course without those members this does
## nothing (a track's own coins are Collectibles, which have the magnet built in).
class_name LevelCoinMagnet
extends RefCounted

const ARRIVE := 0.5               # metres from the runner's middle at which a drawn coin is taken

var drawn := {}                   # coin id -> Vector3: where a coin pulled off its place is now

func reset() -> void:
	drawn.clear()

func tick(course: Node, player: Player, abilities: Abilities, dt: float) -> void:
	if course == null or player == null or not abilities.active("coin_magnet") or not player.alive:
		drawn.clear()             # the magnet is off: a coin on its way is back at its place on the level's next tick
		return
	var coins: Variant = course.get("coins")
	var score: Variant = course.get("score")
	if not coins is Node or not score is Object or not (score as Object).has_method("coin"):
		return
	var places: Variant = (coins as Node).get("places")
	var nodes: Variant = (coins as Node).get("nodes")
	if not places is Dictionary or not nodes is Dictionary:
		return
	var magnet := AbilityData.tuned("coin_magnet")
	var middle := player.capsule_centre()
	var step := (float(magnet.pull_speed) + player.linear_velocity.length()) * dt
	for id: String in drawn.keys():
		if not (places as Dictionary).has(id):
			drawn.erase(id)        # taken some other way, or out of the world
	for id: String in places:
		var at: Vector3 = drawn.get(id, places[id])
		if not drawn.has(id) and at.distance_to(middle) > float(magnet.radius):
			continue
		at = at.move_toward(middle, step)
		if at.distance_to(middle) <= ARRIVE:
			drawn.erase(id)
			(score as Object).call("coin", id)
			abilities.sound.emit("coin.take")
		else:
			drawn[id] = at
			var n: Variant = (nodes as Dictionary).get(id)
			if n is Node3D:
				(n as Node3D).global_position = at      # a marker, not a body: it is drawn where the magnet has it
