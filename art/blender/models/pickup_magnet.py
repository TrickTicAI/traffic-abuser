"""Flux pickup. A deep U-shaped laminated yoke replaces the flat icon; the
poles lean toward the opening. The opposite face is also finished for roof approaches.

R1: solid red horseshoe, insulated silver poles and amber windows.
R2: segmented enamel around a deep iron yoke, steeper inward pole angle and bolted heel.
R3: close the seams at the pole collars and add lit contacts and recessed coil-window bezels.
R4: heel faceplate and three amber laminations on each outer arm to remain lit in profile.
R5: widen the eye camera for tip clearance and simplify the small stud heads.
R6: forge the cap corners and top faces, thicken the bolted heel bridge, and
give the enamel a soft orange silhouette and a separate orange roof projection.
R7: lift a 64 px brushed-steel swatch from the approved pole face, map it to
the chamfered caps, and soften the doubled neon edge visible at three-quarter angles.
R8: lengthen and taper the steel poles, cant them further inwards, mill a bright
edge around the dark bridge, and seat the amber windows below the collars.
"""

import math
from pathlib import Path

import bpy
import numpy as np

from kit import cyl, looks_only, mat, volume
from props import arc, circuit, fade, mesh, optical_material, plate, sodium_projection

HEIGHT = 0.90
OUTER = 0.413
INNER = 0.178
MID = OUTER-HEIGHT/2
DEPTH = 0.235
EYE_HEIGHT = 0.94
EYE_DISTANCE = 2.32
EYE_YAW = -19
LEAN = 0.232
ARM_CENTER = (INNER+OUTER)/2


def pole_point(side, u, y, z):
    """u measures outwards across an inclined pole face."""
    return (side*(ARM_CENTER+u-LEAN*(y-MID)), y+LEAN*u, z)


def brushed_steel():
    # Rectify just the steel inside the left pole's bevel. Keep its scratches,
    # neutralise the photographed tint and let the scene supply the highlights.
    path = Path(__file__).resolve().parents[2] / "inputs" / "prop-pickups.png"
    ref = bpy.data.images.load(str(path), check_existing=True)
    w,h = ref.size
    source = np.empty(w*h*4, dtype=np.float32)
    ref.pixels.foreach_get(source)
    source = source.reshape(h,w,4)[::-1]
    u,v = np.meshgrid(np.linspace(0,1,64),np.linspace(0,1,64))
    x = (1-v)*(969+52*u) + v*(983+47*u)
    y = (1-v)*(410+11*u) + v*(357+11*u)
    sample = source[np.rint(y).astype(int),np.rint(x).astype(int),:3]
    luma = sample @ [0.2126,0.7152,0.0722]
    value = np.clip(0.72 + 1.75*(luma-np.median(luma)), 0.15, 0.99)
    swatch = bpy.data.images.new("polished_pole_from_prop_pickups",64,64,alpha=False)
    swatch.pixels.foreach_set(np.stack([value*0.99,value*0.985,value,np.ones_like(value)],
                                      axis=-1).astype(np.float32).ravel())
    swatch.pack()
    steel = mat("pole_steel","EAE8E5",0.22,0.77,0.21)
    tex = steel.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = swatch
    shader = steel.node_tree.nodes["Principled BSDF"]
    steel.node_tree.links.new(tex.outputs["Color"],shader.inputs["Base Color"])
    return steel


def steel_cap(side, steel, bevel_steel, top_contact):
    # Cut corners on the cross section as well as around the two ends.
    verts, faces = [], []
    for y, w, d, clip in [(0.231,0.106,0.104,0.024),(0.250,0.121,0.125,0.030),
                          (0.400,0.110,0.115,0.032),(0.430,0.095,0.100,0.022)]:
        cross = [(-w+clip,-d),(w-clip,-d),(w,-d+clip),(w,d-clip),
                 (w-clip,d),(-w+clip,d),(-w,d-clip),(-w,-d+clip)]
        verts.extend(pole_point(side,u,y,v) for u,v in cross)
    for band in range(3):
        for i in range(8):
            a = band*8+i
            b = band*8+(i+1)%8
            faces.append((a,b,b+8,a+8))
    faces += [tuple(range(8)),tuple(range(24,32))]
    cap = mesh("pole_cap",verts,faces,steel)
    cap.data.materials.append(bevel_steel)
    uv = cap.data.uv_layers.new(name="Pole face")
    for i,polygon in enumerate(cap.data.polygons):
        polygon.material_index = int(i<8 or 16<=i<24 or (8<=i<16 and i%2))
        if 8 <= i < 16:
            for loop in polygon.loop_indices:
                vertex = cap.data.loops[loop].vertex_index
                uv.data[loop].uv = (int(vertex%8 == (i+1)%8),int(vertex>=16))
    top = [pole_point(side,u,0.431,v) for u,v in
           [(-0.074,-0.091),(0.074,-0.091),(0.086,-0.078),(0.086,0.078),
            (0.074,0.091),(-0.074,0.091),(-0.086,0.078),(-0.086,-0.078)]]
    return mesh("energized_tip",top,[tuple(range(8))],top_contact)


