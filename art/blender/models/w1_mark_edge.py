"""Solid yellow shoulder stripe for the World 1 port freeway.

R1. A flush-ended twelve-metre strip at the reference width.
R2. Nicked the sides and cut a longitudinal scratch clear of both tile ends.
R3. Shifted the stripe toward the reference amber and feathered wear along the outer edge.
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
    w1_marks.edge()
