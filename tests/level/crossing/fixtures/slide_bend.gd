## A test fixture, not a shipped level: a three-lane road with a 60 m radius
## bend of 100 degrees to the left. In the outer lane (lane 3) a van, a
## flatbed and a van; the flatbed (#1) loses the bend at 330 m and slides wide
## off the road to the right. Beside it in lane 2 three flatbeds and in lane 1
## two vans drive through the bend and stay on it. The runner starts on lane
## 2's first flatbed.
##
## make(variant) builds one of the broken variants the plan test needs; ""
## is the good level. Each breaks one rule of LevelSlide (see test_slide_plan).
extends RefCounted

const PATH := "res://tests/level/crossing/fixtures/slide_bend.gd"
## The slide's place, as written (the builder scales it along the road).
const AT := 330.0

var variant := ""

func define(b: LevelBuilder) -> void:
	b.level("fixture-slide-bend", "Slide bend").world(1, 1).idea("A flatbed slides wide off a sharp left bend")
	b.look("night_port").music("w1").random_seed(5)
	var radius := 60.0
	if variant == "wide":
		radius = 160.0
	elif variant == "tight":
		radius = 30.0
	var road := b.road().lanes(3).straight(300).arc(100, radius).straight(400)
	if variant == "exit":
		road.exit("ex_r", AT + 10.0, "right")
	b.stars(32.0, 40.0, 50.0).ranks(100, 200, 300, 400)
	b.finish(360.0 if variant == "finish" else 600.0).kill_depth(4.0)

	b.section("start").at(40)
	b.start_on("inner", 0)

	var at := 200.0 if variant == "straight" else AT
	var warn := 0.8 if variant == "warn" else 2.0
	var speed := 23.0 if variant == "fast" else 18.0
	var gap := 2.0 if variant == "tailgate" else 12.0
	b.flow("outer").lane(3).kinds(["van", "flatbed", "van"]).speed(speed).gaps([gap]).front(130).count(3) \
		.slide_wide(at, warn, 1 if variant == "straight" else 0).only([1])
	b.flow("inner").lane(2).kinds(["flatbed"]).speed(18).gaps([9]).front(126).count(3)
	b.flow("left").lane(1).kinds(["van"]).speed(16).gaps([10]).front(140).count(2)
	if variant == "lane1":
		b.flow("left2").lane(1).kinds(["van"]).speed(16).front(60).count(1).slide_wide(AT, 2.0, 1)

	# Checkpoints before and after the slide (the flows above are described as the level starts).
	b.section("before").at(170).time(6.0)
	b.start_on("inner", 0)
	if variant != "finish":
		b.section("after").at(420).time(18.0)
		b.start_on("inner", 0)

static func make(p_variant := "") -> LevelDef:
	var b := LevelBuilder.new()
	b.source = PATH
	var f: Object = (load(PATH) as GDScript).new()
	f.set("variant", p_variant)
	f.call("define", b)
	return b.build()
