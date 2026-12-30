"""Toll stop at s 594. Six plain 3.2 m van roofs mark the scale and approach."""
import bpy
import kit
import w1_toll

# On the middle van, 40 m back from the approach fascia at z=+6.
PLAYER_VIEW = (0, 4.82, 46)
PLAYER_EYE = PLAYER_VIEW
PLAYER_LOOK = (0, 3.8, 4)
EYE_YAW = 214
EYE_HEIGHT = 5.82+.20
EYE_DISTANCE = .150
EYE_TARGET = (0, 2.55, 2.3)


def build():
    w1_toll.plaza()
    # Review-only context is outside kit.parts: its meshes appear in the
    # sheet while the wireframe and hull audit stay on the actual asset.
    def prop(label, size, at, material, bevel=0):
        obj = kit.box(label, size, at, material, bevel)
        kit.parts.remove(obj)
        return obj

    asphalt = kit.mat("review_wet_asphalt", "323944", .30, .12)
    paint = kit.mat("review_road_paint", "ABA8A0", .57)
    concrete = kit.mat("review_barrier", "818384", .78)
    box_paint = kit.mat("review_van", "7D8A97", .41, .32)
    for z in range(-42,60,12):
        prop("road_tile",(13.2,.2,12),(0,-.10,z),asphalt)
        for x in (-1.8,1.8):
            if abs(z)>8:
                prop("lane_dash",(.10,.004,3),(x,.002,z),paint)
        for x in (-6.33,6.33):
            if abs(z)>8:
                prop("edge_barrier",(.54,1.1,12),(x,.55,z),concrete,.018)
    prop("stop_line",(11.85,.004,.24),(0,.002,8),paint)
    for x,z in [(-3.6,10.55),(-3.6,17.65),(0,37.80),(0,44.90),(3.6,10.55),(3.6,17.65)]:
        prop("queued_van",(2.5,3.2,5.1),(x,1.6,z),box_paint,.055)
    bpy.context.view_layer.update()
