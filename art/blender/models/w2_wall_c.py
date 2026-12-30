"""36 m cliff beside the road. 24 m along z, 10 m deep.
The player looks along the face from the canyon lane at van-roof eye height.

R1 established the silhouette, measured beds and roof-height view.
R2 Cut the opposite-lipped flag faces across C’s zigzag joint.
R3 Built the narrower 22 m buttress and corrected the hull corner chips.
R4 Thinned the drawn splits; ochre gives way to iron-red stone in some beds.
"""
import w2_canyon as canyon


PLAYER_EYE = (-16, 4.82, 13)
PLAYER_LOOK = (2, 11, -1)
EYE_YAW = -63
EYE_HEIGHT = 6
EYE_DISTANCE = 2.1


def build():
    canyon.wall(93, low=False)


def review_context():
    canyon.witness()
