## One clock for an attempt. Only a real roof contact can collect, fire or
## start a warning. The last hit never spills into the next stage.
class_name ArenaFight
extends RefCounted

const OPENING := 0.4
const SAFE_START := LevelValidator.RESTART_SAFE_TIME

var arena: ArenaPlan
var stage := 0
var hp: int
var cargo := 0
var shots := 0
var deliveries := 0
var time := 0.0
var collected := {}
var stood := {}
var leaving := {}
var gone := {}
var marked: Array[String] = []
var attack := ""
var due := INF
var ready_at := 0.0
var attacks := 0
var shield := true
var absorbed := 0
var contacted := false
var wave_at := 0.0
var last_fork := ""

func _init(p_arena: ArenaPlan, checkpoint := 0) -> void:
	arena = p_arena
	stage = checkpoint
	hp = int(spec().hp)
	ready_at = OPENING

func spec() -> Dictionary:
	return arena.stages[stage]

func won() -> bool:
	return hp == 0

## A collected roof recharges only after a circuit of the road.
func available(key: String) -> bool:
	return arena.items.has(key) and time >= float(collected.get(key, 0.0))

## Returns the number of shells fired this tick. A full bag leaves a
## collectible in place. A volley costs the whole bag, including overkill.
func land(key: String) -> int:
	if won() or gone.has(key):
		return 0
	if available(key) and cargo < arena.capacity:
		cargo += 1
		collected[key] = time + arena.path.length / arena.pace
	if not arena.targets.has(key) or cargo == 0:
		return 0
	var count := cargo
	shots += count
	deliveries += 1
	if count >= arena.recharge:
		shield = true
	cargo = 0
	hp = maxi(0, hp - count)
	if hp == 0:
		attack = ""
		due = INF
		marked.clear()
		if stage + 1 < arena.stages.size():
			stage += 1
			hp = int(spec().hp)
			ready_at = time + 0.7
	return count

## Teach the pickup and first volley before the first lock. The hold
## timer still runs on every roof, including the starting truck.
func advance(dt: float, roof: String, station: float) -> void:
	time += dt
	if roof == "" or gone.has(roof) or won():
		return
	stood[roof] = float(stood.get(roof, 0)) + dt
	if stood[roof] >= arena.hold and not leaving.has(roof):
		leaving[roof] = time + LevelCatalog.LEAVE_SIGNAL
	if stage == 0 and deliveries == 0:
		return
	if last_fork != "" and arena.after(roof) != last_fork:
		last_fork = ""
	if time >= ready_at and attack == "":
		var fork := bool(spec().get("fork", false))
		if fork:
			var item := arena.after(roof)
			var bypass: Variant = arena.forks.find_key(item)
			if bypass == null or item == last_fork or gone.has(item) or gone.has(bypass):
				return
			# Lock one side on approach. Keep the other open for the
			# whole jump, even if the runner waits out the strike.
			last_fork = item
			marked.append(item if attacks % 3 != 0 else bypass)
			if spec().attack == "press":
				marked.append(roof)
		attack = spec().attack
		contacted = false
		due = maxf(time + float(spec().warn), SAFE_START)
		if attack == "pulse":
			wave_at = station + arena.pace * (due - time) + ArenaStrike.SWEEP_LEAD
		elif not fork:
			marked.append(roof)
			if attack == "press":
				marked.append(arena.after(roof))

## One open branch for the landing chevron and the fork dodges.
func landing(roof: String) -> String:
	var key := arena.after(roof)
	if marked.has(key) or gone.has(key):
		var bypass: Variant = arena.forks.find_key(key)
		if bypass != null and not marked.has(bypass) and not gone.has(bypass):
			return bypass
	return key

func wave_s() -> float:
	return wave_at - ArenaStrike.SWEEP_SPEED * (time - due)

## Judge the same approaching bar on both sides of the loop seam.
func wave_distance(station: float) -> float:
	return wrapf(wave_s() - station, -arena.path.length * 0.5, arena.path.length * 0.5)

## A van closing on the sweep at 23 m/s covers another roof length
## on takeoff. Wait if a double jump would land just as the bar arrives.
func wait_for_bar(station: float, roof: String) -> bool:
	if attack != "pulse":
		return false
	var until_landing := (wave_distance(station) - arena.spacing(roof)) / (arena.pace + ArenaStrike.SWEEP_SPEED)
	return until_landing > 1.05 and until_landing < 2.3

func strike() -> void:
	attacks += 1
	ready_at = time + float(spec().rest)
	due = INF
	attack = ""
	marked.clear()

## A shield blocks a whole attack (including the second pad of a press).
## Only a second, separate contact before the next delivery can kill.
func contact(parts: Array[ArenaStrike], feet: Vector3, height: float) -> String:
	if time < due or contacted:
		return ""
	for part in parts:
		if part.touches(feet, height):
			contacted = true
			if shield:
				shield = false
				absorbed += 1
				return "blocked"
			return attack
	return ""
