"""Octagonal intake, 9 m across and 26 m above the water, with a gatehouse and a footbridge stub.

From a trailer on the crest looking into the reservoir.
The key picture supplies the materials. The scenery spec supplies the structure.
R1: Blocked out the octagonal shaft, gatehouse and cantilever. The shaft read as a column.
R2: Recessed intake grilles between deep pilasters and added the wet datum.
R3: Braced the bridge at its root and lowered the eye to the agreed reservoir level.
R4: Gave the outer half of the bridge its underslung steel girder.
"""
import w2_works as works

PLAYER_EYE = (43, 9.6, 29)
PLAYER_LOOK = (0, 13, 0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 44, 23, 2.75


def build():
    works.dam_tower()


def review_context():
    works.witness(18, 4, -9)
