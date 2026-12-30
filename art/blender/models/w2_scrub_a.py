"""Pale grass tuft, 0.6 m tall. At most 300 triangles.
R1: radial folded blades, forked stems or dead limbs. Roof view on the verge approach.
R2: Added nodding seed heads above the clump.
R3: Thinned and curled the blades, with a short, wind-torn outer skirt.
"""
import w2_desert as desert

PLAYER_EYE = (-5, 4.82, 5)
PLAYER_LOOK = (0, 0.3, 0)
EYE_YAW = -35
EYE_HEIGHT = .80
EYE_DISTANCE = 1.8


def build():
    desert.scrub("a")


def review_context():
    desert.roadside_witness(2, van_z=-12)
