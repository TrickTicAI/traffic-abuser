"""The last 8 m of cliff, mounted at y = 36 on a 24 m wall.
The player looks up from a van 36 m below its foot.

R1 established the silhouette, measured beds and roof-height view.
R2 Clipped the skyline teeth into asymmetric facets; scored the broken faces.
R3 Mounted the rim on the actual wall for the view from road height.
R4 Restored the scale van at road level below the mounted rim.
"""
import w2_canyon as canyon


PLAYER_EYE = (-18, -31.18, 32)
PLAYER_LOOK = (6, 3, 0)
EYE_YAW = -58
EYE_HEIGHT = 4
EYE_DISTANCE = 1.6


def build():
    canyon.rim()


def review_context():
    canyon.rim_context()
