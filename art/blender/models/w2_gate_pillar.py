"""Natural 16 × 60 × 12 m gatepost. Its x = 0 inner face holds within 0.5 m
through y = 30. The roof view approaches the 2-8 gate on the landing apron.

R1 established the silhouette, measured beds and roof-height view.
R2 Split the sandstone shoulders and chipped the exposed rock faces.
R3 Broke the upper obelisk into a cleft, with a second shorter rock tooth.
R4 Wrapped surface weathering onto the approach and exit sides.
R5 Seated the outer tooth on a collidable ledge through the 30 m joint.
"""
import w2_canyon as canyon


PLAYER_EYE = (-10, 4.82, 56)
PLAYER_LOOK = (3, 17, 0)
EYE_YAW = -45
EYE_HEIGHT = 11
EYE_DISTANCE = 4.8


def build():
    canyon.gate()


def review_context():
    canyon.witness(-10, 25)
