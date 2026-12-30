## The ramp wreck (hazard type `ramp_wreck`): a wrecked car carrier lying on
## the rocks of a slide in lane `lanes[0]`, its rear on the road at `at`, its
## deck rising `height` metres over `length` metres along the road (5.5 m over
## 20 m is about 15 degrees). The deck is safe to run up and leave from the
## top; nothing in the plan depends on it (it is an optional speed check), and
## no traffic drives where it lies. The bot sees its high end as a place to
## stand (top()). Its rear corners carry hazard lamps that
## flash while the runner is within `sight` metres, so the way over reads from
## far off. Model: the carrier art tipped onto the deck when it exists, else a
## grey box of the carrier's footprint.
extends Hazard

const WIDTH := 2.6
const DECK := 0.5
## The bot stands on the deck's high end: this many metres of it, as one flat spot.
const TOP := 5.0
const RUST := Color(0.45, 0.25, 0.16)

var deck: StaticBody3D
var angle := 0.0
var length := 20.0
var height := 5.5

func _build() -> void:
	length = float(params.length)
	height = float(params.height)
	angle = atan2(height, length)
	var x := run.def.lane_offset(float(data.lanes[0]))
	var slope := sqrt(length * length + height * height)
	deck = StaticBody3D.new()
	deck.name = "Deck"
	deck.collision_layer = Layers.STATIC_SAFE
	deck.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(WIDTH, DECK, slope)
	cs.shape = shape
	deck.add_child(cs)
	# The deck's top surface runs from the road at the rear to `height` at the front.
	deck.transform = Transform3D(Basis(Vector3.RIGHT, angle), Vector3(x, height * 0.5 - DECK * 0.5 / cos(angle), -length * 0.5))
	add_child(deck)
	var art := model("carrier")
	if art != null:
		# The carrier on its wheels, tipped so its upper deck (3.8 m) is the ramp; its front is on the rocks.
		art.position = Vector3(0.0, -3.8 + DECK * 0.5, 0.0)
		deck.add_child(art)
	else:
		box(deck, Vector3(WIDTH, DECK, slope), Vector3.ZERO, flat_material(RUST))
		grey_box(deck, Vector3(WIDTH, 2.4, 3.0), Vector3(0.0, -1.5, -slope * 0.5 + 1.5))
	# The rocks it lies on: a pile under its front half.
	for i in 4:
		var u := 0.55 + 0.15 * float(i)
		box(self, Vector3(WIDTH + 1.2, height * u, 2.6), Vector3(x + (0.4 if i % 2 == 0 else -0.4), height * u * 0.5, -length * u), flat_material(Color(0.52, 0.4, 0.32)))
	for side in [-1.0, 1.0]:
		lamp(self, Vector3(x + side * (WIDTH * 0.5 + 0.1), 0.9, -0.3), 0.45, LAMP_AMBER)
	glow(self, Vector3(x, 2.0, -1.0), LAMP_AMBER, 18.0)

func _warning(_player: Player) -> bool:
	var ahead := ahead_of_runner()
	return ahead > -length and ahead < float(params.sight)

## Nothing here hurts.
func volumes() -> Array:
	return []

## For the bot (BotWorld statics): the deck's high end as a flat place to land
## on and leave from (the slope below it is walkable; the bot does not plan on it).
func top() -> Dictionary:
	var x := run.def.lane_offset(float(data.lanes[0]))
	var a1 := float(data.at) + length
	return {"a0": a1 - TOP, "a1": a1, "b0": x - WIDTH * 0.5, "b1": x + WIDTH * 0.5, "y": height * (1.0 - TOP * 0.5 / length)}
