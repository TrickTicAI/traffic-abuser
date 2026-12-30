"""Level 2-2. Side view of the exposed ram and roof view 12 m behind the lip."""
from models import dump
import w2_burst as burst

PLAYER_EYE, PLAYER_LOOK = (0,4.8,16.5), (0,3.1,1.4)
EYE_TARGET = (0,2.65,.20)
EYE_HEIGHT, EYE_YAW, EYE_DISTANCE = 3.6,-76,1.15


def build():
    burst.pitch_dump(burst.stage(dump.build), 30)


def review_context():
    burst.road_context(van_z=None, length=60)
    burst.roof_witness()
