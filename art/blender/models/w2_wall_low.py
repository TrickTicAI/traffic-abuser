"""12 m bench beside the road. 24 m along z, 10 m deep.
The player looks along the face from the canyon lane at van-roof eye height.

R1 established the silhouette, measured beds and roof-height view.
R2 Broke the planar strip into inclined flags with bedding partings.
R3 Built a tilted buttress which ends below the 12 m bench.
R4 Interrupted the toe-side ochre and reduced the repeated fissures.
"""
import w2_canyon as canyon


PLAYER_EYE = (-16, 4.82, 13)
PLAYER_LOOK = (2, 5, -1)
EYE_YAW = -63
EYE_HEIGHT = 6
EYE_DISTANCE = 1.35


def build():
    canyon.wall(11, low=True)


def review_context():
    canyon.witness()
