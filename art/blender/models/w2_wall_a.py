"""36 m cliff beside the road. 24 m along z, 10 m deep.
The player looks along the face from the canyon lane at van-roof eye height.

R1 established the silhouette, measured beds and roof-height view.
R2 Aligned beds with a hanging flag and a broad, split upper face.
R3 Rooted an inclined fin in the lower red beds and lit its undercuts.
R4 Interrupted the ochre/cream lenses between the shared joint datums.
"""
import w2_canyon as canyon


PLAYER_EYE = (-16, 4.82, 13)
PLAYER_LOOK = (2, 11, -1)
EYE_YAW = -63
EYE_HEIGHT = 6
EYE_DISTANCE = 2.1


def build():
    canyon.wall(11, low=False)


def review_context():
    canyon.witness()
