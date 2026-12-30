"""Free gorge set piece. A 13.2 x 24 m concrete span, pitched 25 degrees on rubble,
with torn ends and hanging iron. Roof view looks down from the passing road.
R1 set a broken deck on a rubble bed and cracked the slab across its width.
R2 seated the low end in fractured masonry and added longitudinal splits and joists.
R3 exposed the concrete between plates of old asphalt and wedged the uphill rail.
R4 spread the uphill rubble into a retreating fan after its single column read as an intact pier.
"""

import w2_bridge as bridge

PLAYER_EYE = (-16, 15, -21)
PLAYER_LOOK = (0, 5, -1)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -40, 10, 1.35
EYE_TARGET = (0, 4.8, 0)


def build():
    bridge.fallen()


def review_context():
    bridge.fallen_context()
