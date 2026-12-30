"""Reversible warning panel, canted twenty degrees toward the paved edge.

R1: Lay out three chevrons on both sides of the canted, twin-stake board.
R2: Open the silver lip around the face, fit steel stake sockets and reframe the complete panel.
R3: Rivet both ends through the face and correct the view for the offset of the roadside posts.
R4: Keep the two faces and widen the stakes to 0.16 m. Power the three arrows on each face.
R5: Warm the yellow arrows back to amber and give each post socket a taller dark sleeve.
R6: Catch a highlight on the socket lip so the thicker stake stays distinct from its breakaway shoe.
"""
import w1_lamps

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 155, 1.68, 2.16
# Offset from the sheet renderer’s model bounds to the van-roof eye.
PLAYER_VIEW = (-7.92, 4.82, 18)


def build():
    w1_lamps.chevron()
