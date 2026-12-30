"""3-lane missing span, origin at the break, last 12 m of deck toward +z.
The game lays its road over the −0.072 m surfacing. Roof view crosses the gorge
beside the torn end. R1 built two peeled W-beams, fracture teeth and a cracked arched bent.
R2 rounded the arch, added fascia runoff and shortened the last free rail fold.
R3 opened transverse rebar ties and spalled the fascia near the torn corners.
"""

import w2_bridge as bridge

PLAYER_EYE = (-14, 5.2, -11)
PLAYER_LOOK = (0, -1, 2)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -29, 13.6, 1.4
EYE_TARGET = (0, -2.5, 4)


def build():
    bridge.fractured_deck(3)


def review_context():
    bridge.break_context(6.6)
