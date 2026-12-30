"""Three offset terraces overlooking the freeway.
R1 stacked the footprints and placed service plant on the setbacks.
R2 edged the terraces with rails and divided the broad walls with stone piers.
R3 added occupied floor bands and a louvred plant screen below the roof light.
R4 added an exhaust flue to give that screen a profile beside the beacon."""

import kit
from w1_skyline import Facades, air_handler, beacon, charcoal, concrete, course, steel

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = (-35, 34.82, 1.9)
PLAYER_VIEW = (-51, 34.82, 47)


def build():
    kit.no_collision("Stepped offices in the background district.")
    windows = Facades("terraces")
    course("street_plinth", 0, 0, 36, 28, 1.2, 0, 2.8, concrete())
    tiers = [(0, 0, 35.4, 27.5, 2.8, 15.6), (2.5, -2.1, 29, 22.2, 15.9, 28.7),
             (5, -4, 20.6, 16.4, 29., 38.6)]
    for i, (x, z, w, d, lo, hi) in enumerate(tiers):
        windows.storeys(x, z, w, d, 1.1, lo, hi, offset=7 * i)
        course("terrace_sill", x, z, w + .42, d + .42, 1.14, hi, hi + .55, concrete())
        air_handler(x - w / 2 + 2.4, hi + .55, z + d / 2 - 1.8, .68)
        for side in (-1, 1):
            kit.box("terrace_rail", (w - 2.6, .5, .28),
                    (x, hi + .75, z + side * (d / 2 - .22)), steel(), .06)
            for dx in (-w * .31, w * .31):
                kit.box("stone_pier", (.55, hi - lo, .37),
                        (x + dx, (lo + hi) / 2, z + side * d / 2), concrete(), .04)
    kit.box("mechanical_screen", (7.6, 2.05, 3.6), (4, 40.17, -5), steel(), .20)
    for y in (39.72, 40.36):
        kit.box("screen_louvre", (6.6, .23, .17), (4, y, -3.16), charcoal(), 0)
    kit.cyl("extract_flue", .65, 1.45, (2.3, 41.22, -5), charcoal(), "y", 12, .06)
    beacon("roof", 5, 41.2, -5, .55, .43)
    windows.finish()
