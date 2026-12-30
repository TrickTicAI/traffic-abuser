"""Weathered cast concrete, tension steel and Dispatch's retrofit nose, in Godot metres."""
import math
import random
from contextlib import contextmanager

import bmesh
import bpy
from mathutils import Matrix

import kit

PALETTE = {
    "rock_red": ((.62, .25, .16), .9), "rock_rust": ((.45, .17, .11), .9),
    "rock_ochre": ((.76, .47, .24), .9), "rock_cream": ((.86, .72, .55), .85),
    "sand": ((.80, .52, .30), 1.), "concrete_old": ((.66, .62, .56), .85),
    "concrete_stain": ((.45, .42, .39), .9), "asphalt_old": ((.42, .41, .42), .9),
    "paint_faded": ((.82, .78, .70), .8), "steel_galv": ((.60, .61, .62), .45),
    "steel_rust": ((.48, .24, .13), .8), "dispatch_charcoal": ((.10, .11, .13), .5),
    "dispatch_yellow": ((.95, .70, .08), .5),
}


def mat(key):
    color, rough = PALETTE[key]
    return kit.mat(key, color, rough, .58 if key == "steel_galv" else .10 if key == "steel_rust" else 0)


def mesh(name, verts, faces, material, bevel=0):
    data = bpy.data.meshes.new(name)
    data.from_pydata([kit.g(*v) for v in verts], [], faces)
    bm = bmesh.new()
    bm.from_mesh(data)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(data)
    bm.free()
    return kit._obj(name, data, material, bevel)


def plate(name, polygon, y, material):
    # Clockwise viewed down onto x/z gives an upward-facing marking.
    verts = [(x, y, z) for x, z in polygon]
    area = sum(x * polygon[(i + 1) % len(polygon)][1] - z * polygon[(i + 1) % len(polygon)][0]
               for i, (x, z) in enumerate(polygon))
    if area > 0:
        verts.reverse()
    return mesh(name, verts, [tuple(range(len(verts)))], material)


def batch(name, parts):
    """Keep disconnected reflectors or effect faces switchable as a single mesh."""
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    for part in parts[1:]:
        kit.parts.remove(part)
    parts[0].name = name
    return parts[0]


def bar(name, a, b, radius, material, sides=7):
    start, end = kit.g(*a), kit.g(*b)
    rod = kit.cyl(name, radius, (end-start).length, (0, 0, 0), material,
                  axis="y", verts=sides, bevel=0, smooth=False)
    rod.location = (start+end)*.5
    rod.rotation_euler = (end-start).to_track_quat("Z", "Y").to_euler()
    return rod


def cast_box(name, size, center, material, bevel=.025):
    kit.hull_box(name, size, center)
    return kit.box(name, size, center, mat(material), bevel)


@contextmanager
def placed(x=0, y=0, z=0, pitch=0, yaw=0):
    """Transform only the newly built meshes, for scenery or review witnesses."""
    start = len(kit.parts)
    yield
    trans = (Matrix.Translation(kit.g(x,y,z)) @ Matrix.Rotation(math.radians(yaw),4,"Z")
             @ Matrix.Rotation(math.radians(pitch),4,"X"))
    for obj in kit.parts[start:]:
        obj.matrix_world = trans @ Matrix.LocRotScale(obj.location, obj.rotation_euler, obj.scale)


def lip():
    yellow, black = mat("dispatch_yellow"), mat("dispatch_charcoal")
    section = [(.30,-.036),(.28,-.004),(-.048,-.004),(-.084,-.045),
               (-.084,-.23),(-.036,-.295),(.062,-.295),(.062,-.093),(.30,-.08)]
    kit.prism("brake_folded_nose", section, 3.6, (0,0,0), black, "x", .005)
    for k in range(6):
        x = -1.76 + k*.58
        plate("enamel_on_tread", [(x,.271),(x+.23,.271),(x+.42,-.042),(x+.19,-.042)],
              -.0009, yellow)
        kit.prism("return_of_stripe", [(x+.19,-.043),(x+.42,-.043),(x+.49,-.215),(x+.26,-.215)],
                  .009,(0,0,-.085),yellow,"z",.002)
    for x in (-1.53,-.51,.51,1.53):
        kit.cyl("bolster_socket",.079,.004,(x,-.003,.173),black,"y",10,0,False)
        kit.cyl("flush_hex",.054,.006,(x,-.003,.173),mat("steel_galv"),"y",6,0,False)
        kit.box("socket_drive",(.032,.001,.009),(x,-.0005,.173),black,0)
    for x in (-1.78,1.78):
        kit.box("end_jaw",(.034,.192,.02),(x,-.130,-.080),mat("steel_galv"),.004)
    reflector = kit.mat("reflective_amber",(1,.62,.10),.32,.12,.25)
    inserts = [kit.box("nose_optic",(3.49,.035,.013),(0,-.245,-.078),reflector,.004)]
    for x in (-1.27,-.42,.42,1.27):
        inserts.append(plate("tread_optic",[(x-.32,.035),(x+.32,.035),(x+.32,.066),(x-.32,.066)],
                             0,reflector))
    batch("light_edge",inserts)
    kit.no_collision("Steel nosing mounted on the level's collision wedge.")


