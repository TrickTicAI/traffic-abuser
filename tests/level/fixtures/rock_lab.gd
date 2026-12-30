## A test fixture, not a shipped level: boulders (falling_object) in a small
## space. A chute on a cycle over an empty L3 with vans coming up behind that
## go round its rock; a boulder latched to the start van with an escort van
## alongside and a van following it; one latched to a fuel tanker; one latched to a lone van nobody
## can reach; and the Big One rolling across the lanes into a van.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fixture-rock-lab", "Rock lab").world(2, 3).idea("Boulders: a chute, latched rocks and a rolling one")
	b.look("dry_run").music("w1").random_seed(23)
	b.road().lanes(3).straight(1600)
	b.stars(40.0, 50.0, 70.0)
	b.finish(1500).kill_depth(4.0)

	b.section("start").at(40)
	b.vehicle("v0", "van", 2, 40.0, 20.0)
	b.start_on("v0", 0)
	# Alongside the start van and 3 m/s faster: the way off when the ring is on it.
	b.vehicle("esc", "van", 1, 42.0, 23.0)
	# Following the start van 5 m back: it sees the ring and drops back.
	b.vehicle("tail", "van", 2, 28.0, 20.0).go_round()
	# The chute: L3 at 300 m, every 5 s, first impact at 4.0 s (release 0.45 s).
	b.hazard("ch", "falling_object").at(300).lanes([3]).cycle(5.0, 0.5, 4.0).warn(3.55)
	# Vans in L3 that meet its rock long after it lands and go round it by L2.
	b.flow("l3").lane(3).kinds(["van"]).speed(20.0).gap(14.0).fill(-60.0, 60.0).go_round([2])
	# Latched to the start van: ring at 2.0 s, impact at 5.55 s.
	b.hazard("bl", "falling_object").at(150).lanes([2]).param("target", "v0#0").warn(3.55)
	b.event("e_bl").at_time(2.0).hazard("bl", "fire")
	# Latched to a fuel tanker: impact at 4.55 s, it blows 2.0 s later.
	b.vehicle("fx", "fuel_tanker", 1, 600.0, 20.0)
	b.hazard("bx", "falling_object").at(690).lanes([1]).param("target", "fx#0").warn(3.55)
	b.event("e_bx").at_time(1.0).hazard("bx", "fire")
	# Latched to a lone van: nobody on it has a way off.
	b.vehicle("lone", "van", 1, 1100.0, 20.0)
	b.hazard("bm", "falling_object").at(1220).lanes([1]).param("target", "lone#0").warn(3.55)
	b.event("e_bm").at_time(3.0).hazard("bm", "fire")
	# The Big One: 4.5 m, rattle 1.2 s, lands on the right shoulder at 900 m at 5.6 s and rolls
	# left at 7 m/s (Easy 5); a van in L2 is under its line when it gets there.
	b.hazard("big", "falling_object").at(900).lanes([3]).param("size", 4.5).param("roll", 7.0).param("rattle", 1.2).warn(3.6) \
		.on("easy", {"params": {"size": 4.5, "roll": 5.0, "rattle": 1.2}})
	b.event("e_big").at_time(2.0).hazard("big", "fire")
	b.vehicle("rollhit", "van", 2, 769.5, 20.0)
