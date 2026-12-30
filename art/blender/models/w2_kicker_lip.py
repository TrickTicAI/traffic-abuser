"""Lane-centred top-edge origin. The 3.6 m nosing occupies y 0 to −0.3 m
and z +0.3 to −0.1 m. Roof view approaches the lip from the adjacent lane.
R1 folded the dark steel trim and carried the hazard rake around its edge.
R2 recessed four hex anchors into sockets and added rolled end jaws.
R3 brought the reflector around onto the tread to catch the approaching roof view.
"""

import w2_bridge as bridge

PLAYER_EYE = (3.6, 4.82, 14)
PLAYER_LOOK = (0, 0, 0.1)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -25, 1.2, 1.05
EYE_TARGET = (0, -0.06, 0)


def build():
    bridge.lip()


def review_context():
    bridge.gap_context()
