"""4-lane arched bent, 3 columns to −40 m. Cap top −1.6 m, depth 2.4 m. Pitch 36 m.
On a van on the lower road approaching the elevated crossing.
R1. Set the shafts, cap and elliptical openings.
R2. Reframed the arch spring and capital, added moulded intrados borders, pour joints
    and battered feet. The haunch hulls are convex strips around the real openings.
R3. Added a cap drip course and tapered washes below it. Narrowed each foot to stay
    inside the paved width.
R4. Feathered the foot of each cap wash into the cast surface.
R5. Painted mineral and rust runoff at the cap and arch springs, a dark arch soffit
    and a fading wash-floor sand line around each foot.
R6. Kept one weather wash on each side face to clear coincident shading at the springs.
"""
import w2_viaduct as bridge

PLAYER_EYE, PLAYER_LOOK = (3.65, -9.18, 30), (0, -3.3, 0)
EYE_TARGET = (0, -6.4, 0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -151, 34, 1.60


def build():
    bridge.bent(4)


def review_context():
    bridge.road_context(3.6, 0, 65, road_x=3.65, height=-14)
