"""Twenty-foot container across the road. The level drops it from above.
The picture's release gantry is outside this card. The marker is its own asset.
Shortened from the pictured 40 ft load to 6.10 m, landed upright across x for
the level. Its far end is closed. An optic and red corner lamps identify it.
R1 built the fluted shell, corner castings and twin doors. R2 pressed the roof
and blind end, then added locking cams, hinges and handles. R3 mapped wear
from the approved side elevation onto the flutes, toned down roof ribs and
recessed the optic. R4 fitted lifting sockets, striped the jambs, recessed
door hardware and added the corner lamps.
"""
import math
from pathlib import Path

import bpy
import numpy as np
import kit
import hazard_a as h

LENGTH, HEIGHT, WIDTH = 6.10, 2.60, 2.44
X, Z = LENGTH/2, WIDTH/2
EYE_YAW, EYE_DISTANCE = 122, 1.16
PLAYER_VIEW = (2.9,4.82,5.8)


def corrugated_paint():
    """Only the rust-red broadside from the approved lower orthographic view."""
    source = Path(__file__).resolve().parents[2] / "inputs/hz-container-drop.png"
    reference = bpy.data.images.load(str(source))
    width, height = reference.size
    rgba = np.empty(width * height * 4, dtype=np.float32)
    reference.pixels.foreach_get(rgba)
    # Blender pixels start at the bottom. Exclude frame, background and fittings.
    crop = rgba.reshape(height, width, 4)[height-974:height-849, 111:586]
    patch = bpy.data.images.new("approved_oxide_panel", width=crop.shape[1],
                                height=crop.shape[0], alpha=False)
    patch.pixels.foreach_set(np.ascontiguousarray(crop).ravel())
    patch.pack()
    bpy.data.images.remove(reference)
    material = kit.mat("weathered_corten","A75A48",.78,.23)
    tree = material.node_tree
    texture = tree.nodes.new("ShaderNodeTexImage")
    texture.image = patch
    tree.links.new(texture.outputs["Color"], tree.nodes["Principled BSDF"].inputs["Base Color"])
    return material


def build():
    paint = kit.mat("oxide_enamel","9E4635",.62,.31)
    deep = kit.mat("iron_oxide","723629",.72,.35)
    kit.box("shell",(LENGTH-.16,HEIGHT-.12,WIDTH-.14),(0,HEIGHT/2,0),deep,.030)
    kit.hull_box("cargo_body",(LENGTH,HEIGHT,WIDTH),(0,HEIGHT/2,0))
    kit.top("roof",-X+.08,X-.08,-Z+.09,Z-.09,HEIGHT)
    kit.volume("impact","kill",(LENGTH,.22,WIDTH),(0,-.11,0))
    weathered = corrugated_paint()
    for side in (-1,1):
        for n in range(23):
            x=(n-11)*.248
            profile=[(-.115,0),(.115,0),(.068,side*.057),(-.067,side*.057)]
            rib=kit.prism("pressed_flute",profile,HEIGHT-.24,
                          (x,HEIGHT/2,side*(Z-.073)),weathered,"z",.007)
            rib.rotation_euler.x=math.pi/2
            uv = rib.data.uv_layers.new(name="UVMap")
            for loop in rib.data.loops:
                point = rib.data.vertices[loop.vertex_index].co
                uv.data[loop.index].uv = ((n+.5+point.x/.248)/23,
                                          .5+point.y/(HEIGHT-.24))
        for y in (.080,HEIGHT-.08):
            kit.box("side_rail",(LENGTH-.12,.16,.115),(0,y,side*(Z-.06)),paint,.023)
        for end in (-1,1):
            kit.box("corner_post",(.124,HEIGHT-.16,.145),
                    (end*(X-.068),HEIGHT/2,side*(Z-.077)),paint,.021)
            for y in (.075,HEIGHT-.075):
                kit.box("corner_casting",(.195,.15,.17),(end*(X-.098),y,side*(Z-.086)),
                        h.iron(),.022)
    kit.box("roof_sheet",(LENGTH-.22,.07,WIDTH-.18),(0,HEIGHT-.047,0),paint,.015)
    for n in range(-10,11):
        x=n*.266
        kit.prism("roof_swage",[(-.07,0),(.07,0),(.052,.014),(-.052,.014)],
                  WIDTH-.41,(x,HEIGHT-.014,0),kit.mat("pressed_roof","954632",.70,.29),"z",.002)
    for n in range(-3,4):
        kit.box("end_flute", (.048,HEIGHT-.28,.14),(-X+.059,HEIGHT/2,n*.287),
                paint,.017)
    for end in (-1,1):
        for side in (-1,1):
            z = side*(Z-.073)
            for y in (.075,HEIGHT-.075):
                kit.box("lifting_socket",(.087,.058,.006),(end*(X-.1),y,side*(Z-.001)),
                        h.black(),.018)
                kit.box("twistlock_hole",(.097,.004,.063),
                        (end*(X-.10),y+(.074 if y>1 else -.074),z),h.black(),.016)
            for n in range(6):
                y = .19+n*.385
                stripe=[(-.055,y),(.055,y+.09),(.055,y+.255),(-.055,y+.165)]
                kit.prism("jamb_chevron",stripe,.009,(end*(X-.002),0,z),h.yellow(),"x",.003)
        kit.box("light_clearance_"+("l" if end<0 else "r"),(.101,.038,.022),
                (end*(X-.22),HEIGHT-.084,Z-.01),h.hot(),.008)
    for z in (-.57,.57):
        kit.box("door",(.062,HEIGHT-.22,1.11),(X-.080,HEIGHT/2,z),paint,.021)
        for y in (.49,1.31,2.09):
            kit.box("door_press",(.034,.081,1.0),(X-.060,y,z),deep,.012)
        for dz in (-.26,.26):
            kit.cyl("locking_bar",.022,HEIGHT-.31,(X-.040,HEIGHT/2,z+dz),h.rim(),"y",10,.003)
            for y in (.20,.72,1.85,2.40):
                kit.box("rod_guide",(.06,.064,.114),(X-.052,y,z+dz),h.iron(),.008)
            kit.box("latch_handle",(.047,.036,.31),(X-.027,.67,z+dz+.077),h.rim(),.009)
        for y in (.34,1.31,2.26):
            kit.box("door_hinge",(.06,.105,.19),(X-.033,y,z*1.78),h.iron(),.012)
    h.eye(-X+.32,HEIGHT-.27,Z-.073,radius=.057)
