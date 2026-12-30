"""2-6: orange/cream striped, 2.4 m open-ended fabric sleeve on a 6 m pole,
tail along -z. At the rim, a bank of these indicates the tailwind. The
runner looks across from a neighbouring van, just below the pivot.
R1 suspended the sewn taper from a hoop above a bolted, ferruled steel mast.
R2 brightened the sunlit fabric, simplified the hoop wire and set the mast beyond the paved edge.
R3 cut a rippled trailing hem and seated the rotating yoke on a bearing above the shoulder footing.
"""
import w2_burst as burst

PLAYER_EYE, PLAYER_LOOK = (-7.8,4.82,11), (0,4.5,-.9)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -69, 2.8, 3.5


def build():
    burst.windsock()


def review_context():
    burst.road_context(road_x=-7.8,van_x=-7.8,van_z=-10,length=34)
    burst.ground_witness(30,34,x=-6)
