"""Falling 3 m sandstone boulder, pivot at the centre. Every face stays
between radii 1.38 and 1.50 m. Scale 1.5 for the Big One. View on a van
as the descending rock reaches roughly the height of the roof.

R1 built a closed faceted body around dipped sedimentary bands.
R2 narrowed the cream bed to a broken lens, dipped it across the fall
line and cut three planar facets into the rolling envelope.
R3 cut a tapering ironstone seam across the red bed and checked the
nearest point of every final triangle against the rolling radius.
"""
import w2_rock as rock

PLAYER_EYE = (3.6, 0.22, 8)
PLAYER_LOOK = (0, 0, 0)
EYE_TARGET = (0, 0, 0)
EYE_YAW = -128
EYE_DISTANCE = 1.28
EYE_HEIGHT = 2.1


def build():
    rock.boulder()


def review_context():
    rock.review_road(13.2, 30, center=(0, -4.6, 0), van=(3.6, 10.1))
