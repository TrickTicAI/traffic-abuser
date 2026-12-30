"""Five stones, 0.3–1 m across on a 4 × 3 m verge patch.
R1: five bedded slabs with chipped shoulders. Camera on a passing van roof.
R2: Tilted the bedding, chipped the shoulders and picked out a thin oxidised seam.
R3: Interrupted the seam on fractured faces; exposed fresh faces on two stones.
"""
import w2_desert as desert

PLAYER_EYE = (-6, 4.82, 7)
PLAYER_LOOK = (0, 0.15, 0)
EYE_HEIGHT = 1.2


def build():
    desert.rocks()


def review_context():
    desert.roadside_witness(3, van_z=-12)
