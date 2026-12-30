"""Right-turn arrow for the World 1 port freeway.

R1. Bent the die around a short radius into a sideways head.
R2. Widened the stem, opened the elbow and stretched the arrowhead across the lane.
R3. Added a heel fracture and a partially rubbed-through wheel track at the bend.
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
    w1_marks.arrow('turn', 1)
