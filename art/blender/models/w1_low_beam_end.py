"""Static end suspension for the lane tiles.

R1: Pin the striped drop rod between paired saddle ears.
R2: Widen the review framing and fit pin retainers to both faces of the clevis.
R3: Fit a hex adjuster and locknut under the frame socket and set the roof view at 4.82 m.
R4: Light the three caution sleeves to pick out the beam attachment under the upper frame.
R5: Warm the lit bands after the first render clipped them to yellow.
R6: Keep the sleeve shoulders reflective and light the vertical faces at lower power than the beam lip.
"""
import w1_lamps

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 148, 1.1, 4.9
# Offset from the sheet renderer’s model bounds to the van-roof eye.
PLAYER_VIEW = (2, -0.125, 14)


def build():
    w1_lamps.hanger()