def markings():
    pigment = kit.mat("kicker_amber",(1,.62,.10),.80,0,.15)
    pieces = []
    # Each tyre polishes a narrow gap in the screed. All islands are one circuit.
    for idx,z in enumerate((1,4.45,7.9)):
        for sign in (-1,1):
            for a,b in ((0,.79+idx*.025),(.90+idx*.016,1.52)):
                def stroke(x):
                    return z+1.32*x/1.52
                # Small bites along the trailing edge and tip leave actual asphalt showing.
                mid = a+(b-a)*.46
                outline = [(sign*a,stroke(a)),(sign*b,stroke(b)),
                           (sign*b,stroke(b)+.78),(sign*(b-.055),stroke(b-.055)+.78),
                           (sign*(mid+.13),stroke(mid+.13)+.78),(sign*mid,stroke(mid)+.70),
                           (sign*(mid-.035),stroke(mid-.035)+.78),(sign*a,stroke(a)+.78)]
                pieces.append(plate("pigment",outline,.008,pigment))
    batch("light_chevron",pieces)
    kit.no_collision("Paint follows the ramp's driving surface.")


def spall(name, ring, bottom, material):
    """Faceted break with independently sheared top and lower perimeter rings."""
    n = len(ring)
    faces = [tuple(reversed(range(n))),tuple(range(n,2*n))]
    for i in range(n):
        j = (i+1)%n
        faces.extend([(i,j,n+i),(j,n+j,n+i)])
    return mesh(name, ring+bottom, faces, material, .014)


def rod_tail(x,y,z,reach,drop,side,radius=.041):
    rust = mat("steel_rust")
    a = (x,y,z)
    b = (x+side*.22,y+.055,z-reach*.38)
    c = (x+side*.56,y-drop*.30,z-reach*.74)
    d = (x+side,y-drop,z-reach)
    for start, end in zip((a,b,c),(b,c,d)):
        bar("snapped_reinforcement",start,end,radius,rust)


def aggregate(obj,rng,count):
    """Stone inclusions sit in the actual fracture planes, including their slope."""
    for i in range(count):
        face = obj.data.polygons[i%4]
        normal = face.normal
        a,b,c = [obj.data.vertices[j].co for j in face.vertices[:3]]
        u, v = rng.uniform(.13,.57),rng.uniform(.13,.28)
        center = a*(1-u-v)+b*u+c*v+normal*.002
        s = rng.uniform(.04,.15)
        edge1,edge2=(b-a)*s,(c-a)*s
        points=[center-edge1,center+.46*edge1-edge2,center+edge1,center+.7*edge2]
        stone=mat("paint_faded" if i%4==0 else "concrete_stain")
        mesh("embedded_gravel",[(q.x,q.z,-q.y) for q in points],[(0,1,2,3)],stone)


def gap_face():
    rng = random.Random(183)
    xs = [-1.8,-1.23,-.58,.12,.93,1.8]
    depths = [-1.45,-1.86,-1.52,-2.18,-1.66,-1.48]
    breaks = [.03,-.14,.14,-.08,-.21,.03]
    for i,(a,b) in enumerate(zip(xs,xs[1:])):
        za,zb = breaks[i:i+2]
        # Offset the fracture knees rather than making a curtain of vertical cuts.
        midx = (a+b)/2+rng.uniform(-.11,.11)
        verts = [(a,-.30,za),(b,-.30,zb),(b,depths[i+1],zb+.12),
                 (a,depths[i],za+.17),(midx,rng.uniform(-1.32,-.70),min(za,zb)-.19),
                 (a,-.30,.60),(b,-.30,.60),(b,depths[i+1],.60),(a,depths[i],.60)]
        cast = mesh("aggregate_scarp",verts,[(0,1,4),(1,2,4),(2,3,4),(3,0,4),
                    (0,5,6,1),(1,6,7,2),(2,7,8,3),(3,8,5,0),(5,8,7,6)],mat("concrete_old"))
        cast.data.materials.append(mat("concrete_stain"))
        for face in cast.data.polygons[:4]:
            face.material_index = int((face.index+i)%4==2)
        aggregate(cast,rng,9)
        spall("weather_lamination",[(a,-.30,.55),(b,-.30,.55),(b,-.30,zb-.10),(a,-.30,za-.10)],
              [(a,-.46,.55),(b,-.51,.55),(b,-.52,zb-.10),(a,-.42,za-.08)],mat("concrete_stain"))
        rod_tail((a+b)/2,-.56, (za+zb)/2+.12,rng.uniform(.69,1.08),
                 rng.uniform(.24,.9),rng.uniform(-.14,.14))
    rod_tail(-1.36,-1.10,-.05,.53,.88,.26,.034)
    rod_tail(.96,-.82,.08,1.09,.12,-.23,.037)
    rod_tail(.23,-1.77,.11,.47,1.08,.19,.055)
    spall("suspended_tooth",[(-.14,-2.46,-.20),(.56,-2.46,-.10),(.50,-2.37,-.53),(-.18,-2.42,-.60)],
          [(-.08,-2.83,-.14),(.42,-2.78,-.10),(.42,-3,-.38),(-.03,-2.90,-.44)],mat("concrete_old"))
    kit.no_collision("Sheared concrete and exposed reinforcement are below the lip inside the road gap.")


