"""Rockfall release net, origin at the rim under the anchor. A 4 m
cantilever holds three 2 m-class stones. The road is toward -x and 32 m below.
The camera looks up from a van roof 20 m out from the cliff.

R1 twin bolted legs and a fork beam support the cable bag and hinged grate.
R2 seated the load in the slings, moved the warning lamp under its
bracket and fitted a latch, bearing drums and a yellow striking edge.
R3 tipped the sensor down toward the road and marked the beam cheeks
and underside of the latch with hazard stripes.
R4 replaced the pin beacon with a 3.38 m sloped diffuser, a striped fixed
throat collar with eight lenses, a 0.62 m sensor and a 5 m feathered halo.
R5 wrapped the warning onto both beam cheeks and turned the eye down-road.
The first roof sheet showed the cyan end cap competing with the bar at 120 m.
R6 widened the red return windows toward the anchor and strengthened the
halo core against the dawn sky. The separate distance sheet shows the loaded
net from a trailer at eye y = 4.8 m, 20, 60 and 120 m upstream.
"""
import w2_rock as rock

PLAYER_EYE = (-20, -27.18, 12)
PLAYER_LOOK = (-2, 0, 0)
EYE_TARGET = (-1.6, 0.7, 0)
EYE_YAW = -128
EYE_DISTANCE = 1.62
EYE_HEIGHT = 3.6


def build():
    rock.rock_net()


def review_context():
    rock.net_context()
