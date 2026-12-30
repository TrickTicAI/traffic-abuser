"""Corrugated 12 × 8 m maintenance shed, 6 m to the gable; lean-to and blank sign board.

From a van on the yard access road.
The key picture supplies the materials. The scenery spec supplies the structure.
R1: Blocked the workshop, enclosed ceiling and open lean-to. The side sheet and doors were bare.
R2: Opened the side windows, ribbed the doors and simplified the wall flutes.
R3: Added roof seams, braced the awning and patched the lower sheets.
R4: Recessed the sliding track and blank plaque and tucked the roof seams within the stated dimensions.
"""
import w2_works as works

PLAYER_EYE = (12, 4.82, 22)
PLAYER_LOOK = (0, 3, 0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 155, 7, 1.6


def build():
    works.shed()


def review_context():
    works.witness(11, 0, 0)
