"""Fallen rock at the foot of the cliff, 14 m along z by 6 m across.
The +x wall side rises to 3 m. The player passes on a van at the verge.

R1 established the silhouette, measured beds and roof-height view.
R2 Tilted the larger fallen flags in opposing directions.
R3 Added thin spalls where the slabs landed on one another.
R4 Replaced the larger rectangular silhouettes with fractured wedges.
"""
import w2_canyon as canyon


PLAYER_EYE = (-8, 4.82, 13)
PLAYER_LOOK = (0, 1, 0)
EYE_YAW = -57
EYE_HEIGHT = 3.3
EYE_DISTANCE = 1.55


def build():
    canyon.talus()


def review_context():
    canyon.witness(-6.5, -5.5)
