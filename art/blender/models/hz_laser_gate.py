"""Four-lane laser gate from hz-laser-gate.png, shown firing at its rest span.

The pylons stand 16 m apart and the three optics sit at the specified truck
roof heights; the picture has a narrower span and spaces its heads farther
apart vertically. Both approach faces carry a striped warning panel. The
additional service covers ventilate the outward face, which the reference
leaves mostly hidden. Switch the two beam materials together for warning and
firing; bloom and wet-road reflections are supplied by the game.

Review: r1 established the separated piers, three aligned heads and beam
heights. r2 trimmed individual luminous diagonal bars to each panel aperture
and added the pod's yellow collar and striped inboard spine. r3 introduced a
red mantle around the core, hood vents and outboard access covers, and seated
the lower fasteners within tolerance. r4 deepened the red beam, divided
the optical lens into concentric surfaces and added yellow anchor corners.
r5 widened the hot inner filament and moved the eye view closer so the
firing state reads at the full four-lane span.
r6 replaced the hairline mantle with a 0.30 m feathered red sleeve around
each 0.08 m hot core, reddened the warning panels and refit the emitters
with a ruby aperture surrounding a small white-red centre lens.
r7 broadened the red shoulders of the sleeve, brightened the centre line,
and gave the red panel bars raised lens faces and the emitters a wider iris.
r8 increased the sleeve opacity just outside the core to keep its red edge
distinct in the distant pylon and roof views.
r9 bound both sleeve tint and falloff to the primary glTF vertex colour,
so the exported material uses the same gradient as the review render.
"""
import math
import kit
from kit import box, cyl, prism
import hazard_b as h

HALF_SPAN = 8.0
HEIGHT = 6.4
HEADS = [("low",3.7),("mid",4.6),("high",5.5)]
LENS_OFFSET = 1.15
EYE_YAW = -28
EYE_DISTANCE = .91
EYE_HEIGHT = 2.6
PLAYER_VIEW = (2.2,4.82,12.0)


def panel_lenses(name,outline,z,face,slope):
    """Raised diagonal lens bars cropped to the octagonal warning aperture."""
    def trim(poly,limit,sign):
        out = []
        for a,b in zip(poly,poly[1:]+poly[:1]):
            da = (a[1]-slope*a[0]-limit)*sign
            db = (b[1]-slope*b[0]-limit)*sign
            if da>=0:
                out.append(a)
            if (da>=0) != (db>=0):
                t = da/(da-db)
                out.append((a[0]+t*(b[0]-a[0]),a[1]+t*(b[1]-a[1])))
        return out
    x_mid = sum(x for x,y in outline)/len(outline)
    verts,faces,hot_faces = [],[],[]
    for j in range(8):
        bottom = .91 + j*.55 - slope*x_mid
        poly = trim(trim(outline,bottom,1),bottom+.35,-1)
        if len(poly)<3:
            continue
        start = len(verts)
        for dz in (-.014,.014):
            verts.extend((x,y,z+face*dz) for x,y in poly)
        cx = sum(x for x,y in poly)/len(poly)
        cy = sum(y for x,y in poly)/len(poly)
        verts.extend((cx+(x-cx)*.84,cy+(y-cy)*.84,z+face*.024) for x,y in poly)
        count = len(poly)
        faces.append(tuple(range(start,start+count)))
        for ring in (start,start+count):
            for k in range(count):
                a,b = ring+k,ring+(k+1)%count
                faces.append((a,b,b+count,a+count))
        hot_faces.append(len(faces))
        faces.append(tuple(range(start+2*count,start+3*count)))
    panel = h.mesh(name,verts,faces,kit.mat("panel_lens","D60512",.40,.03,2.4))
    panel.data.materials.append(kit.mat("frosted_panel_ruby","FE3431",.45,.02,3.3))
    for i in hot_faces:
        panel.data.polygons[i].material_index = 1


