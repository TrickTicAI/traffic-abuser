"""Crosswind above middle-lane asphalt. Distances are measured to the band's centre."""
import math

import w2_burst as burst

VIEWS = (
    ("120 m before the centre", (0,4.8,120), (0,3.2,0)),
    ("40 m before the centre", (0,4.8,40), (0,3.2,0)),
)
PLAYER_EYE, PLAYER_LOOK = VIEWS[0][1:]
EYE_TARGET, EYE_HEIGHT, EYE_YAW, EYE_DISTANCE = VIEWS[1][2], 4.8, 180, 40/30


def build():
    burst.stage(burst.gust)
    mast = burst.stage(burst.windsock, (7.4,0,11))
    burst.child(mast,"sock").rotation_euler.z = -math.pi/2


def review_context():
    burst.gust_context(both_views=True)
