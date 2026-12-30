"""At-grade 12 m side tile. Posts at 2 m pitch, 1 m rail top. Sand verge x 0..1.5 drops to −0.6 m.
On a van in the middle lane approaching the right shoulder.
R1. Set the corrugated section, post pitch and shoulder profile.
R2. Reduced the metal mirror finish and added splice rust on the folds. The sloped verge
    has fitted ground prisms.
R3. Sculpted the sandy crest between the posts, rubbed the top hem and folded each
    reflector toward both approaches. End profiles match.
R4. Set flat wash gravel into the bank below the post line.
R5. Added oxide islands to the broad fold and lightened the lengths of exposed zinc.
"""
import w2_viaduct as bridge

PLAYER_EYE, PLAYER_LOOK = (-6.6, 4.82, 18), (0, .5, 0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -53, 2.4, .80


def build():
    bridge.guard_rail()


def review_context():
    bridge.side_context("w2_guard_rail")
