"""Diagonal lane closure hatching for the World 1 port freeway.

R1. Set four diagonal bars across a closed lane.
R2. Increased their stroke depth and rake, with cuts in the wheel paths.
R3. Added rubbed binder and a broken corner.
R4. The roof view still resembled warning bars. Two longer, steeper diagonals per tile retain their slant at speed.
R5. Kept the steep angle and doubled the frequency on lead review. The tile cuts through matching portions of the surrounding diagonals.
"""

import kit
import w1_marks

PLAYER_VIEW = (3.6, 4.82, 14)
EYE_YAW = 180
EYE_HEIGHT = 4.82
EYE_DISTANCE = 14 / 12
EYE_TARGET = (0, 0, 0)


def build():
    kit.no_collision("a road marking: flush with the surface")
    w1_marks.hatch()
