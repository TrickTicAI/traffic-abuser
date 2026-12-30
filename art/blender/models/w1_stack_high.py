"""Four 6.2 m bays of full-size cargo, with a work mast above the skyline.
R1 established two bonded rows with a 3/4/4/2 profile. R2 simplified the
hidden party walls, moved the mast into silhouette and split its landing around
the foot. R3 added a mast collar, yoke and visor bars, and cut the sill tape
back to a pair of inserts per exposed side. The final casting cheeks separate
the courses while their flat lids keep the distant silhouette clean.
A further night pass enlarged the work light and added a feathered halo."""
import w1_containers as containers

PLAYER_VIEW = (-16, 4.82, 21)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -115, 4.82, 1.10


def build():
    yard = containers.Yard()
    containers.high(yard)
    yard.finish()
