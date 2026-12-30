"""Tipper's three-lane rockfall. Origin at the upstream face, 6 m deep,
x = ±9 m, rock at 8 m. Lane 1 stays clear from x=-5.8 to -1.4 and floor
to y=6 m. The slab above the needle has a flat soffit. Roof view on the
van in lane 1, close enough to see its clearance.

R1 staggered courses, a spanning ochre slab and a bolted warning frame.
R2 sharpened the corners against the hull and broke the bedding with pinched
ironstone lenses and more irregular faces under canyon light.
R3 split the crown along its depth, lifted peeled bedding at its crest
and dressed the full six-metre cheeks and soffit to the exact opening.
R4 set the front hull on the weathered face and gave the cheeks and soffit
their full-depth hulls.
"""
import w2_rock as rock

PLAYER_EYE = (-3.6, 4.82, 13.5)
PLAYER_LOOK = (-3.6, 4.2, -2.5)
EYE_TARGET = (-1.2, 4, -2.5)
EYE_YAW = -163
EYE_HEIGHT = 6.5
EYE_DISTANCE = 1.14


def build():
    rock.rubble_wall()


def review_context():
    rock.review_road(13.2, 34, center=(0, 0, 1), van=(-3.6, 15.4))
