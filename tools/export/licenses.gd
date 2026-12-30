## Writes LICENSES.txt for the downloads: Godot's own licence and the notices of
## every third-party part compiled into it (both read from the running engine),
## the licence of the bundled font, and that the voices are AI-generated.
##   godot --headless --script res://tools/export/licenses.gd -- /absolute/out.txt
extends SceneTree

const FONT_LICENCE := "res://assets/ui/fonts/Anton-OFL.txt"
const RULE := "\n\n--------------------------------------------------------------------------------\n\n"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var font := FileAccess.get_file_as_string(FONT_LICENCE)
	var file := FileAccess.open(args[0], FileAccess.WRITE) if args.size() == 1 else null
	if file == null or font.is_empty():
		printerr("licenses.gd: needs one writable output path and %s" % FONT_LICENCE)
		quit(1)
		return
	var out := "TRAFFIC ABUSER: LICENCES OF THE SOFTWARE IN THIS DOWNLOAD\n\n"
	out += "The narrator's voice is AI-generated (OpenAI text to speech).\n\n"
	out += "The game runs on Godot Engine (https://godotengine.org/license).\n\n"
	out += Engine.get_license_text().strip_edges()
	out += RULE + "The Anton typeface\n\n" + font.strip_edges()
	out += RULE + "THIRD-PARTY SOFTWARE IN GODOT ENGINE\n"
	for component: Dictionary in Engine.get_copyright_info():
		out += "\n%s\n" % component.name
		for part: Dictionary in component.parts:
			for owner: String in part.copyright:
				out += "  Copyright %s\n" % owner
			out += "  License: %s\n" % part.license
	var licences := Engine.get_license_info()
	for id: String in licences:
		out += RULE + "%s\n\n%s" % [id, String(licences[id]).strip_edges()]
	file.store_string(out + "\n")
	file.close()
	quit(0 if FileAccess.get_file_as_string(args[0]).length() > 20000 else 1)