def van(x,y,z):
    kit.box("van_scale_box",(2.5,3.2,5.1),(x,y+1.6,z),kit.mat("review_van","6C7D8D",.6),.075)


def gap_context(face=False):
    # The wedge surface ends just behind the nosing. Do not bury its top flange.
    kit.box("road_witness",(8.8,.45,12),(-2.6,-.265,6.28),mat("asphalt_old"),.015)
    van(-5.5,-.04,8.72)


def mark_context():
    kit.box("ramp_strip",(8.1,.35,13),(-1.5,-.182,5.5),mat("asphalt_old"),.018)
    van(-3.8,0,2.5)


def road_paint(half, length, lanes, start=0, y=.006, dash_pitch=12, first_dash=0):
    paint = mat("paint_faded")
    for side in (-1,1):
        x = side*(half-.32)
        plate("shoulder_paint", [(x-.08,start),(x+.08,start),(x+.08,start-length),(x-.08,start-length)], y, paint)
    for lane in range(1,lanes):
        x = (lane-lanes/2)*3.6
        for i in range(first_dash,length,dash_pitch):
            z = start-i
            end = max(start-length,z-4)
            plate("lane_dash",[(x-.08,z),(x+.08,z),(x+.08,end),(x-.08,end)],y,paint)


def w_beam(side, stations, name="corrugated_rail"):
    """Five folds run along the traffic face. Station = (z, absolute x, top y)."""
    profile = [(0,-.03),(-.045,-.09),(.037,-.17),(-.052,-.27),(0,-.35)]
    verts = []
    for z,x,y in stations:
        verts.extend([(side*(x+dx),y+dy,z) for dx,dy in profile])
    faces = []
    for i in range(len(stations)-1):
        for k in range(4):
            a = i*5+k
            faces.append((a,a+1,a+6,a+5))
    return mesh(name,verts,faces,mat("steel_galv"))


def strap(name,a,b,width,depth,material):
    """Flat-web angle seen edge-on along Godot z. Points are in one x/y plane."""
    ax,ay,az = a
    bx,by,bz = b
    length = math.hypot(bx-ax,by-ay)
    dx,dy = -(by-ay)/length*width/2, (bx-ax)/length*width/2
    return kit.prism(name,[(ax+dx,ay+dy),(bx+dx,by+dy),(bx-dx,by-dy),(ax-dx,ay-dy)],
                     depth,(0,0,(az+bz)/2),material,"z",.008)


def fissure(name,points,width,material):
    verts = []
    for i,(x,y,z) in enumerate(points):
        w = width * (.24 if i in (0,len(points)-1) else (1.15 if i%2 else .8))
        verts.extend([(x,y,z-w),(x,y,z+w)])
    return mesh(name,verts,[(k,k+1,k+3,k+2) for k in range(0,len(verts)-2,2)],material)


