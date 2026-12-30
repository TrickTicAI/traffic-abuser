"""2-6: wind source off the left shoulder. Three independently rotating
open shells of sand on one axis, 30 m high, about 3 m wide at ground and
12 m at the crown. The player sees it across the verge from a moving van.
R1 wrapped three widening, translucent helical sheets around the vertical axis.
R2 smoothed the nested sheets, narrowed the waist and offset it from the crown; the road now passes beside it.
R3 broke up the spiral density, feathered the crown and grounded the foot on a sand flat.
R4 separated coarse sand from sunlit fines to preserve vertex opacity after Godot import.
"""
import w2_burst as burst

PLAYER_EYE, PLAYER_LOOK = (23,4.82,61), (0,11,0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 80, 9, 4.6


def build():
    burst.dust_devil()


def review_context():
    burst.road_context(road_x=18,van_x=18,van_z=10,length=62)
    burst.ground_witness(63,66,x=10)
