"""Three ribbon conductors, 36 m down -z from the pole foot.
View along the line from the middle lane, 9 m before the first pole.
R1: three staggered sags to the upper pin grooves.
R2: Deepened the three unequal sags and seated the middle wire clear of the pole.
R3: Darkened the oxidised conductor against dawn and showed both support poles.
"""
import w2_desert as desert

PLAYER_EYE = (-10.6, 4.82, 9)
PLAYER_LOOK = (1, 10, -12)
EYE_DISTANCE = 1.03
EYE_HEIGHT = 4.82


def build():
    desert.power_wire()


def review_context():
    desert.wire_witness()