def trestle():
    rust,galv = mat("steel_rust"),mat("steel_galv")
    cast_box("running_deck",(12.6,.45,40),(0,-.225,-20),"asphalt_old")
    kit.top("road",-6.3,6.3,-40,0,0)
    road_paint(6.3,40,3,dash_pitch=10,first_dash=3)
    for side in (-1,1):
        x = side*5.89
        cast_box("side_plate_girder",( .38,1.73,40),(x,-1.315,-20),"steel_rust")
        for y in (-.55,-2.10):
            cast_box("rolled_flange",(.70,.20,40),(x,y,-20),"steel_galv")
        cast_box("kerb",(.50,.25,40),(side*6.55,.125,-20),"concrete_old")
        for z in range(-39,0,2):
            kit.box("stanchion",(.14,.73,.12),(side*6.53,.585,z),galv,.015)
            kit.hull_box("stanchion",(.14,.73,.12),(side*6.53,.585,z))
        rail_x = 6.46
        w_beam(side,[(z,rail_x+(.054 if z%10==-0 and z not in (-40,0) else 0),1.03)
                     for z in range(0,-41,-2)])
        kit.hull_box("w_rail",(.115,.32,40),(side*rail_x,.84,-20))
        for z in range(-38,0,4):
            kit.box("web_stiffener",(.15,1.45,.13),(x+side*.228,-1.32,z),galv,.008)
        # Long knee braces under each end carry the floor beam loads into the bent.
        with kit.looks_only():
            for end, direction in ((-.32,-1),(-39.68,1)):
                profile=[(end,-11.5),(end,-10.45),(end+direction*8.1,-1.90),
                         (end+direction*9.25,-1.90)]
                kit.prism("knee_brace",profile,.22,(x,0,0),galv,"x",.022)
                for y, station, spread in ((-9.8,end+direction*.45,.85),(-2.65,end+direction*7.8,1.05)):
                    plate_pts=[(station-direction*.72,y-.64),(station+direction*spread,y+.30),
                               (station+direction*spread,y+.70),(station-direction*.72,y+.70)]
                    kit.prism("gusset",plate_pts,.11,(x+side*.12,0,0),rust,"x",.018)
        for z in (-36,-28,-20,-12,-4):
            kit.box("splice_plate",(.095,1.48,.68),(x+side*.23,-1.32,z),rust,.018)
            for y in (-.81,-1.78):
                for dz in (-.21,.21):
                    kit.cyl("hot_rivet",.069,.035,(x+side*.29,y,z+dz),galv,"x",8,0)
    for z in (-.45,-10,-20,-30,-39.55):
        cast_box("floor_beam",(11.50,.72,.36),(0,-.81,z),"steel_rust")
    for z in (-.32,-39.68):
        for side in (-1,1):
            x = side*5.89
            cast_box("half_bent_post",(.72,37.8,.60),(x,-21.10,z),"steel_rust",.05)
        with kit.looks_only():
            for y in (-2.2,-11.6,-21.0,-30.4):
                for side in (-1,1):
                    end_x = side*5.89
                    kit.prism("fishplate",[(end_x-.40,y-.9),(end_x+.38,y-.66),
                                           (end_x+.38,y-.1),(end_x-.40,y-.1)],.15,(0,0,z-.20),rust,"z",.018)
                    strap("crossed_flat",(-side*5.89,y,z-.094),(side*5.89,y-9.4,z-.094),
                          .36,.18,galv if y in (-2.2,-21.0) else rust)
                kit.prism("lattice_joint",[(-.53,y-4.7),(-.21,y-5.18),(.38,y-5.06),
                                            (.56,y-4.69),(.09,y-4.32)],.16,(0,0,z+.01),rust,"z",.014)
                kit.box("sway_tie",(11.85,.34,.2),(0,y-.20,z+.10),rust,.01)
    dark = kit.mat("split_shadow","312A28",.98)
    crack = [fissure("split",[(x,.019,z) for x,z in
                  [(-6.3,-17),(-4.1,-18.0),(-2.8,-17.56),(-1.7,-18.5),
                   (.1,-18.37),(1.9,-19.62),(3.65,-19.1),(6.3,-20.45)]],.105,dark)]
    for side in (-1,1):
        x,z=side*6.306,-17 if side<0 else -20.45
        crack.append(mesh("fascia_split",[(x,-.015,z),(x,-.015,z+.16),(x,-.45,z+.55),(x,-.45,z+.18)],
                          [(0,1,2,3)],dark))
        x=side*6.088
        crack.append(mesh("web_tear",[(x,-.59,z+.18),(x,-.59,z+.51),(x,-1.00,z+.74),
                                     (x,-1.29,z+.48),(x,-2.03,z+.82),(x,-1.31,z+.24)],
                          [(0,1,2,3,4,5)],dark))
        crack.append(fissure("crack_branch",[(side*1.9,.018,z+.16),(side*2.91,.018,z+.47),
                                            (side*3.42,.018,z+1.17),(side*4.48,.018,z+1.32)],.045,dark))
        x = side*6.14
        for (y0,z0),(y1,z1) in zip([(-.58,z),(-1.07,z+.55)],[(-1.07,z+.55),(-2.13,z+.24)]):
            crack.append(bar("kinked_stiffener",(x,y0,z0),(x,y1,z1),.12,rust,4))
    batch("fx_crack",crack)
    dust = kit.mat("silt_in_air",(.80,.60,.41),1.)
    dust.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value=.42
    dust.surface_render_method = "DITHERED"
    cards=[]
    for z in (-.52,-39.48):
        for side in (-1,1):
            x=side*5.12
            cards.append(mesh("dust_fan",[(x-1.38,-.5,z),(x-.82,-2.4,z-.02),
                                          (x-.38,-3.17,z),(x+.41,-3.47,z+.05),
                                          (x+1.32,-1.82,z),(x+1.56,-.5,z)],
                              [(0,1,2,3,4,5)],dust))
    batch("fx_dust",cards)


def trestle_context():
    van(3.6,0,-9)
    for name in ("fx_crack","fx_dust"):
        bpy.data.objects[name].hide_render = True


