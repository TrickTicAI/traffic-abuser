## A test fixture, not a shipped level: three gust bands on a straight
## three-lane road. w_side (100-200 m) blows right all the time; w_cyc
## (300-330 m) blows right 2 s in every 4 with a 1 s sand curtain before; w_tail
## (450-520 m) blows forward along the road all the time.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fixture-w2-wind", "Wind").world(2, 6).idea("Gust bands push a runner in the air")
	b.look("dry_run").music("w2").random_seed(6)
	b.road().lanes(3).straight(800)
	b.stars(30.0, 40.0, 60.0)
	b.finish(780).kill_depth(30.0)
	b.section("start").at(20)
	b.start_vehicle("van", 2, 0.0)
	b.hazard("w_side", "wind_gust").at(100).lanes([1, 2, 3]).param("to", 200)
	b.hazard("w_cyc", "wind_gust").at(300).lanes([1, 2, 3]).param("to", 330).cycle(4.0, 2.0, 0.0).warn(1.0)
	b.hazard("w_tail", "wind_gust").at(450).lanes([1, 2, 3]).param("to", 520).param("dir", "forward")
