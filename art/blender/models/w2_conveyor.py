"""Covered 24 m belt tile carried on 8 m trestles.

From the quarry road looking across the belt.
The key picture supplies the materials. The scenery spec supplies the structure.
R1: Set an uninterrupted 24 m covered belt on four trestles. The supports were very thin at speed.
R2: Widened the trestles and their transverse heads.
R3: Added guard plates and straightened the low-detail steelwork to fit the tile budget.
R4: Set the side service flaps back from the end faces so the cover continues across the join.
"""
import w2_works as works

PLAYER_EYE = (52, 4.82, 36)
PLAYER_LOOK = (0, 7, 0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 64, 12, 1.1


def build():
    works.conveyor()


def review_context():
    works.witness(9, 0, 8)
