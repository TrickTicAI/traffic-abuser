"""Projected landing warning. The level supplies the road beneath it and
drops the separate container. The release gantry and the reference's square
asphalt patch are outside this asset. The footprint follows the 20 ft cargo.
A projection has no solid hull or top; its only collision is the warn volume.
R1 aligned the footprint and eight-metre circle. R2 darkened the shadow,
widened the main signal and added the first echo. R3 edged the translucent
footprint and separated the rings' intensities. R4 softened the outside falloff
and put a third, dimmer return beneath the footprint.
R5 replaced the translucent red sheet with a black shadow and an emissive
red border. The three radial signals use graduated vermilion intensities.
R6 widened the outline for the oblique roof view, feathered its inner shadow
edge, and removed specular highlights from the projected rings."""
import bmesh
import kit

LENGTH, WIDTH, RADIUS = 6.10, 2.44, 4.0
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 158, 3.1, 1.10
PLAYER_VIEW = (1.1,4.82,7.9)


def ring(name, radii, colors, y):
    segments = 96
    mesh = kit.lathe(name,[(0,r) for r in radii],(0,y,0),colors[0],"y",segments,caps=False)
    for color in colors[1:]:
        mesh.data.materials.append(color)
    for face in mesh.data.polygons:
        face.material_index = face.index // segments
        face.use_smooth = False


def build():
    def ink(name,color,intensity):
        material = kit.mat(name,color,.99,0,intensity)
        material.node_tree.nodes["Principled BSDF"].inputs["Specular IOR Level"].default_value = 0
        return material

    shadow = ink("falling_shadow","21191C",0)
    core = ink("projection_core","FF2012",4.8)
    rim = ink("red_penumbra","B51610",1.1)
    echo = ink("laser_afterglow","BF1A10",1.85)
    rect = kit.box("fx_marker_rect",(LENGTH,.004,WIDTH),(0,.011,0),shadow,0)
    rect.data.materials.append(core)
    rect.data.materials.append(ink("shadow_edge","541713",.23))
    bm = bmesh.new()
    bm.from_mesh(rect.data)
    face = max(bm.faces,key=lambda f: f.normal.z)
    inset = bmesh.ops.inset_individual(bm,faces=[face],thickness=.100,depth=0)
    for border in inset["faces"]:
        border.material_index = 1
    for border in bmesh.ops.inset_individual(bm,faces=[face],thickness=.085,depth=0)["faces"]:
        border.material_index = 2
    bm.to_mesh(rect.data)
    bm.free()
    fade = ink("signal_falloff","9C130F",.73)
    fade.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = .42
    ring("fx_marker_ring",[RADIUS-.28,RADIUS-.21,RADIUS-.16,RADIUS-.073,RADIUS-.043,RADIUS],
         [fade,rim,core,rim,fade],.016)
    ring("fx_marker_echo",[3.30,3.34,3.37],[rim,echo],.014)
    ring("fx_marker_return",[2.64,2.68],[fade],.004)
    kit.volume("warn","warn",(LENGTH,4.8,WIDTH),(0,2.4,0))
