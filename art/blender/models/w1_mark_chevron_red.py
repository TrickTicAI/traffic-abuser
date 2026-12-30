"""Red crossover chevrons for the World 1 port freeway.

R1. Set three red forward Vs on a four-metre pitch.
R2. Deepened each stroke so the far V remains legible from the next lane.
R3. Varied the wear across the three Vs and warmed the red for the night approach.
"""

import kit
import w1_marks

PLAYER_VIEW = (3.6, 4.82, 14)
EYE_YAW = 180
EYE_HEIGHT = 4.82
EYE_DISTANCE = 14 / 10.42
EYE_TARGET = (0, 0, 0)


def build():
    kit.no_collision("a road marking: flush with the surface")
    w1_marks.chevrons()
