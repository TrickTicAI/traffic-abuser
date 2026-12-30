"""Residential slab with two wings sharing a lift and stair core.
R1 established the different roof heights and the warm apartment facades.
R2 broke up the broad elevations with paired banks of shallow balconies.
R3 added alternating illuminated landings and increased the roof beacon size.
R4 joined the landing panes to the switchable window mesh and lifted their
brightness so the stair reads in the unlit scene."""

import kit
from props import circuit
from w1_skyline import Facades, air_handler, beacon, charcoal, concrete, course, steel

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = (-28, 34.82, 1.92)
PLAYER_VIEW = (-63, 34.82, 68)


def build():
    kit.no_collision("Residential slab beyond the viaduct.")
    windows = Facades("flats")
    course("plinth", 0, 0, 48, 16, 1., 0, 2.7, concrete())
    windows.storeys(-9, 0, 29, 15.3, .65, 2.7, 53.9)
    windows.storeys(14.7, 0, 17.1, 14.2, .55, 2.7, 50.7, offset=16)
    # The lift/stair spine divides the two wings from either long elevation.
    kit.box("lift_core", (3.9, 55.4, 16), (5.6, 27.7, 0), concrete(), .19)
    for x, width, depth, top in ((-9, 29.5, 15.7, 53.9), (14.7, 17.7, 14.7, 50.7)):
        course("parapet", x, 0, width, depth, .64, top, top + .75, steel())
        for y in (12.3, 25.1, 37.9):
            course("gallery_edge", x, 0, width, depth, .64, y - .33, y + .12, concrete())
        air_handler(x, top + .75, -1)
    for side in (-1, 1):
        for y in (8.8, 18.4, 28, 37.6, 47.2):
            for x in (-18, 17):
                kit.box("balcony_tray", (6.3, .37, 1.38), (x, y, side * 7.7), concrete(), .08)
                kit.box("balcony_screen", (6.25, .8, .16), (x, y + .56, side * 8.31), steel(), .06)
    kit.box("lift_overrun", (5, 2.2, 6), (5.6, 56.4, -2), charcoal(), .13)
    # Staggered landing lights reveal the stair spine between apartments.
    glazing = []
    for side in (-1, 1):
        for floor in range(2, 17, 2):
            glazing.append(kit.box("stair_glass", (1.55, 1.3, .16), (5.6, 3.2 * floor, side * 8.02),
                                   kit.mat("stairwell_glass", "9FA992", .48, emit=.35), 0))
    beacon("roof", 5.6, 57.5, -1, 2, .42)
    circuit("light_windows", [windows.finish(), *glazing])
