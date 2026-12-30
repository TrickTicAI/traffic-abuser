## Every goal grants its name as an equippable title. The id comes from
## the stat and threshold, independent of ordering and display copy.
class_name Career
extends RefCounted

# stat, target, label, title
const GOALS := [
	["air", 1, "Land an air trick", "Freestyler"],
	["air", 25, "Land air tricks", "Hang Time"],
	["air", 150, "Land air tricks", "Air Marshal"],
	["punch", 10, "Land punches", "Heavy Hands"],
	["spin", 10, "Land spins", "Turntable"],
	["tuck", 10, "Land tucks", "Compact"],
	["wave", 10, "Land waves", "Crowd Favourite"],
	["variety", 10, "Switch tricks in or between jumps", "Mix Master"],
	["risk", 15, "Trick across a long gap or big drop", "Leap of Faith"],
	["secret", 1, "Find a violet coin", "Side Hustle"],
	["secret", 4, "Find violet coins", "Prospector"],
	["secret", 8, "Find violet coins", "Treasure Hunter"],
	["secret", 16, "Find violet coins", "Vault Keeper"],
	["clears", 1, "Finish a level", "Clocked In"],
	["clears", 10, "Finish runs", "Regular"],
	["clears", 50, "Finish runs", "Long Haul"],
	["clean", 5, "Finish without dying", "Safe Hands"],
	["clean", 25, "Finish without dying", "Untouchable"],
	["flow", 10, "Reach Flow 4 and finish", "Slipstream"],
	["coins", 50, "Carry coins to the finish", "Collector"],
	["coins", 300, "Carry coins to the finish", "Payday"],
	["points", 50000, "Bank points", "High Roller"],
	["points", 500000, "Bank points", "Half a Million"],
	["stars", 12, "Earn campaign stars", "Rising Star"],
	["stars", 36, "Earn campaign stars", "Constellation"],
	["night", 8, "Clear distinct Night Shift levels", "Dock Boss"],
	["dry", 8, "Clear distinct Dry Run levels", "Dust Devil"],
	["brutal", 5, "Finish on Road Rage", "Road Warrior"],
	["dare", 8, "Complete dares", "Daredevil"],
	["daily", 1, "Finish a daily", "Early Bird"],
	["streak", 3, "Keep a daily streak", "On Schedule"],
	["streak", 7, "Keep a daily streak", "Seven Days"],
	["rush", 3, "Beat extra traffic", "Lane Splitter"],
	["float", 3, "Beat low gravity", "Moonwalker"],
	["life", 3, "Beat one life", "Survivor"],
	["mirror", 3, "Beat mirror", "Looking Glass"],
	["secret", 18, "Find violet coins", "Full Set"],
	["after_hours", 1, "Finish an After Hours course", "Night Owl"],
	["extreme", 1, "Finish on Extreme", "Overdrive"],
	["extreme", 10, "Finish runs on Extreme", "Redline"],
	["extreme_clean", 1, "Beat Extreme without dying", "Razor Sharp"],
	["chain", 10, "Land two or more tricks in a jump", "Double Act"],
]

static func id(goal: Array) -> String:
	return "%s/%d" % [goal[0], goal[1]]

static func earned(save: Progress, goal: Array) -> bool:
	return save.data.get("titles", {}).has(id(goal))

static func title(save: Progress) -> String:
	return save.data.get("titles", {}).get(save.data.get("wearing", ""), "")

static func wave_open(save: Progress) -> bool:
	return int(save.data.get("career", {}).get("air", 0)) >= 10

static func _credit(save: Progress, gains: Dictionary) -> Array:
	var stats: Dictionary = save.data.get_or_add("career", {})
	for stat: String in gains:
		stats[stat] = int(stats.get(stat, 0)) + int(gains[stat])
	var titles: Dictionary = save.data.get_or_add("titles", {})
	var news := []
	for goal: Array in GOALS:
		if int(stats.get(goal[0], 0)) >= int(goal[1]) and not earned(save, goal):
			titles[id(goal)] = goal[3]
			news.append(goal[3])
			if not save.data.has("wearing"):
				save.data.wearing = id(goal)
	return news

static func found(save: Progress, level: String) -> bool:
	return save.data.get("secrets", {}).has(level)

static func collect(save: Progress, level: String) -> Array:
	if found(save, level):
		return []
	save.data.get_or_add("secrets", {})[level] = true
	var news := _credit(save, {"secret": 1})
	save.save()
	save.changed.emit()
	return news

static func tricks(save: Progress, moves: Array, varied: bool, risky: bool) -> Array:
	var locked := not wave_open(save)
	var gains := {"air": moves.size(), "chain": int(moves.size() > 1), "variety": int(varied), "risk": int(risky)}
	for move: String in moves:
		gains[move] = int(gains.get(move, 0)) + 1
	var news := _credit(save, gains)
	if locked and wave_open(save):
		news.append("Wave trick unlocked")
	save.save()
	save.changed.emit()
	return news

static func finish(save: Progress, run: Dictionary) -> Array:
	var stats: Dictionary = save.data.get_or_add("career", {})
	var spec: Dictionary = run.get("challenge", {})
	var gains := {"clears": 1, "points": run.get("score", 0), "clean": int(run.get("deaths", 0) == 0),
		"coins": run.get("coins", []).size(), "flow": int(run.get("best_flow", 0) == 4),
		"brutal": int(run.difficulty == "brutal"), "dare": int(run.get("badges", {}).get("dare", false))}
	if run.difficulty == LevelCatalog.EXTREME:
		gains.extreme = 1
		gains.extreme_clean = gains.clean
	if run.get("index", 0) == LevelCatalog.AFTER_HOURS:
		gains.after_hours = 1
	stats.night = save.levels_finished(1)
	stats.dry = save.levels_finished(2)
	stats.stars = 0
	for level: String in save.data.levels:
		stats.stars += save.stars(level)
	if not spec.is_empty():
		gains[spec.mode] = 1
		if spec.has("day"):
			gains.daily = 1
			stats.streak = maxi(int(stats.get("streak", 0)), int(save.data.streak))
	return _credit(save, gains)
