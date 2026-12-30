## A test fixture for the level bot, not a shipped level: the runner starts
## on a van that stands still, alone on the road, with the finish far ahead.
## Nothing kills the runner and no roof is in reach: the only honest outcome
## is "stalled" (alive with no way on), which the bot must report by name.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fixture-bot-stranded", "Bot Stranded").world(1, 1).idea("One standing van and nothing else")
	b.look("night_port").music("w1").random_seed(4)
	b.road().lanes(1).straight(500)
	b.stars(30.0, 40.0, 60.0).ranks(2000, 4000, 7000, 10000)
	b.finish(400).kill_depth(4.0)
	b.section("start").at(40)
	b.vehicle("v0", "van", 1, 40, 0)
	b.start_on("v0", 0)
	b.line("safe", "safe").step(40, 1, "the standing van (there is no way on: a fixture)")