def ledge():
    cast_box("slab",(8,.67,70),(0,-.465,-35),"concrete_old",.045)
    cast_box("surfacing",(8,.13,70),(0,-.065,-35),"asphalt_old",.026)
    kit.top("deck",-4,4,-70,0,0)
    road_paint(4,70,2)
    for index in range(7):
        z = -5-index*10
        for width,y,height,depth,stone in [(7.2,-1.35,1.10,2.85,"rock_ochre"),
                                             (5.3,-2.36,.92,2.59,"rock_cream"),
                                             (4.15,-3.55,1.46,2.42,"rock_red"),
                                             (2.78,-5.14,1.72,2.16,"rock_rust")]:
            offset = (.2 if index%2 else 0)
            cast_box("sandstone_corbel",(width+(.42 if index%3 else -.18),height,depth+(.35 if index%2 else -.19)),(5.2-width/2+offset,y,z+(.14 if index%2 else 0)),
                     stone,.10)
    rng=random.Random(116)
    for side in (-1,1):
        for z in (-6,-16,-26,-36,-46,-56,-66):
            x=side*4.007
            mesh("drain_wash",[(x,-.14,z-.31),(x,-.14,z+.36),(x,-.71,z+.27),
                               (x,-.48,z+.06),(x,-.65,z-.08)],[(0,1,2,3,4)],mat("concrete_stain"))
    for i in range(12):
        x=-4+i*2/3
        front = rng.uniform(.026,.11)
        spall("sheared_nose",[(x,-.145,.015),(x+.64,-.145,.015),(x+.6,-.16,-.16),(x,-.20,-.16)],
              [(x,-.62,front),(x+.64,-.73,front*.6),(x+.58,-.73,-.12),(x+.05,-.58,-.12)],mat("concrete_stain" if i%3==1 else "concrete_old"))
    for z in (-5,-18,-32,-44,-61):
        points = [(x,.013,z+rng.uniform(-.65,.65)) for x in (-4,-3.3,-2.82,-2.35,-1.46,-.95)]
        fissure("slab_fissure",points,.027,mat("concrete_stain"))
    for z in (-13,-37,-53):
        path=[(-3.98,.012,z+.4),(-2.7,.012,z+.77),(-1.4,.012,z+.61),
              (-.2,.012,z+.98),(1.3,.012,z+.40),(2,.012,z+.46),(3.96,.012,z-.63)]
        fissure("expansion_fault",path,.035,mat("concrete_stain"))
    for z in (-2.8,-24.4,-48.5,-66.2):
        # Dust fingers feather out towards the running lane.
        plate("sand_finger",[(3.98,z),(3.98,z-2.65),(3.12,z-2.12),(2.75,z-1.32),(3.46,z-1.6)],
              .019,mat("sand"))
    for z in (-8,-26,-43,-60):
        plate("blown_sand",[(3.99,z),(3.99,z-5.6),(3.66,z-4.6),(3.38,z-2.7),(3.74,z-.8)],
              .018,mat("sand"))
    with kit.looks_only():
        for i in range(10):
            x=-3.65+i*.78
            with placed(x,-.28,0,yaw=180):
                rod_tail(0,0,.08,rng.uniform(.52,.94),rng.uniform(.12,.48),rng.uniform(-.1,.1),.035)


def ledge_context():
    van(-8.5,8,21)
    kit.box("approach_witness",(4.2,.40,8),(-8.5,7.80,21),mat("asphalt_old"),.015)


def deck_section(name, left, right, near, far, top, bottom, rng, collision):
    """One shard of slab, with a nearly flush box hull and a chipped leading arris."""
    def ring(y,jitter):
        return [(left,y,near+rng.uniform(-jitter,jitter)),
                (right,y,near+rng.uniform(-jitter,jitter)),(right,y,far),(left,y,far)]
    solid=spall(name,ring(top,.055),ring(bottom,.10),mat("concrete_old"))
    solid.data.materials.append(mat("concrete_stain"))
    solid.data.polygons[2 if rng.random()<.52 else 3].material_index=1
    if collision:
        kit.hull_box(name,(right-left,top-bottom,far-near),
                     ((left+right)/2,(top+bottom)/2,(near+far)/2))
    return solid


def torn_edge(half, side, collision=True):
    """A W-beam survives on its last rooted post then peels out into the void."""
    galv,rust = mat("steel_galv"),mat("steel_rust")
    x=side*(half-.20)
    kerb_start=1.32 if side==1 else .76
    size=(.46,.30,12-kerb_start)
    ctr=(x,.085,(12+kerb_start)/2)
    kit.box("broken_parapet_sill",size,ctr,mat("concrete_old"),.06)
    if collision:
        kit.hull_box("kerb",size,ctr)
    for z in (2,4,6,8,10,11.85):
        size=(.14,.75,.14)
        ctr=(x,.57,z)
        kit.box("galvanised_channel",size,ctr,galv,.016)
        if collision:
            kit.hull_box("rail_post",size,ctr)
    st=[(12,half-.21,1.03),(7,half-.21,1.03),(5,half-.16,.99),
        (3.4,half-.2,1.02),(1.5,half-.17,.99)]
    w_beam(side,st)
    if collision:
        kit.hull_box("fixed_rail",(.10,.36,10.5),(x,.82,6.75))
    # Sheet-metal is thin. Separate ribbon segments keep each curl tangent to the last.
    with kit.looks_only():
        path=([(1.5,half-.17,.99),(.6,half-.08,1.12),(-.15,half+.06,1.12),
               (-.70,half+.18,.91),(-1.25,half+.32,.63)] if side>0 else
              [(1.5,half-.17,.99),(.52,half-.08,.89),(-.10,half+.07,.69),
               (-.65,half+.19,.34),(-.93,half+.31,-.02)])
        for a,b in zip(path,path[1:]):
            w_beam(side,[a,b],"peeled_ribbon")
        for z in (2,5.8,9.7):
            kit.box("rusted_splice",(.022,.17,.46),(side*(half-.267),.80,z),rust,.01)


