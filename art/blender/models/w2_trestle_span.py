"""Upstream origin. 40 x 12.6 m running surface, rail top 1 m, girder toe
−2.2 m and half bents to −40 m. Roof view enters the span in Bridge Out.
R1 built plate girders, full-height paired half-bents and cross bracing.
R2 braced the longitudinal knees and riveted splices to the plate girders.
The four 4 m dashes start 3 m in at 10 m pitch to tile exactly.
R3 joined the X-braces with polygonal fishplates and backed off the eye camera.
R4 split the visible face of the upper fascia and carried the tear down the girder web.
"""

import w2_bridge as bridge

PLAYER_EYE = (-3.6, 4.82, 9)
PLAYER_LOOK = (0, 0.25, -18)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -52, 42, 1.65
EYE_TARGET = (0, -19, -19)


def build():
    bridge.trestle()


def review_context():
    bridge.trestle_context()
