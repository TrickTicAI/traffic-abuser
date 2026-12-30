"""Lowered dump from the two following trailer roofs. Distances start at its rear lip."""
import math

from models import dump
import w2_burst as burst

VIEWS = (
    ("20 m behind the rear lip   /   same lane", (0,4.8,24.5), (0,1.85,1.8)),
    ("12 m behind the rear lip   /   3.6 m right", (3.6,4.8,16.5), (0,1.85,1.8)),
)
PLAYER_EYE, PLAYER_LOOK = VIEWS[0][1:]
EYE_TARGET = VIEWS[1][2]
EYE_HEIGHT = 4.8
EYE_YAW = math.degrees(math.atan2(3.6, -(16.5-EYE_TARGET[2])))
EYE_DISTANCE = math.hypot(3.6, 16.5-EYE_TARGET[2]) / 9


def build():
    burst.stage(dump.build)


def review_context():
    burst.road_context(van_z=None, length=180, road_z=-35)
    burst.road_grain()
    burst.ground_witness(360,360)
    burst.dawn_context()
    burst.roof_witness(both_views=True)
