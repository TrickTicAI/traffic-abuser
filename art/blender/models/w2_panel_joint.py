"""The 0.5 m closure strip starts at z=0, recessed to x=0.10, 30 m tall.
Seen grazing the drained joint from 1.6 m off the wall on a van.

R1 paired cement lips over a dark rubber waterstop.
R2 strapped the rubber splice to the grout shoulders at alternate lifts.
R3 gave the compression seal twin beads, brought a splice into the
roof view and fitted adjacent panels for scale.
"""
import w2_rock as rock

PLAYER_EYE = (-1.6, 4.82, 1.1)
PLAYER_LOOK = (0.1, 5, -0.25)
EYE_TARGET = (0.2, 5, -0.25)
EYE_YAW = -67
EYE_HEIGHT = 5.1
EYE_DISTANCE = 8


def build():
    rock.panel_joint()


def review_context():
    rock.review_road(width=9, center=(-4.5, 0, -3), van=(-1.6, 4.2))
    rock.bordering_panels()
