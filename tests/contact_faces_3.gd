## The hold, on the double trailer and the dump truck. The cases and what they hold
## down are in tests/contact_faces_base.gd.
extends "res://tests/contact_faces_base.gd"

func _kinds() -> Array[String]:
	return ["double", "dump"]

func _name() -> String:
	return "contact_faces_3"
