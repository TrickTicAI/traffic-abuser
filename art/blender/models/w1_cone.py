"""Weighted orange traffic cone with two reflective sleeves.
Absent from the approved pictures. Built as the real object, twice as bold in the roadblock family colours.

Shared cone rounds (single, row and taper).
R1 established the 0.90 m silhouette, square foot and paired sleeves.
R2 clipped the rubber corners, flared the skirt and widened the lower sleeve
after the white bands almost merged in the roof views.
R3 gave the mouth a rolled edge and took one ring out of the weighted base.
R4 opened and darkened the throat, keeping a single cone at 152 triangles.
"""
import w1_props

EYE_YAW = 145
EYE_HEIGHT = 1.04
EYE_DISTANCE = 2.45
PLAYER_VIEW = (2, 4.82, 8)
PLAYER_EYE = PLAYER_VIEW


def build():
    w1_props.cone()
