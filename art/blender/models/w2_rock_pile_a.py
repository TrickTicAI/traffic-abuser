"""Deadly slide module, 7.2 x 12 m, peak at 5 m. Upstream origin,
blocks 1 to 3 m across with edges under 1 m. Rockfall, riding the left lane toward the wreck and slide.

R1 set pitched, individually bedded blocks into a low perimeter skirt.
R2 raked each broken end along its bed, staggered the courses into
one another and fitted shorter hull slices at tapering ends.
R3 carried thin bedding around the broken ends, corrected exterior normals
and refitted each pitched stone inside the module envelope.
R4 broke the top arrises, added small shed plates along the low sides
and seated the end stones on the 12 m stations.
"""
import w2_rock as rock

PLAYER_EYE = (-5.4, 4.82, 11)
PLAYER_LOOK = (0, 2, -5)
EYE_TARGET = (0, 2, -6)
EYE_YAW = -139
EYE_HEIGHT = 4.4
EYE_DISTANCE = 1.17


def build():
    rock.rock_pile(narrow=False)


def review_context():
    rock.review_road(13.2, 38, center=(-1.8, 0, -3), van=(-5.4, 13.3))
