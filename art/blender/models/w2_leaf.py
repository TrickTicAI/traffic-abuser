"""Spillway leaf. The hinge is the origin, the 9 x 16 m grating runs to -z.
The root rises 0–30° about x. Unlike the reference the spec calls for orange
openwork, no counterweight and an 8 m launch pad. Eye on the waiting trailer.
R1 established the shallow catch pan, tapered girders and twin toothed sectors.
R2 deepened the arrow points and added charcoal tails and pad edge rails.
R3 split the grid into replaceable cassettes and striped the free-end beam.
R4 recessed the edge channels under the paint and inset the striped nose.
R5 added striped side webs, bolted splices, exposed toothed sectors and tip
beacons. The 0.6 m girders rise 0.9 m at the hinge and 0.5 m at the tip.
R6 recessed the splice nuts inside each flange to keep the lane clear.
R7 returned the web stripes over the flange shoulders. From 100 m the
raised span had shown two plain black rails. R8 added a hot crown and band
to the red Fresnel lenses so both tips pick up light in either pose.
"""
import w2_dam as dam

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 139, 8, 1.25
PLAYER_EYE, PLAYER_LOOK = (-1.8, 5.6, 5), (0, 0, -7)
build = dam.leaf


def review_context():
    dam.approach(2.25, 9)
