"""Precast kick face at x=0. Body 0..0.6, z=0..-8, y=-0.5..30. Three
5 m kick marks between 3 and 8 m. View along the face from a van roof 1.8 m away.

R1 cast lifts, tie plugs and three amber Vs.
R2 added water tracks below the pour seams and sand at the buried toe.
R3 chipped and split the amber stencil, kept all its islands on one node,
and lifted the paint value for the oblique roof view.
R4 brought the rough joint bed forward so even the deepest reveal stays
inside the 0.08 m face-relief allowance.
"""
import w2_rock as rock

PLAYER_EYE = (-1.8, 4.82, 3.9)
PLAYER_LOOK = (0, 5.25, -3.7)
EYE_TARGET = (-0.1, 8, -4)
EYE_YAW = -62
EYE_HEIGHT = 5.5
EYE_DISTANCE = 1.85


def build():
    rock.panel()


def review_context():
    rock.review_road(width=9, center=(-4.5, 0, -4), van=(-1.8, 5.9))
