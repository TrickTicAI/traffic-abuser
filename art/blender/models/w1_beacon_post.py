"""The roadblock warning dome on a full-height, striped pedestal.

R1 lifted the roadblock dome on a 2.60 m post with a concrete foot.
R2 sloped the reflective wraps and put a turning mirror inside a translucent
ruby cover. R3 raised the anchor studs and widened the hot filament for
the roof view. R4 separated the stationary cover from the switched inner
lamp and reflector so turning the signal off extinguishes its whole core.
"""
import w1_props

EYE_YAW = 148
EYE_HEIGHT = 2.3
EYE_DISTANCE = 2.08
PLAYER_VIEW = (3.6, 4.82, 16)
PLAYER_EYE = PLAYER_VIEW


def build():
    w1_props.beacon_post()
