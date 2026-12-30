"""Terminal at the right paved edge. Joint at z 0, outward flare and buried toe at +4 m.
On a van in the middle lane approaching the right shoulder.
R1. Set the corrugated section, post pitch and shoulder profile.
R2. Pinned the rolled tail to a rusted anchor shoe and added a bolted, oxide-stained
    splice.
R3. Added a steel keeper and anchor nuts at the buried toe, and traced a second
    weathered lap downhill.
R4. Joined a full at-grade tile to the approach for the scale view.
R5. Added oxide islands to the broad fold and lightened the lengths of exposed zinc.
"""
import w2_viaduct as bridge

PLAYER_EYE, PLAYER_LOOK = (-6.6, 4.82, 18), (0, .5, 0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -119, 2.35, 1.03


def build():
    bridge.guard_rail_end()


def review_context():
    bridge.side_context("w2_guard_rail_end")
