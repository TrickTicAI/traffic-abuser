## Validator fixture: sample_level.gd with star times that fit its traffic
## (24, 27, 40 s; checkpoint at 12 s), so it passes every hard rule. The
## sample itself stays as written: a level whose par is looser than riding
## a fast-lane van (rule 1).
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fixture-sample-ok", "Sample Run, star times fixed").world(1, 1).idea("Three lanes at different speeds, one barrier arm")
	b.look("night_port").music("w1").random_seed(7)
	b.road().lanes(3).straight(400).arc(-20, 400).straight(360).exit("off1", 520, "right")
	b.stars(24.0, 27.0, 40.0).ranks(2000, 4000, 7000, 10000)
	b.finish(860).kill_depth(4.0)

	b.section("start").at(40)
	b.start_vehicle("van", 2, 20.0).take_exit("off1")
	b.flow("slow").lane(1).kinds(["van", "flatbed"]).speed(18.0).gap(8.0).front(300).continuous()
	b.flow("mid").lane(2).kinds(["van"]).speed(20.0).gap(13.0).front(143.5).count(5)
	b.flow("fast").lane(3).kinds(["carrier", "van"]).speed(23.0).gaps([12.0, 10.0]).front(60).continuous().jitter(1.5)
	b.hazard("arm1", "barrier_arm").at(300).lanes([2, 3]).cycle(3.0, 1.2, 0.5).warn(0.8).on("easy", {"period": 4.0})
	b.board("b1", 200, "LANE 3 EXIT ONLY")
	b.event("hello").at_start().narrate("intro")
	b.event("spill").when_player_passes(250).wreck("mid", 0).narrate("spill").show_text("b1", "WRECK AHEAD")
	b.event("done").at_finish().narrate("finish")
	b.say("intro", "spectator", "New runner on the port freeway. Let's see some roofs.")
	b.say("spill", "spectator", "Dispatch just dropped a van. Rude.")
	b.say("finish", "spectator", "Clocked in.")
	b.coin_line("c-fast", 120, 180, 3, 6, 5.2)
	b.coin_arc_on("c-ride", "mid", 1, 1.0, 12.0, 3, 4.6, 1.2)
	b.wait_zone("arm-wait", 270, 300)
	b.line("safe", "safe").step(40, 2, "start van").step(120, 1, "drop to the slow lane")
	b.line("fast", "fast").needs("Flow 1").step(40, 2).step(70, 3, "onto the carriers")
	b.moment("m-arm", 300, "timing", "the barrier arm")

	b.section("mid").at(450).time(12.0)
	b.start_vehicle("van", 1, 18.0)
	b.vehicle("lead", "tanker", 2, 646.5, 21.0).speed_zone(700, 860, 14.0)
	b.moment("m-end", 800, "payoff", "last jump onto the slowing tanker")
