"""Contraflow's kick wall. The road-facing skin and the collision face lie on x=0.

R1 fitted fluted cassettes, smoke glass and three H-sections. The cyan
guide follows the level spec at 1.2 m above the road.
R2 simplified the rear corrugation, graded the cast faces and split the
front optic from its dark housing. The first wall exceeded the mesh budget.
R3 gave the glazing a reflected horizon, widened the rolled flange edges
and extended the post shoes through the splash course.
R4 seated the steel on flared flush shoes and carried a fine amber line
across the cap. The brighter 4 m crown lamps and cyan band survive the
eight-tile night approach without any relief in the kick plane.
"""
from w1_fences import noise_wall

PLAYER_VIEW = PLAYER_EYE = (-6.6, 4.82, 18)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -61, 3.1, 1.03


def build():
    noise_wall()
