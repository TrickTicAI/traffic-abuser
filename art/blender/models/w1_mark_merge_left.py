"""Left merge arrow for the World 1 port freeway.

R1. Swept a short heel into a seven-metre diagonal arrow.
R2. Separated the head wings and widened the diagonal shaft for the adjacent-lane view.
R3. Broke the lower shoulder and softened two scuffs with exposed binder.
"""

import kit
import w1_marks

PLAYER_VIEW = (3.6, 4.82, 14)
EYE_YAW = 180
EYE_HEIGHT = 4.82
EYE_DISTANCE = 14 / 7
EYE_TARGET = (0, 0, 0)


def build():
    kit.no_collision("a road marking: flush with the surface")
    w1_marks.arrow('merge', -1)
