"""Split nose with approach-facing white chevrons for the World 1 port freeway.

R1. Opened seven approach-facing chevrons inside the twenty-four-metre outline.
R2. Opened the broad end behind the last chevron and pulled the same-lane eye back to include the full taper.
R3. Cut small transverse cracks and weathered three ribs.
R4. Held the outline at 0.30 m through the vanishing end and shortened its last narrow opening.
"""

import kit
import w1_marks

PLAYER_VIEW = (3.6, 4.82, 14)
EYE_YAW = 180
EYE_HEIGHT = 4.82
EYE_DISTANCE = 26 / 24
EYE_TARGET = (0, 0, 12)


def build():
    kit.no_collision("a road marking: flush with the surface")
    w1_marks.gore()
