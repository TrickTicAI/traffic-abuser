## Fixtures for the maintainer's rules after build 2 (LevelRules, tests/level/test_rules.gd).
## `opts`:
##   id        the level id
##   build3    the level says b.rules("build3")
##   traffic   "chain": one lane of vans in pairs (2.5 m inside a pair, 9 m of
##             open road between pairs), so the line leaps pair to pair with the
##             double jump; "convoy": three lanes of vans 2.5 m apart
##   shaped    a 120 m bend, an exit and an entry instead of one straight
##   signature where a b.moment(.., "signature", ..) goes (metres; none when absent)
##   moves     sideways moves to add: "weave", "short_exit", "late_slide"
extends RefCounted

static func define_level(b: LevelBuilder, opts: Dictionary) -> void:
	b.level(String(opts.get("id", "fixture-rules")), "Rules Fixture").world(1, 3).idea("Clusters with open road between")
	b.look("night_port").music("w1").random_seed(3)
	if bool(opts.get("build3", false)):
		b.rules("build3")
	if bool(opts.get("shaped", false)):
		b.road().lanes(3).straight(400).arc(30, 120).straight(1300).exit("off", 900, "right").entry("on", 1150, "left")
	else:
		b.road().lanes(3).straight(1700)
	b.stars(28.0, 40.0, 60.0).ranks(2000, 4000, 7000, 10000)
	b.finish(1000)
	b.section("start").at(40)
	if String(opts.get("traffic", "chain")) == "convoy":
		for l in [1, 2, 3]:
			b.flow("c%d" % l).lane(l).kinds(["van"]).speed(20.0).gap(2.5).front(420).count(40)
		b.start_on("c2", b.near("c2", 37))
	else:
		b.flow("chain").lane(2).kinds(["van"]).speed(20.0).gaps([2.5, 9.0]).front(534).count(40)
		b.start_on("chain", b.near("chain", 37))
	var moves: Array = opts.get("moves", [])
	if moves.has("weave"):
		b.flow("weaver").lane(1).kinds(["van"]).speed(18.0).gap(5.0).front(200).count(2).weave(1, 3, 8.0)
	if moves.has("short_exit"):
		b.flow("leaver").lane(3).kinds(["van"]).speed(20.0).gap(5.0).front(300).count(1).take_exit("off", 10)
	if opts.has("signature"):
		b.moment("sig", float(opts.signature), "signature", "the leap the level is remembered by")
