## A rolling window of real Road decks. Mirroring the four arcs of a
## chicane preserves its end position and heading. Eighteen 20-degree bends
## bring the centre line back around, bounding world coordinates while the
## station increases. No teleport, seam at the origin or lap counter.
class_name InfiniteRoad
extends Road

const TURN := 20.0
const LENGTH := 520.0
var decks: Array[Road] = []
var material: Material

func reset() -> void:
	for d in decks:
		d.queue_free()
	decks.clear()
	path = RoadPath.new(Vector3.ZERO, 0.0, [{"straight": 40.0}])
	from_s = -60.0
	to_s = from_s

func stream(at: float, worlds: Array, direction: int, dressed: bool) -> void:
	while to_s < at + 345.0:
		var index := roundi((path.length - 40.0) / LENGTH)
		var world: int = worlds[index % worlds.size()]
		var turn := float(InfinitePlan.KITS[world].turn) * direction * 5.0
		if index % 3 == 1:
			turn *= -1.0
		var spec := []
		for ang: float in [turn, -turn, -turn, turn]:
			spec.append({"arc": ang, "radius": 60.0 / deg_to_rad(5.0)})
		spec.append({"arc": TURN, "radius": 280.0 / deg_to_rad(TURN)})
		var start := path.length
		var next := RoadPath.new(path.point(start), rad_to_deg(path.heading(start)), spec)
		for piece: Dictionary in next.pieces:
			piece.s0 += start
			path.pieces.append(piece)
		path.length = start + LENGTH
		path.reindex()
		var deck := Road.new()
		add_child(deck)
		decks.append(deck)
		deck.setup(path, lanes, [], to_s, path.length)
		if material != null:
			(deck.get_node("RoadMesh") as MeshInstance3D).material_override = material
		if dressed:
			_dress(deck, world)
		to_s = path.length
	while decks.size() > 1 and decks[0].to_s < at - 110.0:
		decks.pop_front().queue_free()
		from_s = decks[0].from_s
		while path.pieces.size() > 1 and float(path.pieces[1].s0) < from_s:
			path.pieces.pop_front()
		path.reindex()

func _dress(deck: Road, world: int) -> void:
	var desert := world == 2
	# Raised quays and canyon shoulders beside the viaduct. Leave the
	# drop open on both sides for the trucks that go over the edge.
	var land := Road.Deck.new()
	var colour := DressKit.W2_SAND if desert else Color(0.07, 0.085, 0.12)
	for j in range(1, deck.sections.size()):
		var a := frame(deck.sections[j - 1])
		var b := frame(deck.sections[j])
		for left: float in [-190.0, 12.0]:
			var right := -12.0 if left < 0.0 else 190.0
			var q := [a * Vector3(left, -0.6, 0), b * Vector3(left, -0.6, 0),
				b * Vector3(right, -0.6, 0), a * Vector3(right, -0.6, 0)]
			land.slab(q, Vector3.UP, colour)
			if left < 0.0:
				land.wall(q[2], q[3], 26.0)
			else:
				land.wall(q[0], q[1], 26.0)
	var ground := Node3D.new()
	deck.add_child(ground)
	land.build(ground, "Banks")
	ground.get_node("RoadMesh").name = "Shore"
	var at := deck.from_s + 10.0
	var k := 0
	while at < deck.to_s:
		for side: float in [-1.0, 1.0]:
			_piece(deck, "w2_sign_chevron" if desert else "lamp", at, side * 6.3)
			if desert:
				_piece(deck, DressKit.W2_WALLS[k % 3], at, side * (27.0 + k % 3 * 5.0))
			else:
				_piece(deck, "stack_high" if k % 3 else "warehouse", at, side * 22.0)
				if k % 4 == 0:
					_piece(deck, "crane_far" if side > 0 else "tower_a", at, side * 64.0)
		at += 26.0
		k += 1

func _piece(deck: Road, key: String, at: float, lateral: float) -> void:
	var m := MeshInstance3D.new()
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.mesh = DressKit.merged(DressKit.piece(key))
	m.transform = frame(at, lateral)
	if absf(lateral) > 12.0:
		m.position.y -= 0.6
	if lateral < 0.0:
		m.rotate_object_local(Vector3.UP, PI)
	deck.add_child(m)
