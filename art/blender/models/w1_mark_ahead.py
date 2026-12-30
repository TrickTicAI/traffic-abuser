"""Straight-ahead arrow for the World 1 port freeway.

R1. Straight stem and forward head, six metres from heel to tip.
R2. Broadened the stem and extended the wings to hold the silhouette one lane over.
R3. Cut a transverse edge chip and added two worn-binder streaks beside the lifted paint.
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
    w1_marks.arrow('ahead')
