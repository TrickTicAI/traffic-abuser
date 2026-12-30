"""Six overlapping cartridge cases step down to the striped impact nose.

R1 stepped six graphite cassettes down to the striped impact plate.
R2 folded the sliding side rails into a W and exposed ochre crush cartridges
below separate deck lids. R3 widened and brightened the dark nose stripes,
simplified the lid profiles and kept six usable landings. R4 recessed the
rear lamps onto side shelves to keep them level with the highest lid.
"""
import w1_props

EYE_YAW = 139
EYE_HEIGHT = 2.05
EYE_DISTANCE = 1.16
PLAYER_VIEW = (2, 4.82, 14)
PLAYER_EYE = PLAYER_VIEW
PLAYER_LOOK = (0, .7, 3)


def build():
    w1_props.crash_cushion()
