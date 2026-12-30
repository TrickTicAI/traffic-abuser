"""Dead branchy shrub, 1.5 m tall. At most 300 triangles.
R1: radial folded blades, forked stems or dead limbs. Roof view on the verge approach.
R2: Varied heights and sweeps of the forks; simplified the small spurs.
R3: Added bleached snapped twig ends on alternating branches.
"""
import w2_desert as desert

PLAYER_EYE = (-5, 4.82, 5)
PLAYER_LOOK = (0, 0.3, 0)
EYE_YAW = -35
EYE_HEIGHT = .80
EYE_DISTANCE = 2.3


def build():
    desert.scrub("c")


def review_context():
    desert.roadside_witness(2, van_z=-12)
