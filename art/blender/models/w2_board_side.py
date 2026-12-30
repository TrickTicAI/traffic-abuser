"""Right-edge cantilever at x +0.9 m, projecting 5 m over the road with a
14 m soffit and 4.8 × 1.4 m face. View from the adjacent van roof 24 m out.
R1 mounted a charcoal display and twin amber flasher pods to the cantilever.
R2 added the forked support and widened the yellow cabinet cheeks.
R3 clipped the end gusset at the 5 m arm tip and fitted rear service doors.
R4 coarsened the compact display to 16 × 4 diodes to fit the sign budget.
"""
import w2_signal as signal

PLAYER_EYE, PLAYER_LOOK = (-3,4.82,24),(-2,12,0)
EYE_TARGET = (-2.4,15.35,0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 158,7.2,1.84


def build():
    signal.side_board()


def review_context():
    signal.witness(-4.8,2)
