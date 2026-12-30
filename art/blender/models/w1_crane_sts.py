"""Four-legged quayside crane. The skyline, colour and lights come from the
freeway and toll pictures. The close-up construction is my own.

R1: establish the full rail footprint, portal, raked upper legs and stayed
horizontal jib, with the machinery house and a working trolley below.
R2: fill the blank landside frame with a seven-flight stairway, add the
waterside caged ladder, foot sockets and portal worklights. Step around
the quay for a clearer view between the leg pairs.
R3: join the ladder to the stair with a guarded portal walk. Add bolted
knee plates and foot markers for the roof approach, thicken the silver
pendants and give their boom ends visible clevis pins. End the leg hull
at the 12 m fabrication seam.
R4: preserve the large box-section bevels, but square off the six high
top-chord runs and motor-house vent fins to meet the 800 kB budget.
R5: use provisional batch 3 w1-cranes.png to widen the leg sections, stripe
the foot collars, light the stair landings and rail the machinery deck.
The elevation control turns clockwise as viewed from +z.
R6: strengthen the beacon cores and radial fades for the approved freeway
night skyline. Give the white floodlights their own tilted halos.
R5 was the only batch 3 round on this crane.
"""
from w1_cranes import scale_boxes as review_context, sts

PLAYER_VIEW = PLAYER_EYE = (0,4.82,60)
PLAYER_LOOK = (-12,29,0)
EYE_YAW = 144
EYE_HEIGHT = 3.2
EYE_DISTANCE = 1.11


def build():
    sts()
