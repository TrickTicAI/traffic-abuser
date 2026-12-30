extends SceneTree

func _initialize() -> void:
	var check := Check.new("infinite/records")
	var path := "user://infinite-records-%d.json" % OS.get_process_id()
	var p := Progress.open(path)
	var balance := p.coins()
	for i in range(1, 13):
		check.ok("record %d" % i, InfiniteRecords.record(p, "endless", 125 * i, 3000 - i) == OK)
		balance += i
	InfiniteRecords.record(p, "endless", 1500, 2998)
	InfiniteRecords.record(p, "redline", 124, 100)
	var loaded := Progress.open(path)
	var rows := InfiniteRecords.table(loaded, "endless")
	check.ok("saved ten, break ties by points", rows.size() == 10 and rows[0].distance == 1500 and rows[0].score == 2998 and rows[9].distance == 500)
	check.ok("independent best score survives eviction", InfiniteRecords.best(loaded, "endless").score == 2999)
	check.ok("redline isolated", InfiniteRecords.best(loaded, "redline") == {"distance": 124, "score": 100})
	check.ok("distance pays whole coins, campaign untouched", loaded.coins() == balance + 12 and loaded.data.levels.is_empty())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check.finish(self)
