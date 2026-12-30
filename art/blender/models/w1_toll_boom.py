"""Breakaway barrier for the level's booth fault. Its 3.2 m blade and
1.0 m pivot are gameplay additions to the concept's open lanes.

R1 built a motor post, enamel-striped blade and a double-sided lamp circuit.
R2 tapered the blade toward its tip and fitted the spindle cover, shear
collar and vented side hatch to distinguish the two ends.
R3 widened the red lamp studs and simplified their sides so they read along
the enamel flashes from a van roof.
R4 pinned the collar and centred the blade on the placement plane. Its
housing sits behind the hinge so raising the arm clears the cover.
"""
import w1_toll

EYE_YAW = 160
EYE_HEIGHT = 1.5
EYE_DISTANCE = 1.36
PLAYER_VIEW = (3.6, 4.82, 14)
PLAYER_EYE = PLAYER_VIEW
PLAYER_LOOK = (0, 1, 0)


def build():
    w1_toll.boom()
