"""The freeway's office tower, with a chamfered curtain wall and cyan crown.
R1 set the facade pitch and checked all four sides.
R2 grouped the pane colours by suite, added vertical fins and capped the cyan
band after it lit the whole roof terrace in the overhead views.
R3 raised the plant screen and split the obstruction lights across the roof.
R4 enlarged both beacon lenses after the night view lost them against the crown.
R5 drew the shoulder in by 4.35 m at floor 21, set the glazed crown storey
behind the bright cornice, and raised a red-lit mast above its plant room."""

import kit
from w1_skyline import Facades, air_handler, beacon, charcoal, concrete, course, cyan, halo, steel

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -37, 34.82, 4.3
PLAYER_VIEW = (-62, 34.82, 89)


def build():
    kit.no_collision("Office district beyond the viaduct.")
    windows = Facades("office")
    course("podium", 0, 0, 30, 30, 2.4, 0, 4.8, concrete())
    windows.storeys(0, 0, 29, 29, 2.8, 4.8, 69.6)
    for y in (4.8, 27.2, 52.8, 69.6):
        course("spandrel", 0, 0, 29.6, 29.6, 2.75, y-.42, y+.35, steel())
    for x in (-10, 10):
        for z in (-14.6, 14.6):
            kit.box("curtain_wall_fin", (.32, 64.8, .42), (x, 37.2, z), steel(), .04)
    # The upper floors, cornice, recessed lantern and mast each have their own
    # silhouette in a distant row of offices; the lit lip is only on the fascia.
    windows.storeys(0, 0, 20.3, 21.0, 2.0, 69.95, 79.55, offset=7)
    course("cornice", 0, 0, 22.6, 23.4, 2.15, 79.55, 80.48, charcoal())
    course("light_crown", 0, 0, 22.7, 23.5, 2.15, 80.43, 81.38, cyan())
    course("crown_cap", 0, 0, 23.0, 23.8, 2.2, 81.38, 81.75, steel())
    windows.storeys(0, 0, 14.4, 15.0, 1.65, 81.75, 88.15, offset=9)
    course("lantern_roof", 0, 0, 15.3, 15.9, 1.65, 88.15, 88.68, steel())
    kit.box("plant_room", (8.4, 2.8, 5.6), (0, 90.08, -1.4), charcoal(), .24)
    air_handler(-3.2, 88.68, 3.7, .84)
    kit.cyl("mast_foot", .78, 1.0, (2, 91.98, -1.4), steel(), "y", 8, .04)
    beacon("mast", 2, 92.48, -1.4, 2.65, .53)
    halo("fx_glow_mast", (2, 95.41, -1.4), 3.0, "FF3544")
    beacon("return", -4.9, 88.68, 1.3, 1.5, .43)
    halo("fx_glow_return", (-4.9, 90.46, 1.3), 2.6, "FF3544")
    windows.finish()
