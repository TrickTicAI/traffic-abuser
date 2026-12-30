"""Three painted amber chevrons point −z from z +10 to +1, emission 0.15.
Roof view comes up on the last nine metres from the next lane.
R1 set the three equal-pitch arrowheads out on the lane.
R2 split the paint islands where both wheel tracks run through the stencil.
R3 chipped the trailing edges to break up the ruler-straight paint finish.
"""

import w2_bridge as bridge

PLAYER_EYE = (3.6, 4.82, 14)
PLAYER_LOOK = (0, 0, 4.5)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 140, 3.5, 1.1
EYE_TARGET = (0, 0, 5)


def build():
    bridge.markings()


def review_context():
    bridge.mark_context()
