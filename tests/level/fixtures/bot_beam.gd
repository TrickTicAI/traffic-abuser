## A test fixture for the level bot, not a shipped level: the runner rides a
## lone car carrier in one lane under a low beam. Getting low (the low end
## of its ramp) gets under it; a runner who stays up front on the upper deck
## meets the beam.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fixture-bot-beam", "Bot Beam").world(1, 1).idea("One car carrier, one low beam")
	b.look("night_port").music("w1").random_seed(3)
	b.road().lanes(1).straight(400)
	b.stars(16.0, 20.0, 30.0).ranks(2000, 4000, 7000, 10000)
	b.finish(330).kill_depth(4.0)
	b.section("start").at(40)
	b.start_vehicle("carrier", 1, 20.0)
	b.hazard("g1", "low_gantry").at(160).all_lanes().param("clearance", 4.4).warn(2.0)
	b.line("safe", "safe").step(40, 1, "start carrier").step(160, 1, "the ramp's low end under the beam")
