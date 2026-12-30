"""Stepped 18 × 12 × 24 m crusher plant with hopper, two inclined conveyors, dust hood, cyan eye and amber beacon.

At the quarry road approaching the crushing line.
The key picture supplies the materials. The scenery spec supplies the structure.
R1: Built the elevated jaw, hopper and inclined belts. The near camera cut off the hopper.
R2: Opened the bin, widened the belts and added a dust cyclone and protective louvres.
R3: Added feed-lip hazard bars and visible belt rollers.
R4: Gave the two service floors a yellow upper rail and spaced uprights.
"""
import w2_works as works

PLAYER_EYE = (40, 4.82, 65)
PLAYER_LOOK = (0, 5.8, 0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 145, 21, 2.3


def build():
    works.crusher()


def review_context():
    works.witness(17, 0, 12)
