"""36 m cliff beside the road. 24 m along z, 10 m deep.
The player looks along the face from the canyon lane at van-roof eye height.

R1 established the silhouette, measured beds and roof-height view.
R2 Cut oblique flags across the B joint and weathered their lips.
R3 Gave the fault a down-tilted shoulder that terminates at 18 m.
R4 Let some resistant beds pinch out in the interior of the tile.
"""
import w2_canyon as canyon


PLAYER_EYE = (-16, 4.82, 13)
PLAYER_LOOK = (2, 11, -1)
EYE_YAW = -63
EYE_HEIGHT = 6
EYE_DISTANCE = 2.1


def build():
    canyon.wall(54, low=False)


def review_context():
    canyon.witness()
