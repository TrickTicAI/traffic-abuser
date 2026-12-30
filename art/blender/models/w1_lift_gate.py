"""Full-height green finish portal with a high blank sign at station 1645.
R1 established the carrier, four ropes, through opening, inward chevrons and UV board.
R2 plated the lifting corners and stiffened the sign and upright edges.
R3 pinned the clevises, swaged the cable terminals and outlined the blank marquee.
R4 followed the lit inner lip with a continuous feathered green halo.
R5 replaced the low hung frame after the approach showed the rising leaf
occluding it. Rigid pins, a 16 × 4 m high board and two bracketed rails
outline the full portal. All runtime optics remain static.
R6 raised the board from 29–33 to 36–40 m after the 40° roof view hid it.
Bolted saddles carry the higher beam on the original tower caps.
R7 tested the upper arrows on the outside of the board. The near right web
masked one arrow. R8 seated both arrows inboard on brackets above the text
face at 40.95 m and backed the eye view out to show their carrier.
"""
import w1_lift

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 155,11.0,2.95
EYE_TARGET = (0,21.0,0)
PLAYER_VIEW = PLAYER_EYE = (0,4.82,30)
PLAYER_LOOK = (0,19,0)


def build():
    w1_lift.gate()
