## The hold, on the car carrier and the tanker. The cases and what they hold
## down are in tests/contact_faces_base.gd.
extends "res://tests/contact_faces_base.gd"

func _kinds() -> Array[String]:
	return ["carrier", "tanker"]

func _name() -> String:
	return "contact_faces_2"
