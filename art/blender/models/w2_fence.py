"""12 m side tile, three sagging wires, posts every 4 m at x = +6.
R1: raked split timber with continuous half-spans at both joins.
Roof view from the middle lane 18 m before the tile.
R2: Added wire fastenings and broadened the wire in the passing view.
R3: Darkened the oxidised wires against the ground; splintered the post crowns.
"""
import w2_desert as desert

PLAYER_EYE = (-6.6, 4.82, 18)
PLAYER_LOOK = (6, 0.85, 0)
EYE_HEIGHT = 1.2


def build():
    desert.fence()


def review_context():
    desert.roadside_witness(0, van_z=-14)
