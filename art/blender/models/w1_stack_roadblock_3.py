"""A full-size 40-foot transverse wall, shoulder returns and an upper right box.
R1 set the 30 m approach and four box hulls. R2 added stamped shoulder roofs,
blank placards and mounted amber lenses. R3 gave the sill reflectors closed
backs, separated the red flashers into pairs and added striped guards to the
inner corners of the wall. Final casting cheeks finish the cargo framing.
The corner lamps below the walkable roofs keep the landing planes clear.
A further night pass added lens scatter to each red warning pair."""
import w1_containers as containers

PLAYER_VIEW = (0, 4.82, 30)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 148, 4.82, 1.10


def build():
    yard = containers.Yard()
    containers.roadblock(yard)
    yard.finish()
