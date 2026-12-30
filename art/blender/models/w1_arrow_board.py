"""Towable maintenance arrow board with three individually switched lamp arrays.
Absent from the approved pictures. Built as the real object, twice as bold in the roadblock family colours.

R1 set a 2.6 x 1.3 m display on the stabilised trailer.
R2 fitted the A tongue and brought the lamp pitch closer to make the shaft
continuous at range. R3 doubled the arrowhead shoulders after the native
120 m crop showed a slender point. R4 fitted dark sockets behind every
address and two folded display channels on the rear of the cabinet.
"""
import w1_props

EYE_YAW = 157
EYE_HEIGHT = 3.02
EYE_DISTANCE = 1.91
PLAYER_VIEW = (3.6, 4.82, 16)
PLAYER_EYE = PLAYER_VIEW


def build():
    w1_props.arrow_board()


def review_context():
    # The level switches one signal on at a time. Show the merge left state.
    import bpy
    for name in ("light_arrow_right", "light_bar"):
        bpy.data.objects[name].hide_render = True
