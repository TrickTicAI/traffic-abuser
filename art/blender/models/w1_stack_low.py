"""Two courses on a 24.8 m quay repeat, with doors toward +z.
R1 set the full-size 40-foot lower course and the split upper course.
R2 added pressed upper decks and mounted amber lenses on the castings. R3
changed the far upper livery so each tile join changes colour and marked the
0.60 m exposed ledges. The final casting cheeks pick out box ends at speed.
The tile pitch includes handling gaps. All containers retain their ISO dimensions."""
import w1_containers as containers

PLAYER_VIEW = (-10.6, 4.82, 16)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -115, 4.82, 1.10


def build():
    yard = containers.Yard()
    containers.low(yard)
    yard.finish()
