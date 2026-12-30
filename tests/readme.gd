## The README that goes into both downloads and the hand-over folder
## (tools/export/README.txt; tools/build.sh packs it, the release checks
## copies it) still describes this build: it names every level the game ships,
## says no shipped level is missing, and holds no machine paths or the first
## build's "one level" text. A level held back from the build (listed with
## problems: locked in the game) must be in what it says is not in the build.
## A new, renamed or held-back level fails this until the README says so.
extends SceneTree

const README := "res://tools/export/README.txt"

var check := Check.new("readme")

func _initialize() -> void:
	var text := FileAccess.get_file_as_string(README)
	check.ok("the README is there", text.length() > 1000, README)
	var flat := " ".join(text.split("\n")).replace("\t", " ")
	while "  " in flat:
		flat = flat.replace("  ", " ")
	var levels := LevelList.new().all()
	check.ok("the game ships levels", not levels.is_empty())
	var missing: Array[String] = []
	var codes: Array[String] = []
	var held: Array[String] = []
	for e: Dictionary in levels:
		var code := "%d-%d" % [int(e.world), int(e.index)]
		if e.has("problems"):
			held.append(code)
			continue
		codes.append(code)
		if not ("%s %s" % [code, String(e.name)]) in flat:
			missing.append("%s %s" % [code, String(e.name)])
	check.ok("it names every shipped level (code and name)", missing.is_empty(), ", ".join(missing))
	# What it says is not in the build: the "Not in this build" line and the
	# "WHAT IS NOT IN IT YET" section.
	var absent := ""
	var in_section := false
	for line in text.split("\n"):
		if line.begins_with("WHAT IS NOT IN IT YET"):
			in_section = true
		elif in_section and line.strip_edges() != "" and line == line.to_upper() and not line.begins_with(" ") and not line.begins_with("-"):
			in_section = false
		if in_section or "Not in this build" in line:
			absent += line + "\n"
	var wrong: Array[String] = []
	for code in codes:
		if RegEx.create_from_string("(^|[^0-9])%s([^0-9]|$)" % code).search(absent) != null:
			wrong.append(code)
	check.ok("it says no shipped level is missing", wrong.is_empty() and absent != "", ", ".join(wrong))
	var unsaid: Array[String] = []
	for code in held:
		if RegEx.create_from_string("(^|[^0-9])%s([^0-9]|$)" % code).search(absent) == null:
			unsaid.append(code)
	check.ok("it says every held-back level is not in the build", unsaid.is_empty(), ", ".join(unsaid))
	var bad: Array[String] = []
	for s in ["/home/", "/tmp/", "games-wt", "C:\\Users\\", "one level", "opens on one", "still the one from the previous build"]:
		if s in text:
			bad.append(s)
	check.ok("no machine paths and none of the first build's text", bad.is_empty(), ", ".join(bad))
	check.ok("it mentions the loading screen", "loading screen" in text)
	check.finish(self)
