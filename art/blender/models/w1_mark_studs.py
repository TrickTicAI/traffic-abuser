"""Bidirectional road studs on a four-metre pitch for the World 1 port freeway.

R1. Three low castings with lenses facing both travel directions.
R2. Widened the optics and corrected lens-face winding for the shallow approach.
R3. Split each reflector into two glass eyes on a shared switchable part. Tapered the casting at both ends.
"""

import kit
import w1_marks

PLAYER_VIEW = (3.6, 4.82, 14)
EYE_YAW = 180
EYE_HEIGHT = 4.82
EYE_DISTANCE = 14 / 8.216
EYE_TARGET = (0, 0, 0)


def build():
    kit.no_collision("a road marking: flush with the surface")
    w1_marks.studs()
