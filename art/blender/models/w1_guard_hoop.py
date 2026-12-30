"""Yellow bent-tube toll booth guard on bolted foot plates.

R1 swept the U through two bends with a continuous crown and mid rail.
R2 brightened the yellow enamel and added welded sockets and anchor bolts.
R3 added reflective sleeves when the upper rail nearly disappeared at 40 m.
R4 joined the sleeves into one centre cuff and pulled the anchor plates
inboard so the complete guard is 1.60 m wide.
"""
import w1_props

EYE_YAW = 160
EYE_HEIGHT = 1.04
EYE_DISTANCE = 1.39
PLAYER_VIEW = (3.6, 4.82, 10)
PLAYER_EYE = PLAYER_VIEW


def build():
    w1_props.guard_hoop()
