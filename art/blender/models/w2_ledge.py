"""Upstream origin, −z along the 70 x 8 m landing, deck at y=0. Slab depth
0.8 m, corbels at 10 m, back into the +x wall. Eye at the descending leap.
R1 seated the running surface on seven courses of stepped wall corbels.
R2 chipped the upstream toe, streaked the fascia and offset the corbel courses.
R3 extended the dust in fingers and opened transverse faults through the surfacing.
"""

import w2_bridge as bridge

PLAYER_EYE = (-1, 10.1, 16)
PLAYER_LOOK = (0, 0, -16)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -53, 13, 1.03
EYE_TARGET = (0, -1.3, -31)


def build():
    bridge.ledge()


def review_context():
    bridge.ledge_context()
