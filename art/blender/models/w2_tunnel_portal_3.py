"""3-lane portal in a 30 × 20 m bluff with a 24 m unlit bore.
The opening is 14.4 m wide and 8 m at the crown. The player sees the mouth
from a van approaching on the centre line.

R1 established the silhouette, measured beds and roof-height view.
R2 Cast the spring blocks and keystone; fractured the wide spandrels.
R3 Deepened the dark bore with an optical stop behind the truck route.
R4 Interrupted the raised rim with different-height sandstone shoulders.
"""
import w2_canyon as canyon


PLAYER_EYE = (0, 4.82, 26)
PLAYER_LOOK = (0, 5, -2)
EYE_YAW = 158
EYE_HEIGHT = 5
EYE_DISTANCE = 1.5


def build():
    canyon.portal(3)


def review_context():
    canyon.portal_witness(3)
