"""Impact marker. Outer radius 5 m, band 0.35 m, centre radius 1.5 m,
at most 0.03 m thick. Roof view approaching a ring on the next lane.

R1 cut the two independent red-orange marks to the actual kill/throw radii.
R2 enclosed the throw radius with a dark red edge and separated the
filled strike disc from its incandescent rim.
R3 smoothed the outer circle and inserted short hot sections at the
quarter turns for the oblique roof view.
"""
import w2_rock as rock

PLAYER_EYE = (3.6, 4.82, 11)
PLAYER_LOOK = (0, 0, 0)
EYE_TARGET = (0, 0, 0)
EYE_YAW = -128
EYE_DISTANCE = 0.93
EYE_HEIGHT = 6.4


def build():
    rock.boulder_ring()


def review_context():
    rock.review_road(13.2, 34, van=(3.6, 13.2))
