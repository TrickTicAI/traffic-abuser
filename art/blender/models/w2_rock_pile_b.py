"""Deadly slide module, 3.6 x 12 m, peak at 4 m. Upstream origin,
blocks 1 to 3 m across with edges under 1 m. Terraces, on a van approaching the T3 closure.

R1 set pitched, individually bedded blocks into a low perimeter skirt.
R2 canted the skinny ridge, shifted the stones off their common
rows and tightened the hull over their heels.
R3 carried thin bedding around the broken ends, corrected exterior normals
and refitted each pitched stone inside the module envelope.
R4 deepened the stagger, shed four plates into the skirts and fitted
the leading and trailing stones to their stations.
"""
import w2_rock as rock

PLAYER_EYE = (-1.2, 4.82, 11)
PLAYER_LOOK = (0, 2, -5)
EYE_TARGET = (0, 2, -6)
EYE_YAW = -139
EYE_HEIGHT = 4.4
EYE_DISTANCE = 1.17


def build():
    rock.rock_pile(narrow=True)


def review_context():
    rock.review_road(13.2, 38, center=(-1.8, 0, -3), van=(-5.4, 8))
