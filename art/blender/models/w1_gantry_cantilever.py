"""Single-post variable message board.

R1: Hang a dim amber matrix on a two-sided lattice above the shoulder.
R2: Open the bracing behind the board, brace the shoulder, and match horizontal and vertical diode spacing.
R3: Fasten the knee and cap each warning lens with a visor to separate it from the matrix.
R4: Seat the box post on concrete and taper the braced arm towards the hooded amber matrix.
R5: Move the board outward to reveal the root bracing and give the shoulder clamp its own collision.
R6: Bolt both faces of the clamp and separate the hot flasher cores from their amber annuli.
"""
import w1_lamps

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 154, 2.8, 1.7
# Offset from the sheet renderer’s model bounds to the van-roof eye.
PLAYER_VIEW = (-4.135, 4.82, 17.92)


def build():
    w1_lamps.cantilever()