def broken_pier(half,lanes):
    z=7.0
    cap_width=2*half-.40
    cast_box("bent_cap",(cap_width,1.00,1.70),(0,-1.81,z),"concrete_old",.08)
    shafts=[-half+1.25,half-1.25]
    if lanes==3:
        shafts.insert(1,0.)
    for x in shafts:
        cast_box("shaft",(1.15,8.65,1.36),(x,-6.635,z),"concrete_old",.085)
        cast_box("impost",(1.48,.42,1.52),(x,-4.61,z),"concrete_stain",.048)
    # Diminishing haunches form the soffit of each arch. The box slices are
    # narrow enough to follow the curved profile without sealing the opening.
    for l,r in zip(shafts,shafts[1:]):
        radius=(r-l-1.08)/2
        for side,base in ((1,l+.54),(-1,r-.54)):
            n=6
            for i in range(n):
                t0,t1=i/n,(i+1)/n
                x0,x1=base+side*t0*radius,base+side*t1*radius
                def soffit(t):
                    return -4.39+1.99*math.sqrt(1-(1-t)**2)
                y0,y1=soffit(t0),soffit(t1)
                profile=[(x0,-2.27),(x1,-2.27),(x1,y1),(x0,y0)]
                kit.prism("arch_haunch",profile,1.38,(0,0,z),mat("concrete_old"),"z",.008)
                # Match the two sides of a sloping arch with short sub-boxes.
                for j in range(2):
                    k=(j+.5)/2
                    y=y0+(y1-y0)*k
                    kit.hull_box("haunch",(abs(x1-x0)/2,-2.27-y,1.38),
                                 (x0+(x1-x0)*k,(-2.27+y)/2,z))
    # A shear seam crosses the cap, then follows one shaft down the nose of the bent.
    x=shafts[0]
    for k in range(2):
        zface=z-(.856 if k==0 else .687)
        pts=([(x+.74,-1.33),(x+.44,-1.54),(x+.52,-1.80),(x+.13,-2.30)] if k==0 else
             [(x+.14,-2.32),(x-.16,-2.99),(x+.19,-3.44),(x-.12,-4.08),(x-.08,-4.46)])
        for (x0,y0),(x1,y1) in zip(pts,pts[1:]):
            strap("shear_seam",(x0,y0,zface),(x1,y1,zface),.066,.01,mat("concrete_stain"))


def weather_face(x,z,length,depth,side):
    """Runoff collects below the kerb, bleeding into the porous fascia."""
    material = kit.mat("concrete_runoff",(.66,.62,.56),.90)
    shader = material.node_tree.nodes["Principled BSDF"]
    colors = material.node_tree.nodes.get("OxideWash")
    if not colors:
        colors = material.node_tree.nodes.new("ShaderNodeVertexColor")
        colors.name = "OxideWash"
        colors.layer_name = "wash"
        material.node_tree.links.new(colors.outputs["Color"],shader.inputs["Base Color"])
    verts, shades, faces = [], [], []
    for row,(y,fade) in enumerate(((-.09,.94),(-.27,.62),(-.09-depth,.92))):
        for i in range(9):
            u=i/8
            verts.append((x+side*.002,y,z+(u-.5)*length))
            bleed=math.sin(u*math.pi)**2*(.56+.40*math.sin(u*13)**4)
            shades.append(1-(1-fade)*bleed)
            if row and i:
                k=row*9+i
                faces.append((k-10,k-9,k,k-1))
    patch=mesh("formwork_wash",verts,faces,material)
    col=patch.data.color_attributes.new(name="wash",type="FLOAT_COLOR",domain="POINT")
    for c,t in zip(col.data,shades):
        c.color = ((.66*t)**2.2,(.62*t**1.3)**2.2,(.56*t**1.4)**2.2,1)


def exposed_cage(x, near, flip):
    """A torn transverse tie still hooks around two longitudinal tension bars."""
    rust=mat("steel_rust")
    pts=[(x-.43,-.53,near+.09),(x-.35,-.63,near-.40),(x+.10,-.76,near-.65),
         (x+.46,-.84,near-.52),(x+.53,-1.25,near-.60),(x+.50,-1.66,near-.72)]
    for a,b in zip(pts,pts[1:]):
        bar("opened_stirrup",a,b,.038,rust)
    # A nearly vertical strand draws the deep irregular fringe seen in the reference.
    rod_tail(x+.26,-1.24,near+.04,.58,2.28,flip*.10,.05)


