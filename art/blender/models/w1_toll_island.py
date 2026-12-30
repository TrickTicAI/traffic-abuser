"""Narrow toll island with a queue-facing nose. The 0.7 m berth leaves
clearance beside a van 0.55 m from the line. The reference cabin gets sliding
panes and a self-service terminal within this width. Its body is 2.6 m tall
and stands on the 0.25 m kerb.

R1 blocked the kerb, pillar, cabin and the striped nose with its marker.
R2 replaced the solid orange ribbon window with smoked glass over a lit
lining, desk and reader. The impact stripes continue around the nose.
R3 added the yellow grip rail seen between the booth and bollard and pared
back bevels on the cabin frames.
R4 fitted three rail hulls and repeated the booth lamp on the column face
after the pillar hid the signal from a straight-on queue.
"""
import w1_toll

EYE_YAW = 154
EYE_HEIGHT = 3.2
EYE_DISTANCE = 1.04
PLAYER_VIEW = (3.6, 4.82, 14)
PLAYER_EYE = PLAYER_VIEW
PLAYER_LOOK = (0, 2.1, 2.6)


def build():
    w1_toll.island()
