"""2-lane portal in a 30 × 20 m bluff with a 24 m unlit bore.
The opening is 10.8 m wide and 8 m at the crown. The player sees the mouth
from a van approaching on the centre line.

R1 established the silhouette, measured beds and roof-height view.
R2 Cast the spring blocks and keystone; fractured the rock cheeks.
R3 Built the black optical stop and broken brow; moved the van off centre.
R4 Split the roofline asymmetrically and lowered the left ledge.
"""
import w2_canyon as canyon


PLAYER_EYE = (0, 4.82, 26)
PLAYER_LOOK = (0, 5, -2)
EYE_YAW = 158
EYE_HEIGHT = 5
EYE_DISTANCE = 1.5


def build():
    canyon.portal(2)


def review_context():
    canyon.portal_witness(2)
