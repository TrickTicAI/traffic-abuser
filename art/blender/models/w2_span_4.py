"""16.8 m wide concrete T-girders, z −6..6. Top −0.05 m, underside −1.6 m.
On a van on the lower road approaching the elevated crossing.
R1. Blocked the slab and haunched girder webs.
R2. Added transverse diaphragms, fascia joints and drainage tracks. The slab and webs
    have separate fitted hulls; the level supplies the road top.
R3. Darkened the lower arrises and soffit, kept stains within the paved width and
    changed the side view to read the diaphragm bays.
R4. Broke up the bare web faces with small form-tie pockets.
R5. Traced three oxide-stained drains onto the outer webs and ran dark half joints
    into both ends of the fascia. Drain stations differ by lane count.
"""
import w2_viaduct as bridge

PLAYER_EYE, PLAYER_LOOK = (0, -9.18, 30), (0, -3.3, 0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 132, -1.6, 1.28


def build():
    bridge.span(4)


def review_context():
    bridge.road_context(9.6, 0, 65, height=-14)
