"""Clean 60 m safe pier, upstream pivot, road ±4.5 m at zero. Body ±6.5 m
to -14 m, 12 m buttress pitch, 1.1 m parapets, hinge bearings and 5 m signals.
The roof view faces the leaf drive from the right-hand queue.
R1 established the capped monolith, five paired fins and the hinge machinery.
R2 added lift lines, form ties and drains to the long blank walls.
R3 seated the trunnions on anchor nuts and lifted their warning paint into view.
R4 wrapped the hinge stripes onto the approach walls and phased the pier dashes.
R5 replaced the small pillow blocks with shouldered trunnion castings,
guarded pinions and beacons, within x ±5.1 to ±6.5 and 2.6 m above the road.
R6 tightened the journal and lens hulls and cut hidden bevels from the tooth
flanks. R7 set each beacon on an outboard saddle to clear the mast from the
approach. R8 added a bright focal band and crown and framed the exposed
downstream wheel in the eye view.
"""
import w2_dam as dam

EYE_TARGET = (5.50,1.20,-58.70)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -43, 18.1, .14
PLAYER_EYE, PLAYER_LOOK = (2.75,4.8,-51.5), (5.54,1.30,-59)
build = dam.pier


def review_context():
    dam.approach(1.8, 5)
