"""One side tower with two-sided countdown optics. The dedicated lift table
numbers its top lens 0. The tapered lattice meets its original 2.6 m cap at 40 m.
R1 set the tidal pier, seven braced bays, machinery house and hooded lenses.
R2 gave the pier construction joints and a tidal boot, fitted the bell's
housing to its flasher and simplified the lattice edges and optics.
R3 gusseted and riveted the tower knees and vented the headstock housing.
R4 lifted the steel value to separate the gray bracing from the oxide legs.
R5 left 4 cm of clearance at the weight-guide toe so Godot import quantisation
keeps it above the 12 m clipping plane.
R6 widened each lens to 1.94 m for the corrected 205 m sightline.
R7 flared the leg envelope toward the quay and along the road. Rebuilt the
underwater pier, crossed box bracing, ring frames, cantilevered walkway,
recessed signal cabinets and the overhanging sheave house.
R8 raised the lowest ring clear of the porcelain bell. Kept bevels on the
leg castings and cab while cutting the gussets and rolled frames square.
"""
import w1_lift

EYE_YAW = 150
EYE_HEIGHT = 24.82
EYE_DISTANCE = 9.3
EYE_TARGET = (4,16,0)
PLAYER_VIEW = (-6.6,4.82,18)
PLAYER_LOOK = (2.9,15,0)
PLAYER_EYE = PLAYER_VIEW


def build():
    w1_lift.tower()
