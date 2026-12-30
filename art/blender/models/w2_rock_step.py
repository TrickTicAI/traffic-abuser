"""12 m terrace tile under the upper paved edge, x = 0 to 1.2,
y = -8.5 to -0.3. The runner sees its outside face from a van one terrace down.

R1 established the silhouette, measured beds and roof-height view.
R2 Cut inclined sediment partings and a split face into the drop.
R3 Modelled the concrete beam’s drip groove and local run-off stains.
R4 Reduced the dark scoring on the exposed cut to let the upper beam read.
"""
import w2_canyon as canyon


PLAYER_EYE = (10, -3.18, 13)
PLAYER_LOOK = (0.8, -4, 0)
EYE_YAW = 131
EYE_HEIGHT = 4
EYE_DISTANCE = 1.6


def build():
    canyon.rock_step()


def review_context():
    canyon.witness(8, 2, -8)
