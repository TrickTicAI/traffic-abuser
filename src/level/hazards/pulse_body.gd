## A hazard's solid part that a Pulse shot trips (a switch, a drone): the
## ability system tells whatever it hits that has pulse_hit, and this passes
## it to the hazard the part belongs to. Made with Hazard.takes_pulses().
extends StaticBody3D

var hazard: Hazard

func pulse_hit(at: Vector3, direction: Vector3) -> void:
	if hazard != null and is_instance_valid(hazard):
		hazard.pulsed(at, direction)
