"""Level 1-5's whole roof crossing. Three lanes at 3.6 m pitch replace the
reference's four. Its 0.7 m islands keep the queues clear and its 12 m canopy
has a 4.5 m underside and a continuous, flat 4.9 m landing.

R1 laid out the two end pieces, four islands, two booms and three bay lamps.
R2 opened the glazing, flared the plate capitals, narrowed the raised lip
and repeated the front and rear signal faces in the roof membrane.
R3 cut back the core that masked the fascia from the queue. The outer left
booth now shares the lane-one circuit, and the three lanes share one roof hull.
R4 carried the brushed crossing strips through the ends, repeated the queue
signals on the columns, and fitted the three rails' shapes on every island.
The two boom hinges sit on the exit plane at z = -6 m.
R5 closed the two end-corner mitres and contained the shoulder treads
inside the 14.8 m roof span.
R6 carried flush self-lit edge strips from end to end, brightened the
zinc and added a 1.2 m soft fascia halo for the distant approach.
"""
import w1_toll

EYE_YAW = 160
EYE_HEIGHT = 5.2
EYE_DISTANCE = 1.39
PLAYER_VIEW = (0, 4.82, 30)
PLAYER_EYE = PLAYER_VIEW
PLAYER_LOOK = (0, 3.05, 2)


def build():
    w1_toll.plaza()
