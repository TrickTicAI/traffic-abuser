"""Station 1600 trunnion pier. Its bearing axis meets the deck centreline height.
R1 roughed out the cast stand, flasher and water pier.
R2 centred the shaft on the leaf hinge, fitted its circular hull and set
the grease-pump enclosure above it. The eye view inspects the deck-level casting.
R3 ribbed the casting, added striped access covers and split the tidal concrete.
R4 gave the amber flasher a stepped Fresnel profile and squared the cast webs.
"""
import w1_lift

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 126,22.0,1.55
PLAYER_VIEW = PLAYER_EYE = (-6.6,4.82,18)
PLAYER_LOOK = (2,1,0)
EYE_TARGET = (2,1.0,0)


def build():
    w1_lift.hinge()
