"""Five transverse warning bars for the World 1 port freeway.

R1. Five transverse bars with descending gaps toward the stop line.
R2. Deepened the bars so the far pair stay separate from a truck roof.
R3. Added shallow scuff beds and one fracture crossing the asphalt edge.
R4. Shifted the wear on individual bars away from a repeating serrated edge.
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
    w1_marks.bars()
