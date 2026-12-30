"""Rubber-tyred road gantry in industrial yellow. Close-up construction is my
own, informed by the charcoal castings and caution enamel on the magnet crane.

R1: four tapered uprights on tandem tyre bogies, twin girders and a nested
ISO spreader under a traversing power trolley.
R2: fit a vented genset between the bogies, a boarding ladder and striped
girder buffers. Raise the overhanging toe plates into their sill envelope.
R3: break up the tall plain uprights with bolted sleeve sections, V-knees
and amber wheel-end clearance markers. Give the cab a visor and stronger
sensor, connect the ladder to a landing and fit collision to the genset lid.
R4: split the formed uprights and their bracing at the 12 m collision limit.
R5: use provisional batch 3 w1-cranes.png to fit long cream clearance bars
and striped collars to the sloping legs, and give the cab blue-green glass.
R6: strengthen the beacon cores and radial fades for the approved freeway
night skyline. Give the white floodlights their own tilted halos.
R7: use provisional batch 3 w1-crane-alley.png for the yellow yard enamel.
Carry it onto the steelwork, ladder, trolley and spreader. Check it across
the road with the load over the left lane and stacked boxes behind the legs.
R8: against w1-crane-alley.png, lift the yellow on the shaded steel, extend
the dark foot collars and lay the diagonal bands flush on their sloping
faces. Aim the review worklights across the legs.
R9: against the same alley picture, separate the roof lights from the
enamel with warmer amber cores and fades. Widen the white work lenses and
flatten their halos to follow the reflector's shape.
"""
from w1_cranes import rtg, scale_boxes as review_context

PLAYER_VIEW = PLAYER_EYE = (0,4.82,30)
PLAYER_LOOK = (0,10.5,0)
EYE_YAW = 137
EYE_HEIGHT = 2.2
EYE_DISTANCE = 1.83


def build():
    rtg()
