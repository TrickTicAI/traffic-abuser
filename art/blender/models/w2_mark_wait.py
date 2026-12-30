"""A 3.6 m lane's yellow box hatch; repeat at 12 m from d 790 to 838.
The camera looks down from a van at the start of the queue.
R1 laid out a continuous two-way diamond stencil within narrow side rails.
R2 closed up the diamond pitch and cut wear in the tyre paths.
R3 matched the yellow to the neighbouring pier strip and backed up the roof view.
R4 nicked the outer rails where a queued tyre clips the stripe.
"""
import w2_dam as dam

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 150, 7, 1.03
PLAYER_EYE, PLAYER_LOOK = (-1.8,4.82,11), (0,0,-1)
build = dam.wait_mark


def review_context():
    dam.box("pier_road",(9,.18,21),(1.8,-.09,-1.5),dam.mat("asphalt_old"))
    dam.van(3.6,-6)
