"""Lane-wide stop line for the World 1 port freeway.

R1. One continuous lane-wide block with square mating edges.
R2. Cut local tyre scars into the leading and trailing edges.
R3. Weathered the wheel paths and cut an angled crack short of the far edge.
R4. Narrowed the largest bite to retain the leading edge when repeated across lanes.
"""

import kit
import w1_marks

PLAYER_VIEW = (3.6, 4.82, 14)
EYE_YAW = 180
EYE_HEIGHT = 4.82
EYE_DISTANCE = 14 / 3.6
EYE_TARGET = (0, 0, 0)


def build():
    kit.no_collision("a road marking: flush with the surface")
    w1_marks.stop()
