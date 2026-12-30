"""A welded port fence with a three-wire cranked head and a 3 m collision wall.

R1 built the cast kerb, open grid and red lamps. The wires faded at the
roof angle and the upper edge of the hull sat too far from the top strand.
R2 widened the bars, added a rolled header and alternating kerb slashes,
and brought the crank within hull tolerance.
R3 gave the zinc wires a low night response, anchored the box posts with
a bolted steel spine and surrounded each red lens with a soft halo.
R4 dropped the panel header to expose the rake and separate the three
strands in silhouette. The mesh uses twelve bars per bay in place of the
picture's fine grid. The alternate post marker is red as specified.
"""
from w1_fences import fence

PLAYER_VIEW = PLAYER_EYE = (-6.6, 4.82, 18)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -60, 2.3, 1.03


def build():
    fence()
