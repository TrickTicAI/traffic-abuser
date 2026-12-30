extends "res://tests/level/w2/level_proof.gd"

func _initialize() -> void:
	await process_frame
	await prove("res://levels/w2/09_freefall.gd", "catch")
	done()

func check_actions(events: Array) -> void:
	var route: Array = []
	for e: Dictionary in events:
		if e.what == "landed":
			route.append(String(e.on).get_slice("#", 0))
	ok(route.has("plunge") and route.has("ledge") and route.find("catch") > route.find("ledge"),
		"both drops and the landing on the lower van")
