"""Elevated 12 m side tile. Kerb x −0.6..0, 0.25 m tall. Face x −0.3, top 1 m; posts at 2 m pitch. Fascia to −1.8 m.
On a van in the middle lane approaching the right shoulder.
R1. Set the corrugated section, post pitch and shoulder profile.
R2. Closed the inner fascia, traced the scupper drips and added rust flushing down the
    rail folds. Kerb, posts and the continuous rail envelope have fitted hulls.
R3. Cut kerb joints, rubbed through the top hem, folded the marker lenses and checked
    repeated tiles on both sides from the moving lane.
R4. Carried the kerb joints around the chamfer and kept their faces inside the placement
    envelope.
R5. Darkened the scupper runoff and banked sand on the road-facing chamfer.
"""
import w2_viaduct as bridge

PLAYER_EYE, PLAYER_LOOK = (-6.6, 4.82, 18), (0, .5, 0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 128, 3.4, 1.00


def build():
    bridge.deck_edge()


def review_context():
    bridge.side_context("w2_deck_edge")