def flux_rim():
    # Follow both the outside silhouette and the recess of the U. Feather the
    # light outwards; the two sheets sit just behind the solid enamel faces.
    def bend(radius, start, end):
        return [(radius*math.cos(start+(end-start)*j/18),
                 MID+radius*math.sin(start+(end-start)*j/18)) for j in range(19)]

    tip = [pole_point(1,u,y,0)[:2] for u,y in
           [(0.121,0.250),(0.110,0.400),(0.095,0.431),(-0.095,0.431),
            (-0.110,0.400),(-0.121,0.250)]]
    contour = (bend(OUTER,math.pi,math.tau) + tip + bend(INNER,math.tau,math.pi)
               + [(-x,y) for x,y in reversed(tip)])
    pts, opacity, quads = [], [], []
    count = len(contour)
    for z in (-0.090,0.090):
        for band,(width,alpha) in enumerate(((-0.005,0.76),(0.002,0.58),(0.024,0))):
            for i,(x,y) in enumerate(contour):
                ax, ay = contour[i-1]
                bx, by = contour[(i+1)%count]
                before, after = math.hypot(x-ax,y-ay),math.hypot(bx-x,by-y)
                nx = (y-ay)/before+(by-y)/after
                ny = (ax-x)/before+(x-bx)/after
                length = math.hypot(nx,ny)
                pts.append((x+width*nx/length,y+width*ny/length,z))
                inner_edge = 19+len(tip) <= i < 38+len(tip)
                opacity.append(alpha*(0.65 if inner_edge else 1))
                if band:
                    a = len(pts)-1
                    b = a-i+(i+1)%count
                    quads.append((a-count,b-count,b,a))
    halo = optical_material("flux_rim","FF882D",1,1.25)
    halo.node_tree.nodes["Principled BSDF"].inputs["IOR"].default_value = 1.0
    with looks_only():
        fade(mesh("pole_aura",pts,quads,halo),opacity)


def build():
    red = mat("red_enamel","E8493D",0.37,0.27,0.13)
    iron = mat("laminated_iron","3B3435",0.53,0.62)
    face = brushed_steel()
    bright = mat("polished_chamfer","FFF8E8",0.17,0.81,0.39)
    amber = mat("flux_amber","FF9A24",0.28,0.18,1.45)
    arc("lamination",INNER+0.01,OUTER-0.012,math.pi,math.tau,DEPTH-0.014,
        (0,MID,0),iron,steps=14,bevel=0)
    for k in range(5):
        a, b = math.pi*(1+k/5), math.pi*(1+(k+1)/5)
        arc("enamel_segment",INNER,OUTER,a+0.009,b-0.009,DEPTH,
            (0,MID,0),red,steps=4,bevel=0.011)
    shoe = [(-0.202,-0.342),(-0.133,-0.427),(0.133,-0.427),(0.202,-0.342),
            (0.150,-0.248),(-0.150,-0.248)]
    heel = mat("heel_plate","796F68",0.37,0.57,0.10)
    heel_edge = mat("milled_heel_edge","C1B4A2",0.24,0.78,0.16)
    for s in (-1,1):
        plate("protective_shoe",shoe,0.071,s*(DEPTH/2+0.012),iron,0.013)
        faceplate = [(x*0.91,-0.342+(y+0.342)*0.85) for x,y in shoe]
        plate("heel_plate",faceplate,0.030,s*(DEPTH/2+0.052),heel,0.010)
        # Narrow machined rim on the bridge, between the rough iron and its bolts.
        loops = [(x*scale,-0.342+(y+0.342)*scale,s*(DEPTH/2+0.0675))
                 for scale in (0.94,0.88) for x,y in faceplate]
        mesh("milled_heel_rim",loops,[(i,(i+1)%6,6+(i+1)%6,i+6) for i in range(6)],heel_edge)
        for x in (-0.118,0.118):
            cyl("bolt_seat",0.025,0.006,(x,-0.339,s*(DEPTH/2+0.068)),iron,axis="z",verts=8,bevel=0)
            cyl("stud",0.016,0.011,(x,-0.339,s*(DEPTH/2+0.075)),bright,axis="z",verts=6,bevel=0)
    contact = mat("live_contact","FFE1A5",0.24,0.60,0.95)
    pole_lenses = []
    for side in (-1,1):
        def section(name, low, high, material, depth=DEPTH, bevel=0.014):
            coords = [(side*(x-LEAN*(y-MID)), y-(0.022 if x==INNER and y>0 else 0))
                      for x,y in [(INNER,low),(OUTER,low),(OUTER,high),(INNER,high)]]
            return plate(name,coords,depth,0,material,bevel)

        section("arm",MID-0.015,0.228,red)
        section("insulator",0.213,0.254,iron,DEPTH+0.005,0.007)
        pole_lenses.append(steel_cap(side,face,bright,contact))
        for y in (0.052,0.092,0.132):
            rail = [(side*(x-LEAN*(h-MID)),h) for x,h in
                    [(OUTER-0.003,y),(OUTER+0.003,y),(OUTER+0.003,y+0.011),(OUTER-0.003,y+0.011)]]
            pole_lenses.append(plate("flux_lamination",rail,DEPTH*0.62,0,amber,0))
        for s in (-1,1):
            bezel = [(side*x,y) for x,y in [(0.283,0.003),(0.342,0.003),(0.36,0.024),
                     (0.327,0.175),(0.309,0.199),(0.263,0.199),(0.253,0.178)]]
            plate("coil_gasket",bezel,0.012,s*(DEPTH/2+0.002),iron,0)
            slot = [(side*x,y) for x,y in [(0.293,0.023),(0.338,0.023),(0.310,0.179),(0.267,0.179)]]
            pole_lenses.append(plate("flux_window",slot,0.011,s*(DEPTH/2+0.013),amber,0.006))
    circuit("light_tips",pole_lenses)
    flux_rim()
    sodium_projection(0.31,-0.66)
    volume("pickup","pickup",(2*OUTER,HEIGHT,2*OUTER),(0,0,0))
