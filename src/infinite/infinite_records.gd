## One table per mode in the same atomic save as the shop. Distance orders
## the table, points break ties. Preserve a score record even if its run
## eventually drops out of the ten longest.
class_name InfiniteRecords
extends RefCounted

const METRES_PER_COIN := 125
const LIMIT := 10

static func table(progress: Progress, mode: String) -> Array:
	if progress == null:
		return []
	var saved: Variant = progress.data.get(mode + "_runs")
	var rows := []
	if saved is Array:
		for r: Variant in saved:
			if r is Dictionary and Progress._is_number(r.get("distance")) and Progress._is_number(r.get("score")):
				rows.append({"distance": int(r.distance), "score": int(r.score)})
	return rows

static func best(progress: Progress, mode: String) -> Dictionary:
	var rows := table(progress, mode)
	var high: Variant = progress.data.get(mode + "_score") if progress != null else 0
	var points := int(high) if Progress._is_number(high) else 0
	for r: Dictionary in rows:
		points = maxi(points, r.score)
	return {"distance": 0 if rows.is_empty() else int(rows[0].distance), "score": points}

static func record(progress: Progress, mode: String, metres: int, points: int) -> Error:
	var rows := table(progress, mode)
	var high := maxi(points, int(best(progress, mode).score))
	rows.append({"distance": metres, "score": points})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.distance > b.distance if a.distance != b.distance else a.score > b.score)
	var before := progress.data
	progress.data = before.duplicate()
	progress.data[mode + "_runs"] = rows.slice(0, LIMIT)
	progress.data[mode + "_score"] = high
	progress.data.coins = progress.coins() + floori(float(metres) / METRES_PER_COIN)
	var error := progress.save()
	if error != OK:
		progress.data = before
	else:
		progress.changed.emit()
	return error
