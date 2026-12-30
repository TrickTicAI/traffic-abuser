"""One 3.6 m lane of snapped concrete below the lip, y −0.3 to −3.0,
bar tips at most 1.2 m into the gap. Roof view faces a broken landing bank.
R1 modelled a folded fracture front with bent bars and a suspended toe.
R2 folded the exposed cross-section around displaced fracture knees.
R3 scattered coarse aggregate into the scarp and bent two loose bars across the grain.
"""

import w2_bridge as bridge

PLAYER_EYE = (-1, 4.82, -12)
PLAYER_LOOK = (0, -1, 0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -20, 2.9, 1.25
EYE_TARGET = (0, -1.35, 0)


def build():
    bridge.gap_face()


def review_context():
    bridge.gap_context(True)
