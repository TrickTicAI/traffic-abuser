"""Sand at the right-hand road edge. 2.2 m inward across x, 10 m along z, at most 0.03 m thick on the road.
On a van in the middle lane approaching the right shoulder.
R1. Cut the low shoulder silhouette against the pale road.
R2. Sized the lobed footprint to its full width and feathered the windward tongue into
    the shoulder using vertex opacity.
R3. Combed the feather edge and tint into slanting wind streaks; the two footprints
    carry different crest positions.
R4. Mounted the drift against the sandy verge in its roof view and used the kit sand
    base colour.
"""
import w2_viaduct as bridge

PLAYER_EYE, PLAYER_LOOK = (-6.6, 4.82, 18), (0, .5, 0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -47, 3.7, 1.0


def build():
    bridge.sand_drift("b")


def review_context():
    bridge.side_context("w2_sand_drift_b")
