"""Six-metre closed-lane X for the World 1 port freeway.

R1. Two diagonal stencils united at the centre of a three-by-six-metre X.
R2. Widened the arms to keep four distinct terminals at a shallow angle.
R3. Added a crack across the leading arm and limited binder wear to the wheel paths.
"""

import kit
import w1_marks

PLAYER_VIEW = (3.6, 4.82, 14)
EYE_YAW = 180
EYE_HEIGHT = 4.82
EYE_DISTANCE = 14 / 6
EYE_TARGET = (0, 0, 0)


def build():
    kit.no_collision("a road marking: flush with the surface")
    w1_marks.closed_lane()
