"""Rounded sage bush, 1.2 m across. At most 300 triangles.
R1: radial folded blades, forked stems or dead limbs. Roof view on the verge approach.
R2: Grouped sage crowns around a low woody centre; the crowns looked too solid.
R3: Opened the crowns into individually lobed sprays of grey sage and dry chaff.
R4: Filled the open centre with a low cushion of old leaves under the new growth.
R5: Replaced the solid undergrowth with drooping outer sprays and upright inner shoots.
"""
import w2_desert as desert

PLAYER_EYE = (-5, 4.82, 5)
PLAYER_LOOK = (0, 0.3, 0)
EYE_YAW = -35
EYE_HEIGHT = .80
EYE_DISTANCE = 1.8


def build():
    desert.scrub("b")


def review_context():
    desert.roadside_witness(2, van_z=-12)
