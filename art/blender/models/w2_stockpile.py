"""Pale crushed-rock cone, 22 m across and 9 m tall.

From the quarry road passing the toe of the pile.
The key picture supplies the materials. The scenery spec supplies the structure.
R1: Laid down an irregular pale cone with long dry ravels.
R2: Offset the crest and sorted a coarser fraction toward the toe.
R3: Seated the large stones lower and broadened the spill of fresh aggregate.
R4: Carried the toe to the full 22 m and kept its scattered chips above the ground plane.
"""
import w2_works as works

PLAYER_EYE = (31, 4.82, 54)
PLAYER_LOOK = (0, 4, 0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 139, 10, 1.37


def build():
    works.stockpile()


def review_context():
    works.witness(17, 0, 7)
