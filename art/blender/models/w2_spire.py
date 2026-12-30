"""Free-standing 28 m spire on a 9 m base below a viaduct.
A van approaches from the canyon road raised 8 m above its foot.

R1 established the silhouette, measured beds and roof-height view.
R2 Split the octagonal stack along one face with a separate fin.
R3 Narrowed the summit and extended the detached lower tooth.
R4 Added a thin, overhanging summit flag to catch the dawn light.
"""
import w2_canyon as canyon


PLAYER_EYE = (-16, 12.82, 31)
PLAYER_LOOK = (0, 11, 0)
EYE_YAW = -45
EYE_HEIGHT = 7
EYE_DISTANCE = 4.35


def build():
    canyon.spire()


def review_context():
    canyon.witness(-11, -2, 8)
