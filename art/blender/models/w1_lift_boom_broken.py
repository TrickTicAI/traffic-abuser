"""Snapped 0.6 m blade on the original gate casting.
R1 cut a jagged shear profile. R2 restored the intact blade's enamel up to
the torn aluminium edge, framed the whole post and fitted the hub hull.
R3 peeled back two metal skins and carried over the hood and anchored casting.
R4 matched the breakaway clamp, edge stripe and first lamp to the intact gate.
"""
import w1_lift

EYE_YAW = 151
EYE_HEIGHT = 1.65
EYE_DISTANCE = 2.30
PLAYER_VIEW = (3.6,4.82,14)
PLAYER_LOOK = (-.4,1,0)
PLAYER_EYE = PLAYER_VIEW


def build():
    w1_lift.boom(broken=True)