def pylon(sign,side):
    x = sign * HALF_SPAN
    def shape(profile):
        return [(x+sign*u,y) for u,y in profile]

    with kit.moving(f"pylon_{side}",(x,0,0),"translate",(1,0,0),
                    note="Set the pylon centre along X and resize beams between lens faces."):
        # u points outboard. The sloping back and overhanging hood distinguish
        # the optic face from the service side even in silhouette.
        h.casting("foot_"+side,shape([(-1.13,0),(1.24,0),(1.04,.42),(-.98,.42)]),
                  2.01,h.iron(),bevel=.044)
        h.casting("step_"+side,shape([(-.92,.40),(.97,.40),(.78,.89),(-.74,.89)]),
                  1.68,h.recess())
        h.casting("column_"+side,shape([(-.52,.78),(.70,.78),(.55,4.82),
                  (.31,6.08),(-.52,6.08)]),1.22,h.iron(),bevel=.067)
        hood = [(-.74,5.96),(.53,5.84),(.49,6.09),(.24,HEIGHT),
                (-.54,HEIGHT),(-.74,6.26)]
        h.casting("hood_"+side,shape(hood),1.34,h.yellow(),bevel=.04)
        # Sloping service wall on the outboard side, visible in profile.
        for j,(bottom,top) in enumerate([(.95,2.16),(2.24,3.60),(3.68,4.82)]):
            def back_x(y):
                return x+sign*(.70+(y-.78)*(.55-.70)/(4.82-.78))
            outline = [(-.44,bottom),(.40,bottom),(.48,bottom+.11),
                       (.48,top-.14),(.36,top),(-.44,top)]
            vs = [(back_x(y)+sign*d,y,z) for d in (0,.046) for z,y in outline]
            count = len(outline)
            fs = [tuple(range(count)),tuple(range(count,2*count))]
            for k in range(count):
                n = (k+1)%count
                fs.append((k,n,n+count,k+count))
            h.mesh("cast_access_cover",vs,fs,h.edge() if j==0 else h.iron())
            for k in range(4):
                y = bottom+.22+k*.17
                box("air_slot",(.024,.044,.58),(back_x(y)+sign*.052,y,0),h.recess(),.008)
        for face,suffix in [(1,"approach"),(-1,"exit")]:
            z = face*.62
            panel = [(-.27,1.29),(.40,1.29),(.51,1.50),(.39,4.89),(.20,5.12),
                     (-.26,5.12),(-.38,4.94),(-.38,1.49)]
            prism("panel_bezel",shape(panel),.10,(0,0,z),h.recess(),axis="z",bevel=.025)
            panel_xy = shape([(u*.80,3.2+(y-3.2)*.96) for u,y in panel])
            prism("lamp_bed",panel_xy,.034,(0,0,face*.679),
                  kit.mat("smoked_red_glass","74281D",.32,.12),axis="z",bevel=.012)
            panel_lenses(f"light_panel_{side}_{suffix}",panel_xy,face*.704,face,sign*.88)
            crown = [(-.66,6.03),(-.55,6.34),(.17,6.34),(.43,6.09),
                     (.42,5.99),(-.23,5.94)]
            prism("crown_casting",shape(crown),.065,(0,0,face*.673),h.yellow(),axis="z",bevel=.022)
            for k in range(3):
                box("hood_louvre",(.19,.035,.025),(x+sign*(.10+k*.045),6.19-k*.066,face*.716),
                    h.recess(),.006)
            # Split the plinth into a yellow service casting and a dark foot.
            prism("service_cover",shape([(-.07,.78),(.66,.78),(.62,1.20),(.48,1.38),
                  (.02,1.38),(-.07,1.26)]),.17,(0,0,face*.64),h.yellow(),axis="z",bevel=.025)
            for u in (.06,.47):
                h.bolt(x+sign*u,1.07,face*.731,.039)
            box("terminal_spine",(.16,4.70,.095),(x-sign*.445,3.49,face*.635),h.recess(),.025)
            for j in range(8):
                cv = 1.64+j*.53
                prism("spine_chevron",[(x+sign*u,cv+dy) for u,dy in
                      [(-.515,-.17),(-.38,-.06),(-.38,.17),(-.515,.06)]],
                      .014,(0,0,face*.687),h.yellow(),axis="z",bevel=0)
            for u in (-.85,.89):
                end = [(u-.12,.06),(u+.12,.06),(u+.12,.30),(u+.06,.36),(u-.08,.36)]
                prism("anchor_guard",shape(end),.037,(0,0,face*1.009),h.yellow(),axis="z",bevel=.01)
            h.stripes(1.48,.25,(x+sign*.035,.19,face*1.008),.48)
            h.eye("light_sensor" if side=="l" and face==1 else f"light_sensor_{side}_{suffix}",
                  x-sign*.28,6.15,face*.69,face,.086)
        for level,y in HEADS:
            pod_x = x-sign*.77
            radius = .35
            length = .69
            cyl("pod",radius,length,(pod_x,y,0),h.iron(),"x",12,.037)
            profile = [(radius*math.cos(math.tau*i/12),y+radius*math.sin(math.tau*i/12)) for i in range(12)]
            kit.hull_prism(f"pod_{side}_{level}",profile,length,pod_x,"x")
            # A yellow cast shoulder surrounds each optical cartridge.
            cyl("pod_collar",.36,.16,(x-sign*.89,y,0),h.yellow(),"x",12,.013)
            cyl("retaining_ring",.29,.105,(x-sign*(LENS_OFFSET-.075),y,0),
                h.recess(),"x",16,.018)
            optical_face(f"light_emitter_{side}_{level}", x-sign*LENS_OFFSET, y, -sign)


