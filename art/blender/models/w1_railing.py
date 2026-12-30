"""Three galvanised guard rails and six anchor posts along the toll approach.

R1 set three rails on a 2 m stanchion pitch with a 6 m marker rhythm.
R2 folded each reflector into two faces visible on either approach.
R3 widened the marker blades and mounted the handrail on saddle brackets.
R4 changed the dark square handrail into a brighter rolled galvanised
section so its line survives beside the amber dots at 40 m.
R5 fitted 0.12 m square posts, a 0.12 m box handrail and 0.07 m lower rails.
Lighter galvanising, exposed feet and 0.25 m amber markers strengthen the night line.
"""
import w1_props

EYE_YAW = -80
EYE_HEIGHT = 1.45
EYE_DISTANCE = 1.1
PLAYER_VIEW = (-6.6, 4.82, 18)
PLAYER_EYE = PLAYER_VIEW


def build():
    w1_props.railing()