def fractured_deck(lanes):
    half=1.8*lanes+1.2
    rng=random.Random(731)
    cast_box("intact_casting",(2*half,1.28,9.05),(0,-.72,7.475),"concrete_old",.04)
    cast_box("wearing_course",(2*half,.15,9.05),(0,-.147,7.475),"asphalt_old",.016)
    teeth=lanes*4+1
    for i in range(teeth):
        a=-half+i*2*half/teeth
        b=a+2*half/teeth
        near=.14+1.22*(.5+.5*math.sin(i*.86+.36))+.55*rng.random()
        bottom=-1.37-rng.uniform(0,.53)
        deck_section("fracture_block",a,b,near,2.96,-.078,bottom,rng,True)
        plate("torn_wearing_course",[(a,2.95),(b,2.95),(b,near+.17),(a,near+.09)],
              -.074,mat("asphalt_old"))
        with kit.looks_only():
            x=a+(b-a)*rng.uniform(.28,.72)
            rod_tail(x,-.43,near+.04,rng.uniform(1.1,2.9),rng.uniform(.34,1.26),rng.uniform(-.19,.19),.047)
            if i%3!=1:
                rod_tail(x+.17,bottom+.24,near+.08,rng.uniform(.42,1.82),rng.uniform(.86,2.26),.09,.047)
            if i in (1,2,teeth-4):
                exposed_cage(x,near,(-1)**i)
        if i%4==1:
            # A torn lamina sits below the slab, still keyed into its underside.
            deck_section("hanging_chunk",a+.12,b-.05,near+.31,near+1.20,bottom+.02,bottom-.64,rng,True)
    for side in (-1,1):
        # The shadow line under the casting and the vertical bleed from the
        # guard-post sockets continue back to the intact approach deck.
        x=side*(half-.20)
        cast_box("edge_rib",(.65,.45,9.0),(side*(half-.37),-1.55,7.50),"concrete_old",.065)
        for z in (3.7,8.8):
            for dz in (0,.077):
                kit.box("shutter_joint",(.018,1.11,.022),(side*(half+.007),-.79,z+dz),
                        mat("concrete_stain"),0)
        for z in (3.8,5.9,8.0,10.7):
            weather_face(half*side,z,1.9,1.17,side)
        # Jagged delamination on the exposed SIDE face, visible while passing
        # the neighbouring terrace. The top stays free for the level surface.
        x=side*(half+.012)
        for z,y in [(2.14,-.51),(2.54,-.66),(3.02,-.91)]:
            mesh("shear_chip",[(x,y,z-.44),(x,y+.062,z-.20),(x,y-.025,z+.24),
                               (x,y-.21,z+.54),(x,y-.074,z+.17)],
                 [(0,1,2,3,4)],mat("concrete_stain"))
        torn_edge(half,side)
    for z in (3,6.5,9.4):
        path=[(x,-.064,z+rng.uniform(-.44,.44)) for x in
              (-half,-.80*half,-.55*half,-.34*half,-.18*half,.14*half,.31*half,.47*half,.74*half,half)]
        fissure("shattered_tar",path,.039,mat("concrete_stain"))
    broken_pier(half,lanes)


def break_context(half):
    kit.box("pavement_witness",(2*half,.35,8),(0,-.175,16),mat("asphalt_old"),.008)
    van(half-2.95,0,15.30)


def debris_block(x,y,z,width,height,depth,rng):
    # Clipped, off-centre crowns give each block a different fracture plane.
    ring=[(-.5,-.29),(-.33,-.5),(.30,-.46),(.5,-.30),(.43,.37),(.18,.50),(-.43,.38)]
    top=[(x+(a*.90+.04)*width,y+height*rng.uniform(.82,1.0),z+(b*.89-.03)*depth) for a,b in ring]
    base=[(x+a*width,y,z+b*depth) for a,b in ring]
    spall("crushed_masonry",top,base,mat(rng.choice(["concrete_stain","concrete_old","rock_red","rock_ochre"])))


