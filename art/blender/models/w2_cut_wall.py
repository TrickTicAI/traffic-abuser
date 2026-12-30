"""12 m blasted tile. The 16 m cliff occupies x = 3 to 6 and the rubble
toe reaches x = 1.8. The player looks toward the uphill side from a van.

R1 established the silhouette, measured beds and roof-height view.
R2 Broke the blasted face into beds and added drill witnesses.
R3 Recessed the drill fan by course and shortened its interrupted grooves.
R4 Replaced the boxy rubble toe with angular, sheared wedges.
"""
import w2_canyon as canyon


PLAYER_EYE = (-7, 4.82, 15)
PLAYER_LOOK = (3, 6, 0)
EYE_YAW = -62
EYE_HEIGHT = 5.5
EYE_DISTANCE = 1.8


def build():
    canyon.cut_wall()


def review_context():
    canyon.witness(-4, 2)
