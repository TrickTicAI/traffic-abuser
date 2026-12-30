"""A reversible 12 m median using the same casting as the edge barrier.
R1 carried the two orange strips across the tile and cut the 4 m joints.
R2 set the lenses in dark channels, parted them at the 4 m grooves, and washed the cast faces and crown with vertex colour.
R3 added one bright amber glass tab beside every groove to give the continuous strip a visible night-time beat.
"""
from w1_deck import barrier

PLAYER_VIEW = (-3.6, 4.82, 14)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -47, 2.25, 1.02


def build():
    barrier()