def fallen():
    rng=random.Random(812)
    # Road local z ±12 m before it slid. Both ends have lost material.
    with placed(y=6.63,pitch=-25):
        kit.box("mid_slab",(13.2,1.08,17.0),(0,-.54,0),mat("concrete_old"),.045)
        # Remnants of bituminous overlay. Long plates shear along the lanes,
        # exposing strips of the warmer concrete, especially at the lower toe.
        surf=kit.mat("asphalt_dust",(.54,.50,.45),.92)
        for left,right in [(-6.38,-2.54),(-2.49,1.95),(2.02,6.28)]:
            for lo,hi in [(-8.47,-3.4),(-3.35,2.95),(3.02,8.45)]:
                inset=rng.uniform(.10,.49)
                plate("sheared_overlay",[(left+.12,lo+.28),(right-inset,lo+.04),(right,lo+.80),
                      (right-.08,hi-.46),(right-.57,hi),(left,hi-.07),(left+.13,hi-1.6)],
                      .006,surf)
        for x,z,w,d in ((-4.9,-7.4,1.25,2.4),(-5.5,-3.2,.8,2.9),(5.26,5.65,1.0,1.9)):
            top=[(x-w/2,.14,z-d/2),(x+w*.36,.19,z-d*.38),(x+w*.49,.24,z+d*.4),
                 (x+w*.21,.40,z+d*.5),(x-w/2,.36,z+d*.28)]
            bottom=[(vx,.015,vz) for vx,vy,vz in top]
            spall("lifted_scab",top,bottom,mat("concrete_old"))
        # Longitudinal joints continue into the transverse fracture network.
        for x in (-4.7,.72,4.05):
            pts=[(x+rng.uniform(-.57,.57),.016,z) for z in (-8.5,-6.5,-3.6,-1.8,.5,3.2,5.9,8.5)]
            for a,b in zip(pts,pts[1:]):
                dx=.036
                plate("long_fracture",[(a[0]-dx,a[2]),(b[0]-dx,b[2]),(b[0]+dx,b[2]),(a[0]+dx,a[2])],
                      .016,mat("concrete_stain"))
        for side in (-1,1):
            for z in (-7.9,-5.7,-3.5,-1.3,1.0,3.2,5.5,7.8):
                kit.box("exposed_joist",(.48,.51,2.28),(side*5.59,-1.22,z),mat("concrete_stain"),.03)
                weather_face(side*6.60,z,2.10,.94,side)
        road_paint(6.6,16,3,8)
        for end in (-1,1):
            with placed(z=end*12,yaw=180 if end==1 else 0):
                for i in range(11):
                    a,b=-6.60+i*1.2,-5.4+i*1.2
                    cut=.10+rng.random()*1.65
                    deck_section("fractured_course",a,b,cut,3.52,0,-rng.uniform(.92,1.23),rng,False)
                    rod_tail((a+b)/2,-.31,cut+.04,rng.uniform(.85,2.13),rng.uniform(.20,1.30),
                             rng.uniform(-.31,.31))
        for side in (-1,1):
            for z in range(-8,10,2):
                kit.box("fractured_kerb",(.37,.21,2.02),(side*6.38,.105,z),mat("concrete_old"),.043)
        for z in (-7,-1.5,4.5):
            pts=[(x,.012,z+rng.uniform(-.7,.7)) for x in (-6.6,-4.6,-3.4,-1.5,0,2.3,4.45,6.6)]
            fissure("through_crack",pts,.066,mat("concrete_stain"))
    # Wedge of fallen masonry beneath the low end. Scatter is concentrated
    # at contact, so the inclined slab has a visible seat from either flank.
    for i in range(19):
        z=rng.uniform(-11.0,-2.8)
        x=rng.uniform(-6.6,6.6)
        w,h,d=rng.uniform(1.5,3.1),rng.uniform(.64,1.43),rng.uniform(1.65,3.7)
        debris_block(x,0,z,w,h,d,rng)
    for i,(x,z) in enumerate(((-4.9,-8.3),(-2.2,-7.7),(.8,-8.7),(3.1,-7.9),(5.4,-8.3),
                              (-4.1,-5.6),(.3,-6.0),(3.78,-5.82))):
        height=6.63+math.tan(math.radians(25))*z-1.15
        debris_block(x,0,z,3.4,height,3.4,rng)
    # A fan of talus backs the uphill corner. Courses retreat obliquely
    # up the gorge wall and interlock under the torn stringer at its bearing.
    for x,z,base,w,h,d in [(2.05,4.50,0,6.4,2.2,9.3),(5.18,5.5,0,4.9,2.5,7.4),
                           (1.77,6.18,1.79,4.5,2.06,6.9),(4.84,5.60,1.94,4.4,2.20,7.1),
                           (3.32,6.92,3.51,4.1,2.06,5.6),(5.67,6.54,3.68,3.32,2.32,4.9),
                           (4.74,7.45,5.39,4.3,2.03,4.1),(4.17,7.98,6.90,3.08,1.83,3.05)]:
        debris_block(x,base,z,w,h,d,rng)
    kit.no_collision("Fallen concrete and rubble lie in the gorge below the road, out of reach.")


def fallen_context():
    kit.box("rim_witness",(5.6,.55,8),(10,11.73,10.4),mat("concrete_old"),.02)
    van(10,12,10.58)


def review_asset(name, x=0, y=0, z=0, pitch=0, yaw=0, warning=False):
    """Use the shipped GLB hierarchy in placement sheets, including switchable nodes."""
    from pathlib import Path
    path = Path(__file__).resolve().parents[2]/"assets"/"models"/(name+".glb")
    existing=set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    new=set(bpy.data.objects)-existing
    matrix = (Matrix.Translation(kit.g(x,y,z)) @ Matrix.Rotation(math.radians(yaw),4,"Z")
              @ Matrix.Rotation(math.radians(pitch),4,"X"))
    for obj in new:
        if obj.parent not in new:
            obj.matrix_world=matrix @ obj.matrix_world
        if obj.name.startswith(("fx_crack","fx_dust")):
            obj.hide_render=not warning
    bpy.context.view_layer.update()


def review_trestles(count, sag=False):
    for i in range(count):
        warning=sag and i==1
        review_asset("w2_trestle_span",y=-.30 if warning else 0,z=-40*i,warning=warning)
    van(3.6,0,-15)
    kit.no_collision("Trestle placement demonstration. Each exported span has its own collision hull.")
