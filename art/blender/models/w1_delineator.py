"""A flexible black lane-edge blade and a two-sided amber reflector.
Absent from the approved pictures. Built as the real object, twice as bold in the roadblock family colours.

R1 set a narrow flexible blade into a weighted base.
R2 added flex ribs and a metal bezel around the taller two-sided marker.
R3 added a heel reflector and reframed the close view to show the full post.
R4 split the amber face into two contrasting prism fields so its tall
warm rectangle reads differently from a bollard's all-round lantern.
R5 widened the reviewed blade to a 0.22 m paddle, fitted a 0.22 x 0.45 m
amber face above a white cuff and widened the rubber mounting foot.
"""
import w1_props

EYE_YAW = 145
EYE_HEIGHT = 1.12
EYE_DISTANCE = 4.6
PLAYER_VIEW = (-6.6, 4.82, 18)
PLAYER_EYE = PLAYER_VIEW


def build():
    w1_props.delineator()
