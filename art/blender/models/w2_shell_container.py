"""2-8, sun-bleached 40 ft box. 2.44 x 2.60 x 12.20 m, mount at floor centre.
Halves open outward 0..70 degrees about the lower edges at x = +/-1.22 m.
The runner approaches along the crest on the next trailer. The reference uses
saturated oxide red; this Dispatch shipment has faded to dry terracotta.
R1 built the deep folds, corner castings and hinged roof/end assemblies.
R2 stamped the roof, mounted the review shell on running gear and moved the scale van clear.
R3 spaced the roof pressings further apart and sharpened the door stamping to stay within the container budget.
"""
import w2_burst as burst

PLAYER_EYE, PLAYER_LOOK = (-3.6,4.0,13.0), (0,1.45,2)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 125, 3.8, 1.05


def review_context():
    burst.shell_context(12.2)


def build():
    burst.shell(container=True)
