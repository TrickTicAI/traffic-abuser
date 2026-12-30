"""Seven cones cross a lane from the shoulder toward -z over 24 m.
Absent from the approved pictures. Built as the real object, twice as bold in the roadblock family colours.

Shared cone rounds (single, row and taper).
R1 established the 0.90 m silhouette, square foot and paired sleeves.
R2 clipped the rubber corners, flared the skirt and widened the lower sleeve
after the white bands almost merged in the roof views.
R3 gave the mouth a rolled edge and took one ring out of the weighted base.
R4 opened and darkened the throat, keeping a single cone at 152 triangles.
"""
import w1_props

EYE_YAW = 115
EYE_HEIGHT = 3
EYE_DISTANCE = 1.1
PLAYER_VIEW = (3.6, 4.82, 14)
PLAYER_EYE = PLAYER_VIEW
PLAYER_LOOK = (1.8, .45, -9)


def build():
    w1_props.cone_taper()
