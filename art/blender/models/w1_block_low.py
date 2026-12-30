"""Three low quay blocks on a 60 m repeat, seen from the van roof above.
R1 set the roof heights, alley rhythm, windows, tanks and stair heads.
R2 gave the tanks hoods and added parapets and doors facing the street.
R3 filled a few warm floors and added ducts and penthouse door canopies.
R4 lowered the tallest tank hood to fit 20 m and shaded the street entrances."""

import kit
from w1_skyline import Facades, charcoal, concrete, course, steel

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = (-68, 34.82, 1.23)
PLAYER_VIEW = (-27, 34.82, 37)


def build():
    kit.no_collision("The row lies below the freeway parapet.")
    windows = Facades("quayside")
    # A continuous low service plinth, with complete buildings on both sides of
    # each boundary alley. The midpoint of the alley is the 60 m repeat joint.
    kit.box("service_plinth", (17, .44, 60), (0, .22, 0), charcoal(), 0)
    for i, (x, z, w, d, floors) in enumerate([(-.6, 19, 15, 19, 4), (1.6, -.6, 12.8, 16.5, 5),
                                             (-1.3, -20.2, 13.8, 16.9, 3)]):
        top = 1.4 + 3.2 * floors
        course("foundation", x, z, w, d, .35, .44, 1.4, concrete())
        windows.storeys(x, z, w, d, .45, 1.4, top, offset=i * 12)
        course("coping", x, z, w + .45, d + .45, .48, top, top + .42, steel())
        # Rooftop service ducts and penthouse doors are visible from above.
        kit.box("entry_lintel", (.75, .42, 3.25), (x - w / 2, 3.0, z + 3), steel(), .05)
        kit.box("vent_trunk", (2.8 + i, .6, .94), (x, top + .72, z - 2.5), steel(), .06)
        kit.box("stair_canopy", (2.3, .23, .85), (x - 2, top + 2.17, z + 4.86), steel(), .05)
        kit.box("roof_stair", (3.6, 1.9, 3.4), (x - 2, top + 1.37, z + 3), concrete(), .12)
        kit.cyl("roof_tank", 1.45, 2.05, (x + 2.6, top + 1.44, z - 3), steel(), "y", 16, .08)
        kit.cyl("tank_hood", 1.53, .32, (x + 2.6, top + 2.42, z - 3), steel(), "y", 16, 0, radius2=.3)
        for side in (-1, 1):
            kit.box("roof_upstand", (.26, .57, d - .5), (x + side * w / 2, top + .6, z), concrete(), .04)
        kit.box("stair_door", (1.1, 1.7, .12), (x - 2, top + 1.29, z + 4.73), charcoal(), .025)
        kit.cyl("tank_rim", 1.52, .18, (x + 2.6, top + 2.27, z - 3), charcoal(), "y", 16, 0)
    windows.finish()