def optical_face(name,x,y,direction):
    # Tangent annuli create a raised red rim, a dark separator and a hot
    # centre lens. All belong to the same switchable emitter.
    rings = [(-.059,.226),(-.018,.245),(-.010,.198),(-.030,.168),
             (-.022,.151),(-.012,.127),(0,.103)]
    count = 12
    verts = [(x+direction*d,y+r*math.cos(math.tau*i/count),r*math.sin(math.tau*i/count))
             for d,r in rings for i in range(count)]
    faces = [tuple(reversed(range(count)))]
    indices = [1]
    for j,material in enumerate((1,0,0,1,0,0)):
        for k in range(count):
            a,b = j*count+k,j*count+(k+1)%count
            faces.append((a,b,b+count,a+count))
            indices.append(material)
    faces.append(tuple(range((len(rings)-1)*count,len(verts))))
    indices.append(2)
    obj = h.mesh(name,verts,faces,h.red())
    obj.data.materials.append(h.recess())
    obj.data.materials.append(kit.mat("hot_optic","FF7885",.25,.02,4.1))
    for poly,index in zip(obj.data.polygons,indices):
        poly.material_index = index


def laser(level,length,y):
    # Two crossed planes fade outward around a solid 8 cm core. Vertex alpha
    # supplies the falloff in both the Blender sheet and the portable glTF.
    verts,faces = [],[]
    sides = 12
    for x in (-length/2,length/2):
        for k in range(sides):
            a = math.tau*k/sides
            verts.append((x,.04*math.cos(a),.04*math.sin(a)))
    for k in range(sides):
        j = (k+1)%sides
        faces.append((k,j,sides+j,sides+k))
    faces.extend([tuple(range(sides)),tuple(range(sides,2*sides))])
    core_faces = len(faces)
    colors = [(1,1,1,1)]*len(verts)
    halo = kit.mat("laser_mantle","FF0314",.62,0,3.6)
    halo_color = (1.,(3/255)**2.2,(20/255)**2.2)
    falloff = [(-.15,0),(-.12,.20),(-.09,.68),(-.055,.95),(0,.98),
               (.055,.95),(.09,.68),(.12,.20),(.15,0)]
    for vertical in (True,False):
        start = len(verts)
        for radius,alpha in falloff:
            for x in (-length/2,length/2):
                verts.append((x,radius,0) if vertical else (x,0,radius))
                colors.append((*halo_color,alpha))
        for k in range(start,len(verts)-2,2):
            faces.append((k,k+1,k+3,k+2))
    obj = h.mesh(f"beam_{level}",verts,faces,kit.mat("laser_filament","FF605D",.34,0,4.3))
    obj.location = kit.g(0,y,0)
    attr = obj.data.color_attributes.new(name="Glow",type="FLOAT_COLOR",domain="POINT")
    for vertex,color in zip(attr.data,colors):
        vertex.color = color
    if not halo.node_tree.nodes.get("Glow mask"):
        mask = halo.node_tree.nodes.new("ShaderNodeVertexColor")
        mask.name = "Glow mask"
        mask.layer_name = attr.name
        surface = halo.node_tree.nodes["Principled BSDF"]
        halo.node_tree.links.new(mask.outputs["Color"],surface.inputs["Base Color"])
        halo.node_tree.links.new(mask.outputs["Alpha"],surface.inputs["Alpha"])
    halo.surface_render_method = "BLENDED"
    obj.data.materials.append(halo)
    for poly in list(obj.data.polygons)[core_faces:]:
        poly.material_index = 1


def build():
    kit.hull_info(0,(0,0,0))
    pylon(-1,"l")
    pylon(1,"r")
    length = 2*(HALF_SPAN-LENS_OFFSET)
    for level,y in HEADS:
        laser(level,length,y)
        kit.volume(f"beam_{level}_kill","kill",(length,.08,.08),(0,y,0))
