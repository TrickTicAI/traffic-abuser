## The hold, on the bus and the crane truck. The cases and what they hold
## down are in tests/contact_faces_base.gd.
extends "res://tests/contact_faces_base.gd"

func _kinds() -> Array[String]:
	return ["bus", "crane_truck"]

func _name() -> String:
	return "contact_faces_4"
