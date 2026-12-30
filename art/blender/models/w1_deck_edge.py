"""Right edge of the port freeway. The orange band sits high on a cast shoulder.
R1 built the three 4 m joint bays, the split-profile barrier hull and the outer fascia.
R2 set the lenses in dark channels, parted them at the 4 m grooves, and washed the cast faces and crown with vertex colour.
R3 added one bright amber glass tab beside every groove to give the continuous strip a visible night-time beat.
"""
from w1_deck import deck_edge

PLAYER_VIEW = (-6.55, 6.62, 18)  # Sheet origin is at bounds centre X/Z and lowest Y.
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 123, 3.85, 1.08


def build():
    deck_edge()
