"""Dry Run dispatch board for 4 lanes on 3.6 m centres. Origin on the road
centre line. Post inner faces are 1.5 m outside the outer lanes. Truss soffit
14 m. Flat 7.2 × 1.4 m canvas pitched 8° toward traffic. Van-roof eye 30 m out.
R1 fitted the display and individual lane circuits to a twin-face Warren truss.
R2 opened up the splice plates, anchored the legs with gussets and raised the red beacons.
R3 exposed the worn zinc at the joints and fitted service doors and mounting cleats.
R4 ran a common carrier behind the hangers so every head bears on steel between web nodes.
"""
import w2_signal as signal

PLAYER_EYE, PLAYER_LOOK = (0,4.82,30),(0,12,0)
EYE_TARGET = (0,15.78,0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 158,7.2,0.91


def build():
    signal.board(4)


def review_context():
    signal.witness(0,4)
