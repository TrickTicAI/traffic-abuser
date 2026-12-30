"""Three full-size 20-foot bays rise toward -z in 2.6 m increments.
R1 set the stepped profile and individual landing hulls. R2 put shallow presses
and corner-mounted amber lamps on each exposed roof. R3 marked the four landing
corners in ochre, wrapping each mark down the approaching face. The final steel
casting cheeks break up the continuous dark frame at the base of each step."""
import w1_containers as containers

PLAYER_VIEW = (-8.4, 4.82, 14)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -120, 4.82, 1.10


def build():
    yard = containers.Yard()
    containers.steps(yard)
    yard.finish()
