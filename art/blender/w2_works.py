"""Civil works in the Dry Run canyon. All dimensions and coordinates are in Godot metres."""
import math
import random
from pathlib import Path

import bmesh
import bpy
import kit


PALETTE = {
    "rock_red": ((.62,.25,.16),.90), "rock_rust": ((.45,.17,.11),.90),
    "rock_ochre": ((.76,.47,.24),.90), "rock_cream": ((.86,.72,.55),.85),
    "sand": ((.80,.52,.30),1), "concrete_old": ((.66,.62,.56),.85),
    "concrete_stain": ((.45,.42,.39),.90), "asphalt_old": ((.42,.41,.42),.90),
    "paint_faded": ((.82,.78,.70),.8), "steel_galv": ((.60,.61,.62),.45),
    "steel_rust": ((.48,.24,.13),.8), "timber_old": ((.42,.30,.21),.9),
    "dispatch_charcoal": ((.10,.11,.13),.5), "dispatch_yellow": ((.95,.70,.08),.5),
    "sluice_shadow": ("413D3D",.91), "sluice_foam": ("E1E8E7",.47),
    "sluice_glass": ("A3C9D0",.30), "sluice_silver": ("C6DADF",.35),
    "reservoir": ("8C9BB9",.34), "reservoir_glint": ("A0AEC9",.36),
    "concrete_silt": ("9D9285",.89), "cement_dust": ("C7BCAD",.90),
    "damp_stone": ("B7A38B",.93), "oxide_wash": ("947057",.91),
    "works_glass": ("546468",.33), "belt_rubber": ("494549",.9),
    "tank_enamel": ("ACAAA0",.72), "aggregate": ("D3BEA0",.96),
}


def mat(name):
    colour, rough = PALETTE[name]
    return kit.mat(name, colour, rough, .23 if name == "steel_galv" else 0)


def box(name, dims, at, material, bevel=.035, **kwargs):
    return kit.box(name, dims, at, mat(material), bevel, **kwargs)


def cylinder(name, radius, length, at, material, sides=16, **kwargs):
    return kit.cyl(name, radius, length, at, mat(material), axis="y", verts=sides,
                   bevel=.025, smooth=False, **kwargs)


def girder(name, start, end, width, thickness, material, bevel=.02):
    a, b = kit.g(*start), kit.g(*end)
    beam = kit.box(name, (width,(b-a).length,thickness), (0,0,0), mat(material), bevel)
    beam.location = (a+b)/2
    beam.rotation_euler = (b-a).to_track_quat("Z","Y").to_euler()
    return beam


def mesh(name, vertices, faces, material, bevel=0):
    data = bpy.data.meshes.new(name)
    data.from_pydata([kit.g(*v) for v in vertices], [], faces)
    bm = bmesh.new()
    bm.from_mesh(data)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(data)
    bm.free()
    return kit._obj(name, data, mat(material), bevel)


def loft(name, rings, material, bevel=0):
    """Solid between equal-length section rings; profile vertices have the same order."""
    n = len(rings[0])
    faces = [list(range(n)), list(range(n*(len(rings)-1), n*len(rings)))]
    for r in range(len(rings)-1):
        for k in range(n):
            i, j = r*n+k, r*n+(k+1)%n
            faces.append((i,j,j+n,i+n))
    return mesh(name, [v for ring in rings for v in ring], faces, material, bevel)


def arch(station, level, depth=0):
    """Downstream skin. Station is arc length on the crown, depth points downstream."""
    r = 235
    a = station/r
    # Linear between lift joints, so inset panels and wet streaks follow
    # exactly the same plane as the wide concrete casting beneath them.
    lifts = [(-96,20),(-65,10.6),(-36,3.70),(-6,0)]
    batter = 0
    for (bottom,base),(top,cap) in zip(lifts,lifts[1:]):
        if bottom <= level <= top:
            batter = base+(cap-base)*(level-bottom)/(top-bottom)
            break
    return (4.8+r*(1-math.cos(a))+(depth+batter)*math.cos(a),
            level, (r-depth-batter)*math.sin(a))


def casting(name, s0, s1, profiles, material, bevel=0):
    """Each row is (height, distance in front of skin, distance behind skin)."""
    rings = []
    for y, front, depth in profiles:
        a, b = arch(s0,y,front), arch(s1,y,front)
        if depth is None:  # Straight upstream wall supports the level's straight road.
            c, d = (-5.55,y,b[2]), (-5.55,y,a[2])
        else:
            c, d = arch(s1,y,depth), arch(s0,y,depth)
        rings.append([a,b,c,d])
    return loft(name, rings, material, bevel)


def falling_water(index, station):
    # A single switchable, fluted sheet with a rolled lip and a widening tail.
    ys = [-20,-21.1,-23.5,-31,-48,-68,-88,-95.4]
    widths = [4.2,4.2,4.35,4.25,4.5,4.9,5.4,6.0]
    depths = [1.2,3.9,5.6,6.7,7.4,8.2,9.2,12.0]
    vertices = []
    columns = 8
    for row,(y,w,d) in enumerate(zip(ys,widths,depths)):
        for j in range(columns+1):
            t = (2*j/columns-1)
            fray = (math.cos(j*1.63+index)*.65 if row==len(ys)-1 else 0)
            wave = .4*math.sin(2.65*j+.22*row+index)
            vertices.append(arch(station+w*t+.14*math.sin(index+row), max(-96,y+fray), d+wave))
    faces = []
    for row in range(len(ys)-1):
        for j in range(columns):
            k = row*(columns+1)+j
            faces.append((k,k+1,k+columns+2,k+columns+1))
    # Torn aerated runout fans lie in the stilling basin. Keep them in
    # the same mesh as the falling curtain so each gate has one switch.
    toe = arch(station,-95.57,11.9)
    foam_start = len(faces)
    for plume in range(3):
        start = len(vertices)
        reach = (6.5,10,8.4)[(plume+index)%3]
        width = (1.45,1.85,1.25)[plume]
        z = toe[2]+(plume-1)*2.65
        # A narrow plume widens at impact and dissipates in separate tongues.
        rim = [(-1.65,-.7),(.65,-1.18),(reach*.50,-1.28),(reach*.73,-.39),
               (reach,-.21),(reach*.69,.28),(reach*.82,.65),(reach*.35,1.06),
               (1.12,1.3),(-1.65,.71)]
        for dx,dz in rim:
            vertices.append((toe[0]+dx,-95.57+.03*plume,z+dz*width))
        faces.append(tuple(range(start,start+len(rim))))
    fall = mesh(f"fx_water_{index}", vertices, faces, "sluice_foam")
    fall.data.materials.append(mat("sluice_glass"))
    fall.data.materials.append(mat("sluice_silver"))
    for i,p in enumerate(fall.data.polygons):
        p.material_index = (2,0,2,1,0,2,0,2)[i%columns] if i<foam_start else (2,0,2)[i-foam_start]


def dam_face():
    gates = {-35:1,-15:2,15:3,35:4}
    rng = random.Random(428)
    for s in range(-95,100,10):
        lo, hi = s-5,s+5
        upper = -21.5 if s in gates else -6
        casting("gravity_monolith",lo,hi,[(-96,0,None),(-65,0,None),(-36,0,None),
                (upper,0,None)],"concrete_silt" if s in (-85,-55,5,45,85) else "concrete_old")
        if s in gates:
            casting("gate_lintel",lo,hi,[(-12.3,0,None),(-6,0,None)],"concrete_old")
            casting("radial_gate",lo+.4,hi-.4,[(-21.6,-2.5,-3.4),(-12.2,-3.8,-4.4)],"sluice_shadow")
            for side in (lo,hi-.65):
                casting("sluice_cheek",side,side+.65,[(-22,1.5,None),(-12.1,.5,None)],"concrete_stain",.12)
            casting("spill_lip",lo,hi,[(-22.5,1.2,-1.9),(-20,1.5,-1.9)],"concrete_stain",.12)
            falling_water(gates[s],s)
        casting("crown_cornice",lo,hi,[(-8.1,.45,-.6),(-7.6,.85,-.8),(-6,.85,-.8)],"concrete_old",.05)
        casting("inspection_gallery",lo,hi,[(-38,.3,-.8),(-37.2,1.8,-.7),(-36.6,1.8,-.7)],"concrete_stain")
        # Absorption follows vertical pour joints; break the potential barcode at mid-height.
        for off in (lo+.55,hi-1.2):
            y = rng.uniform(-13.5,-8.4) if s not in gates else -28
            length = rng.uniform(7,26)
            breadth = rng.uniform(.32,1.30)
            stain = [arch(off,y,.23),arch(off+breadth,y,.23),
                     arch(off+breadth*.75,y-length*.63,.23),arch(off+.15,y-length,.23)]
            mesh("mineral_run",stain,[(0,1,2,3)],"concrete_silt" if off==lo+.55 else "concrete_stain")
        for side in (lo+.65,hi-1.58):
            if s in gates:
                # Guide walls change section as the water clears the toe.
                casting("chute_sidewall",side,side+.88,
                        [(-96,10.8,0),(-80,8.2,-.4),(-49,7,-.45),(-26,5,-.4),(-20,1.5,-.4)],
                        "concrete_old")
        if s not in gates:
            casting("gallery_reveal",s-1.25,s+1.25,[(-36.6,.38,.12),(-34.9,.38,.12)],
                    "sluice_shadow")
        for y in (-54,-77):
            casting("pour_joint",lo+.04,hi-.04,[(y-.22,.21,.06),(y,.20,.05)],"concrete_stain")
    kit.no_collision("Dam scenery below the separate crest-block and pier collision.")


def dam_tower():
    cylinder("intake_plinth",4.45,2.2,(0,1.1,0),"concrete_stain",8)
    cylinder("wet_shaft",4.08,16.8,(0,10.5,0),"concrete_old",8)
    cylinder("balcony_corbels",4.48,1.1,(0,18.35,0),"concrete_stain",8,radius2=4.5)
    cylinder("deck",4.5,.62,(0,19.06,0),"concrete_old",8)
    cylinder("hoist_room",3.28,5.95,(0,22,0),"concrete_old",8)
    for i in range(8):
        a = 2*math.pi*(i+.5)/8
        # Local azimuth from +z in Godot.
        x,z = math.sin(a), math.cos(a)
        box("gatehouse_window",(1.72,2,.14),(x*3.07,22.2,z*3.07),
            "works_glass",.06,rot=(0,a,0))
        box("shaft_reveal",(.92,9.6,.12),(x*3.83,10.65,z*3.83),
            "concrete_stain",.04,rot=(0,a,0))
        # Deep ribs either side of a dark intake rack carry the machinery floor.
        for offset in (-.73,.73):
            px,pz = 3.86*x+offset*z,3.86*z-offset*x
            box("intake_pilaster",(.38,12.5,.57),(px,10.35,pz),"concrete_old",.075,rot=(0,a,0))
        for y in (6,7.8,9.6,11.4,13.2):
            box("intake_grille",(1.06,.24,.18),(3.95*x,y,3.95*z),
                "steel_rust",.02,rot=(0,a,0))
    cylinder("waterline",4.16,.64,(0,3.34,0),"concrete_stain",8)
    cylinder("cap_fascia",3.96,.5,(0,25.05,0),"steel_rust",8)
    cylinder("hipped_lid",3.96,.7,(0,25.65,0),"steel_galv",8,radius2=2.22)
    for z in (-.71,.71):
        girder("bridge_haunch",(2.45,14.7,z),(6.5,18.8,z),.43,.49,"concrete_stain")
    for z in (-.74,.74):
        girder("underslung_truss",(6.3,18.4,z),(10.6,17.7,z),.21,.24,"steel_rust")
        girder("truss_strut",(10.6,17.7,z),(11.15,18.75,z),.18,.20,"steel_rust")
    box("service_bridge",(8,.65,1.9),(7.4,18.92,0),"concrete_old")
    for z in (-.85,.85):
        box("bridge_handrail",(8,.15,.15),(7.4,20.42,z),"steel_galv")
        for x in (3.7,6.1,8.5,11.2):
            box("baluster",(.14,1.5,.14),(x,19.68,z),"steel_rust")
    kit.no_collision("Intake tower stands off the road in the reservoir.")


def water():
    # Coplanar triangulated glints: no overlay, silhouettes or z-fighting.
    rng = random.Random(23)
    vertices, faces, glints = [], [], []
    for ix in range(8):
        for iz in range(8):
            x,z = -200+50*ix,-200+50*iz
            cx,cz = x+rng.uniform(17,33),z+rng.uniform(14,36)
            w = rng.uniform(2.5,9.0)
            a = len(vertices)
            vertices.extend([(x,0,z),(x+50,0,z),(x+50,0,z+50),(x,0,z+50),
                             (cx-w,0,cz),(cx,0,cz-rng.uniform(.23,.91)),(cx+w,0,cz+.12),(cx,0,cz+rng.uniform(.34,.82))])
            for ring in ((0,1,5),(0,5,4),(1,2,6),(1,6,5),(2,3,7),(2,7,6),
                         (3,0,4),(3,4,7),(4,5,6,7)):
                faces.append(tuple(a+j for j in ring))
            glints.append(len(faces)-1)
    surface = mesh("reservoir",vertices,faces,"reservoir")
    surface.data.materials.append(mat("reservoir_glint"))
    for poly in surface.data.polygons:
        if poly.normal.z < 0:
            poly.flip()
    for i in glints:
        surface.data.polygons[i].material_index = 1
    kit.no_collision("Unreachable reservoir below the crest road.")


def witness(x, y=0, z=0, length=16):
    box("review_road",(9,.22,length),(x,y-.11,z),"asphalt_old",0)
    box("review_van",(2.5,3.2,5.1),(x,y+1.6,z),"paint_faded",.14)


def pit(radius, angle, y):
    return (radius*math.sin(angle),y,43.5-radius*math.cos(angle))


def bench_block(name, near, far, a, b, bottom, top, material, setback):
    # Clip both front arrises of each cut stone; the undulating front edge
    # never alters the grade or the concentric 8 m spacing of the ledges.
    lip = near+setback
    footprint = [(lip+.65,a),(lip,a+.012),(lip,b-.014),(lip+.56,b),(far,b),(far,a)]
    rings = [[pit(r,t,y) for r,t in footprint] for y in (bottom,top)]
    return loft(name,rings,material)


def quarry_bench():
    rng = random.Random(84)
    angle = math.pi/3
    outer = 60/math.sin(angle)
    for tier in range(4):
        inner = outer-8*(4-tier)
        floor = tier*10
        n = 6+tier
        if floor:
            # Rear of the block is embedded against the canyon in the level.
            for k in range(n):
                a,b = (-angle+2*angle*v/n for v in (k,k+1))
                rings = [[pit(r,t,y) for r,t in ((inner,a),(inner,b),(inner+8,b),(inner+8,a))]
                         for y in (0,floor)]
                loft("bedrock",rings,"rock_rust")
        strata = [(0,2.9,"rock_rust"),(2.9,6.6,"rock_red"),(6.6,8.55,"rock_ochre"),
                  (8.55,9.1,"rock_cream"),(9.1,10,"rock_red")]
        for band,(lo,hi,colour) in enumerate(strata):
            count = n
            cuts = [-angle]+[-angle+2*k*angle/count
                             for k in range(1,count)]+[angle]
            for j,(a,b) in enumerate(zip(cuts,cuts[1:])):
                # The uppermost stone is split at the two old blast faces.
                if tier == 3 and band == 4 and j in (1,5):
                    continue
                bench_block("cut_bed",inner,inner+8,a,b,floor+lo,floor+hi,colour,
                            rng.uniform(-.80,.74))
        # Fresh cut slabs and spoil at the toes break the even quarry terraces.
        for j in range(3):
            t = (-.97,.31,.96)[j]+rng.uniform(-.065,.065)
            r = inner-rng.uniform(1.6,2.6)
            bench_block("spalled_slab",r,r+2.5,t-.055,t+.065,floor,floor+rng.uniform(.46,1.18),
                                ("rock_ochre","rock_red","rock_cream")[j],0)
        # Alternating traverses leave broad exposed rock between the two turns.
        for k in range(12):
            a,b = [(-.84+1.68*v/12)*(-1 if tier%2 else 1) for v in (k,k+1)]
            ha,hb = [floor+.08+9.92*v/12 for v in (k,k+1)]
            rings = [[pit(inner-5.4,t,floor),pit(inner+.8,t,floor),
                      pit(inner+.8,t,h),pit(inner-5.4,t,h)] for t,h in ((a,ha),(b,hb))]
            grade = loft("haul_grade",rings,"rock_red")
            grade.data.materials.append(mat("sand"))
            grade.data.polygons[4].material_index = 1
            # Exposed rock in the roadcut follows its horizontal bedding,
            # clipped by the incline at the lower end of each road segment.
            for layer,thick,rock in ((1.2,.85,"rock_rust"),(3.5,1.2,"rock_ochre"),
                                     (5.1,.48,"rock_cream"),(7.5,.8,"rock_ochre")):
                base = floor+layer
                if hb <= base:
                    continue
                start = max(0,(base-ha)/(hb-ha))
                end = max(0,min(1,(base+thick-ha)/(hb-ha)))
                t0,t1 = a+start*(b-a),a+end*(b-a)
                edge = inner-5.47
                verts = [pit(edge,t0,base),pit(edge,b,base),pit(edge,b,min(hb,base+thick))]
                if end < 1:
                    verts.append(pit(edge,t1,min(base+thick,hb)))
                if ha>base:
                    verts.append(pit(edge,a,min(ha,base+thick)))
                mesh("cut_runout",verts,[tuple(range(len(verts)))],rock)
    kit.no_collision("Four distant quarry cuts beside the convoy; the road has its own collision.")


def hopper():
    def rim(x,z,y):
        return [(x,y,z),(-x,y,z),(-x,y,-z),(x,y,-z)]
    # Hollow mouth, a dark steel liner and a throat visible from above.
    outer = [rim(2.2,1.7,16.7),rim(3.95,3,21.2),rim(4.05,3.06,22.1)]
    mesh("flared_feed",outer[0]+outer[1],
         [(j,(j+1)%4,(j+1)%4+4,j+4) for j in range(4)],"dispatch_yellow")
    rings = [outer[1],outer[2],rim(3.75,2.78,22.1),rim(.84,.62,18.0)]
    verts = sum(rings,[])
    faces = [(4*k+j,4*k+(j+1)%4,4*k+(j+1)%4+4,4*k+j+4) for k in range(3) for j in range(4)]
    faces.append((12,13,14,15))
    mesh("hopper_lip_and_liner",verts,faces,"dispatch_charcoal")
    # The liner needs an open centre; the exterior casting stops below its mouth.


def crusher():
    for x in (-2.65,2.65):
        for z in (-2.9,2.9):
            box("foundation",(1.35,.65,1.52),(x,.325,z),"concrete_stain",.08)
            box("stanchion",(.68,13.5,.7),(x,7.05,z),"dispatch_charcoal",.08)
        girder("frame_knee",(x,1,-2.9),(x,7.0,2.9),.30,.40,"steel_galv")
    for y in (6.2,11.8,15.9):
        box("service_floor",(7.9,.55,7.6),(0,y,0),"dispatch_charcoal",.12)
        box("fascia",(8,.27,.20),(0,y+.15,3.76),"dispatch_yellow")
    box("jaw_chamber",(5.7,5.4,5.6),(0,9.05,-.10),"dispatch_charcoal",.40)
    for x in (-3.05,3.05):
        kit.cyl("flywheel",1.65,.65,(x,9.1,.45),mat("steel_galv"),
                           axis="x",verts=20,bevel=.09)
        kit.cyl("hub",.58,.77,(x,9.1,.45),mat("dispatch_yellow"),axis="x",verts=12)
    box("dust_hood",(5.05,4.4,5.1),(0,14.0,-.1),"dispatch_charcoal",.48)
    for z in (-2.6,2.6):
        for x in (-2.45,2.45):
            box("hopper_saddle",(.53,2.5,.53),(x,16.7,z),"steel_galv",.04)
    hopper()
    # Two distinct diagonal runs carry feed and graded aggregate.
    for side in (-1,1):
        x = side*7.68
        low = (x,3.05,5.1*side)
        high = (side*3.5,10.7,-4.4*side)
        girder("incline_stringers",low,high,2.36,.83,"dispatch_yellow",.09)
        girder("incline_belt",(low[0],low[1]+.49,low[2]),
               (high[0],high[1]+.49,high[2]),1.87,.28,"belt_rubber",.06)
        box("conveyor_bent",(.62,3.18,1.0),(x,1.59,low[2]),"dispatch_charcoal")
        for offset in (-.95,.95):
            girder("feed_guard",(low[0]+offset,low[1]+.7,low[2]),
                   (high[0]+offset,high[1]+.7,high[2]),.14,.26,"steel_galv")
    # Dust extraction takes the fines from the jaw to a high side cyclone.
    cylinder("cyclone_barrel",1.18,4.2,(-3.30,13.8,-2.82),"steel_galv",16)
    cylinder("cyclone_cone",.33,2.9,(-3.30,10.25,-2.82),"dispatch_yellow",16,radius2=1.17)
    cylinder("vent_stack",.51,4.50,(-3.30,17.7,-2.82),"dispatch_charcoal",16)
    for x in (-2.28,2.28):
        box("armour",(.77,3.12,.34),(x,14.05,2.28),"dispatch_yellow",.12)
    for y in (7.4,8.12,8.84,9.56):
        box("jaw_louvre",(3.54,.21,.28),(0,y,2.76),"steel_galv",.035)
    for side in (-1,1):
        for y in (11.99,15.99):
            for z in (-2.6,0,2.6):
                box("walkway_stanchion",(.12,.91,.13),(side*3.67,y+.57,z),"dispatch_charcoal",.01)
            box("walkway_rail",(.16,.13,5.52),(side*3.67,y+1.00,0),"dispatch_yellow",.02)
    box("eye_box",(2.7,1.58,1.10),(0,14.4,2.58),"dispatch_charcoal",.22)
    kit.box("light_sensor",(1.58,.46,.16),(0,14.4,3.16),
            kit.mat("works_cyan",(.2,.9,1),.32,.12,2),.13)
    for x in (-2.15,-.74,.67,2.08):
        # Diagonal warning slashes on the rim of the feed hopper.
        plate = [(x-.29,21.27),(x+.29,21.27),(x+.84,22.04),(x+.26,22.04)]
        kit.prism("hazard_slash",plate,.1,(0,0,3.065),mat("dispatch_yellow"),axis="z",bevel=.01)
    for side in (-1,1):
        for k in range(4):
            x = side*(7.68-.98*k)
            y = 3.24+1.81*k
            z = side*(5.1-2.32*k)
            kit.cyl("roller_end",.36,.18,(x+side*1.04,y,z),
                    mat("steel_galv"),axis="x",verts=10,bevel=0)
    box("beacon_pedestal",(.60,1.65,.6),(3.64,22.75,-2.60),"dispatch_charcoal",.06)
    kit.cyl("light_beacon",.35,.5,(3.64,23.75,-2.6),
            kit.mat("works_amber",(1,.62,.10),.35,0,2),axis="y",verts=12)
    kit.no_collision("The fixed crusher is across the quarry yard from the road.")


def conveyor():
    # The cover and both rails have identical unchamfered sections at ±12 m.
    profile = [(-1.28,8.9),(1.28,8.9),(1.28,9.62),(.82,10.3),(-.82,10.3),(-1.28,9.62)]
    kit.prism("belt_cover",profile,24,(0,0,0),mat("steel_galv"),axis="z",bevel=0)
    for x in (-1.16,1.16):
        for y in (8.05,8.98):
            box("longeron",(.23,.22,24),(x,y,0),"dispatch_charcoal",0)
        for i in range(8):
            z = -12+i*3
            girder("lattice",(x,8.08,z+.13),(x,8.98,z+2.87),.13,.14,"dispatch_yellow",0)
    for z in (-9,-3,3,9):
        box("bent_head",(3.55,.54,.54),(0,7.88,z),"dispatch_charcoal",.045)
        for side in (-1,1):
            x = side*1.57
            box("casting",(.83,.36,.83),(x,.18,z),"concrete_old",0)
            girder("trestle_leg",(x,.33,z),(side*1.13,7.9,z),.50,.44,"steel_rust",0)
        girder("trestle_brace",(-1.5,2.1,z),(1.18,7.3,z),.16,.2,"steel_galv",0)
        girder("trestle_brace",(1.5,2.1,z),(-1.18,7.3,z),.16,.2,"steel_galv",0)
        seam = [(x*1.025,y+.028) for x,y in profile]
        kit.prism("hood_clamp",seam,.16,(0,0,z),mat("concrete_stain"),axis="z",bevel=.012)
        for x in (-1.18,1.18):
            box("guard_panel",(.12,.74,1.88),(x,8.58,z),"dispatch_yellow",.02)
    # Repeat at the same pitch on both sides of every module joint.
    for z in (-6,6):
        box("service_flap",(.16,.55,1.22),(1.25,9.26,z),"dispatch_charcoal",.035)
        box("flap_latch",(.12,.17,.76),(1.35,9.18,z),"dispatch_yellow",0)
    kit.no_collision("Covered conveyor outside the road envelope.")


def silo():
    for x in (-4,4):
        for dx,dz in ((-1.9,-1.9),(-1.9,1.9),(1.9,-1.9),(1.9,1.9)):
            box("leg_foot",(.84,.38,.84),(x+dx,.19,dz),"concrete_stain")
            box("load_column",(.46,7.38,.48),(x+dx,3.86,dz),"steel_rust")
        cylinder("feed_cone",.55,3.55,(x,5.72,0),"steel_galv",20,radius2=3.4)
        cylinder("spout",.49,1.0,(x,3.64,0),"sluice_shadow",12)
        cylinder("drum",3.4,11.43,(x,13.06,0),"paint_faded",24)
        for y in (7.73,11.5,15.1,18.75):
            kit.cyl("clinch_hoop",3.49,.21,(x,y,0),mat("steel_galv"),axis="y",verts=24,bevel=0)
        cylinder("weather_cap",3.5,.95,(x,19.36,0),"steel_galv",24,radius2=.65)
        cylinder("vent",.67,.20,(x,19.9,0),"sluice_shadow",12)
    for x in (-4,4):
        cylinder("silo_skirt",3.46,.63,(x,7.60,0),"concrete_stain",24)
        for z in (-1.92,1.92):
            girder("knee",(x-1.86,.72,z),(x+1.88,5.85,z),.20,.2,"steel_galv")
        for dx in (-.48,.48) if x < 0 else ():
            box("ladder_stile",(.11,11.0,.13),(x+dx,13.05,3.51),"steel_rust",.01)
        for k in range(16) if x < 0 else ():
            box("ladder_rung",(1.02,.075,.13),(x,8.22+.66*k,3.55),"steel_galv",0)
        for i in (0,2,5,9,12,16):
            a = i*math.pi/12
            r = 3.42
            points = [(x+r*math.sin(t),y,r*math.cos(t))
                      for t,y in ((a,18.57),(a+.085,18.57),(a+.06,16.8),(a+.02,14.7+i%3))]
            mesh("cement_wash",points,[(0,1,2,3)],"cement_dust")
    box("catwalk",(5,.34,1.1),(0,18.55,0),"steel_rust")
    for z in (-.51,.51):
        box("handrail",(5,.105,.105),(0,19.71,z),"steel_galv")
        for x in (-2.3,0,2.3):
            box("post",(.10,1.14,.10),(x,19.13,z),"steel_galv")
    kit.no_collision("Silos serve the loading apron off the road.")


def stockpile():
    rng = random.Random(47)
    n = 32
    ridges = [rng.uniform(.88,1.05) for _ in range(n)]
    rings = []
    for x,z,r,h in ((0,0,10.65,0),(.1,.1,9.2,.82),(.24,-.15,6.5,2.8),
                    (.50,-.6,2.9,6.3),(1.2,-1.25,1.04,8.45),(.96,-.86,.11,9)):
        ring = []
        for i,ridge in enumerate(ridges):
            t = 2*math.pi*i/n
            rad = 11 if h == 0 and i%(n//4) == 0 else min(11,r*ridge)
            ring.append((x+rad*math.cos(t),h+rng.uniform(-.19,.19) if 0<h<8.8 else h,
                         z+rad*math.sin(t)))
        rings.append(ring)
    mound = loft("scree",rings,"aggregate")
    mound.data.materials.append(mat("rock_cream"))
    for i,p in enumerate(mound.data.polygons):
        if i>=2 and ((i-2)%n in (2,9,19,22) or (i<n*2 and (i-2)%n in (1,3,8,18,26))):
            p.material_index = 1
    # Larger screened pieces roll to rest below the angle of repose.
    for _ in range(34):
        a = rng.uniform(0,2*math.pi)
        r = rng.uniform(8.7,10.35)
        w = rng.uniform(.27,.80)
        x,z = r*math.cos(a),r*math.sin(a)
        h = max(.03,(10.55-r)*.71)
        chip = cylinder("coarse_fraction",w,.66*w,(x,max(.33*w,h-.25),z),"rock_cream",5,radius2=.40*w)
        chip.rotation_euler.z = a
    kit.no_collision("Crushed aggregate is stockpiled outside the driving area.")


def matched_box(name, dims, at, material, bevel=.035):
    box(name,dims,at,material,bevel)
    kit.hull_box(name,dims,at)


def tank():
    # Sectional riveted header tank on four angle-steel bents, like the mine
    # tanks delivered as flat plates over the old canyon access road.
    for x in (-1.98,1.98):
        for z in (-1.72,1.72):
            matched_box("foot",(.64,.45,.7),(x,.225,z),"concrete_old")
            matched_box("column",(.33,9.55,.34),(x,5.10,z),"steel_rust")
    for z in (-1.72,1.72):
        matched_box("transom",(5.85,.40,.38),(0,9.93,z),"concrete_stain")
        for sign in (-1,1):
            x1,x2 = sign*1.98,-sign*1.98
            profile = [(x1,1.05),(x1,1.42),(x2,9.48),(x2,9.11)]
            kit.prism("cross_tie",profile,.13,(0,0,z),mat("steel_rust"),axis="z",bevel=.012)
            kit.hull_prism("cross_tie",profile,.13,z,"z")
    section = [(-2.54,10.1),(2.54,10.1),(2.90,10.48),(2.90,15.36),
               (2.72,15.56),(0,16),(-2.72,15.56),(-2.90,15.36),(-2.90,10.48)]
    kit.prism("cistern",section,4.7,(0,0,0),mat("tank_enamel"),axis="z",bevel=.06)
    kit.hull_prism("cistern",section,4.7,0,"z")
    for z in (-2.37,2.37):
        for x in (-2.74,0,2.74):
            box("angle_seam",(.1,4.72,.085),(x,12.94,z),"steel_rust",.012)
        box("girth",(5.82,.14,.09),(0,12.86,z),"steel_galv",.012)
        with kit.looks_only():
            for x,l in ((-2.70,1.47),(.04,2.48),(2.73,.86)):
                box("oxide_bleed",(.125,l,.012),(x,15.26-l/2,z*1.019),"steel_rust",.005)
    for x in (-2.94,2.94):
        for z in (-1.16,1.16):
            box("strap",(.1,4.7,.14),(x,12.96,z),"steel_galv",.012)
    # Pressed panels have a shallow diamond in relief that stiffens the face.
    for side in (-1,1):
        for x in (-1.38,1.38):
            for y in (11.6,14.12):
                z = side*2.36
                mesh("pressed_panel",[(x-1.22,y,z),(x,y-1.12,z),(x+1.22,y,z),
                     (x,y+1.12,z),(x,y,z+side*.095)],
                     [(0,1,4),(1,2,4),(2,3,4),(3,0,4)],"tank_enamel")
        for z in (-1.72,1.72):
            with kit.looks_only():
                box("gusset",(.15,.95,.82),(side*1.99,9.25,z),"concrete_stain")
    matched_box("riser",(.42,9.98,.42),(.66,4.99,-.84),"steel_galv")
    # The overflow and drain are on the yard side, keeping the front panel clear.
    with kit.looks_only():
        for z in (-.85,-.30):
            box("inspection_stile",(.095,5.42,.095),(2.952,12.92,z),"steel_rust",.012)
        for i in range(11):
            box("inspection_rung",(.10,.076,.65),(2.95,10.44+i*.47,-.57),"steel_galv",0)
        for side in (-1,1):
            for x,h in ((-2.68,1.85),(-.09,1.15),(2.57,1.22)):
                z = side*2.422
                mesh("rust_wash",[(x,15.32,z),(x+.23,15.32,z),(x+.14,15.1-h,z),
                     (x+.10,15.26-h,z),(x+.04,15.1-h*.64,z)],[(0,1,2,3,4)],"oxide_wash")
    with kit.looks_only():
        # A red handwheel is identifiable below the draw-off valve.
        kit.cyl("sluice_wheel",.38,.12,(.66,2.35,-.58),mat("steel_rust"),
                axis="z",verts=12,bevel=.018)
        box("valve_bonnet",(.25,.25,.44),(.66,2.35,-.71),"steel_galv",.02)
    kit.top("tank_ridge",-.4,.4,-2.15,2.15,15.967)


def shed():
    # The occupied workshop has one collision box. Its sheet-metal roof sits
    # over a closed ceiling; the open tin lean-to has no enclosed volume.
    matched_box("workshop",(8.25,4.45,7.82),(-1.80,2.225,0),"paint_faded",.04)
    with kit.looks_only():
        for z in (-3.94,3.94):
            kit.prism("gable",[(-5.96,4.45),(2.36,4.45),(-1.8,5.96)],.08,
                      (0,0,z),mat("tank_enamel"),axis="z",bevel=.015)
        def roof(name,x0,h0,x1,h1,colour):
            # Thin sheets run along the ridge. Split into pans running from
            # eave to ridge; each has a narrow axis even on a pitched surface.
            for i in range(40):
                z = -3.9+.2*i
                profile = [(x0,h0-.075),(x1,h1-.075),(x1,h1),(x0,h0)]
                kit.prism(name,profile,.20,(0,0,z),mat(colour),axis="z",bevel=0)
        roof("roof",-6,4.45,-1.80,6,"steel_galv")
        roof("roof",-1.80,6,2.40,4.45,"steel_galv")
        for z in (-3.2,-1.6,0,1.6,3.2):
            for x,h in ((-5.95,4.44),(2.35,4.44)):
                girder("standing_seam",(x,h+.035,z),(-1.8,5.955,z),.035,.07,"concrete_stain",0)
        roof("awning",2.3,4.32,6,3.18,"concrete_stain")
        for z in (-3.82,0,3.82):
            box("awning_post",(.14,3.15,.16),(5.81,1.575,z),"steel_rust")
        box("awning_fascia",(.16,.23,8),(5.90,3.13,0),"steel_rust")
        for x in (-5.91,2.31):
            for i in range(27):
                z = -3.76+i*.29
                box("wall_flute",(.08,4.30,.07),(x,2.24,z),"tank_enamel",0)
        for i in range(29):
            x = -5.83+i*.28
            box("front_flute",(.065,4.28,.08),(x,2.21,3.93),"tank_enamel",0)
        box("door_track",(4.55,.13,.13),(-2.84,3.48,3.934),"steel_rust")
        for x in (-3.86,-1.86):
            box("sliding_leaf",(1.95,3.28,.09),(x,1.68,3.937),"concrete_stain")
        for z in (-2.49,1.93):
            box("shop_sash",(.09,1.24,1.84),(2.35,2.67,z),"steel_rust",.01)
            for dz in (-.44,.44):
                box("shop_glass",(.08,1.04,.78),(2.405,2.68,z+dz),"works_glass",.01)
        for x in (-3.86,-1.86):
            for dz in (-.38,.38):
                box("door_crease",(.10,3.10,.035),(x+dz,1.68,3.981),"tank_enamel",0)
        for z in (-3.75,3.75):
            girder("awning_knee",(5.8,2.3,z),(4.85,3.51,z),.13,.14,"steel_rust",0)
        for x in (-5.39,-4.27,.56,1.45):
            box("lower_patch",(.32,.65,.075),(x,.39,3.957),"oxide_wash",.01)
        box("sign_back",(2.78,.83,.086),(-1.8,4.99,3.937),"steel_rust")
        box("blank_enamel",(2.58,.65,.016),(-1.8,4.99,3.991),"paint_faded")


def place(name, at, yaw=0, hidden=()):
    from w2_dam import place_review
    root = place_review("w2_"+name,*at,hidden=hidden)
    root.rotation_euler.z = math.radians(yaw)
    return root


def abutment(side):
    # Under the road the last bed ends below y=0. The offset shoulders rise
    # above the water and step back from the ledge as in the approach picture.
    rng = random.Random(936+side)
    xs = [-417,-330,-245,-171,-104,-65,-38,-16,-7,8,22,42,68,106,154,204,265,300]
    near = [109,94,81,93,86,85,89,93,93,93,92,88,80,84,94,111,141,160]
    current = -96.3
    for level,depth in enumerate((11,8.5,3.6,9.2,6,3.3,7.4,5.1,8.3,4.6,2.3,9.6,4.4,5.7,4.5,2.6)):
        material = ("rock_rust","rock_red","rock_ochre","rock_red","rock_rust","rock_cream",
                    "rock_red","rock_ochre")[level%8]
        u = min(1,(current+96.3)/94)
        sections = []
        for j,x in enumerate(xs):
            # Offset the opening at high elevations. At the wall both banks
            # touch the ends of the arch, from the toe to the crest.
            edge = near[j]+5*u+rng.uniform(-1.8,1.8)
            if -16<=x<=42:
                edge = min(edge,92.6+.45*u)
            lower = current
            upper = min(current+depth,-.7)
            sections.append([(x,lower,side*(edge-.55)),(x,upper,side*edge),
                             (x,upper,side*238),(x,lower,side*238)])
        for j in range(len(sections)-1):
            loft("review_abutment",sections[j:j+2],material)
        current += depth
    # The road cuts through a saddle. These higher remnants shape its skyline.
    for x,extent,h,z in ((-312,96,18,137),(-204,88,13,127),(-98,75,10,120),
                         (-43,42,8,116),(72,53,12,113),(145,74,17,132),(232,61,12,167)):
        for base,height,colour,shrink in ((-.85,h*.50,"rock_red",0),(h*.49,h*.24,"rock_ochre",3),
                                         (h*.72,h*.27,"rock_red",5)):
            cx = x+.16*shrink
            rings = []
            for y,taper in ((base,0),(base+height,1.9)):
                r = extent/2-shrink-taper
                front = z+shrink+taper
                rings.append([(cx-r,y,side*(front+7)),(cx-r*.64,y,side*front),
                              (cx+r*.74,y,side*(front-3)),(cx+r,y,side*(front+10)),
                              (cx+r*.90,y,side*(front+58)),(cx-r*.84,y,side*(front+54))])
            loft("review_rim_remnant",rings,colour,.18)


def dam_setting():
    place("dam_face",(0,0,0))
    place("water",(-202.8,-4,0))
    place("dam_tower",(-38,-4,12))
    for z in range(98,-82,-20):
        place("crest_block",(0,0,z),hidden=("fx_crack","fx_dust"))
    place("pier",(0,0,-82),hidden=("light_stop_l","light_stop_r"))
    place("leaf",(0,0,-142))
    # Cutaway abutments close the reservoir around the crest's straight slot.
    # The irregular sediment beds belong only to this placement illustration.
    for side in (-1,1):
        abutment(side)
        box("approach_deck",(9,.90,92),(0,-.46,side*203),
            "concrete_old",.05)
    box("entry",(9,.84,61),(0,-.43,127),"concrete_old",.04)
    box("canyon_floor",(720,.8,482),(-60,-96.65,0),"sand",0)
    # Tailrace spreads below four outlets, narrows and turns down the wash.
    tail = []
    for x,z,w in ((16,0,46),(44,-1,51),(67,-3,39),(95,-11,25),
                  (142,-17,19),(191,-13,16),(249,4,20),(301,12,17)):
        tail.extend([(x,-95.9,z-w),(x,-95.9,z+w)])
    mesh("review_tailrace",tail,[(i,i+1,i+3,i+2) for i in range(0,len(tail)-2,2)],"reservoir")
    box("van",(2.5,3.2,5.1),(1.8,1.60,28),"paint_faded",.12)
    kit.no_collision("Review-only assembly of the exported dam scenery and crest mechanic GLBs.")


def quarry_setting():
    place("quarry_bench",(0,0,-22))
    place("crusher",(-22,0,18),-19)
    # The belt runs out from the crusher along the foot of the cut.
    for x in (-12,12,36,60):
        place("conveyor",(x,0,11),90)
    place("silo",(31,0,22),-10)
    place("stockpile",(60,0,21),25)
    place("stockpile",(-48,0,18),-40)
    place("tank",(-67,0,33),16)
    place("shed",(-44,0,35),-10)
    box("review_yard",(190,.8,141),(0,-.42,25),"sand",1.2)
    box("review_road",(190,.25,13.2),(0,.095,85),"asphalt_old",0)
    for z in (79.3,90.7):
        box("edge_stripe",(190,.008,.15),(0,.224,z),"paint_faded",0)
    for x in range(-90,91,12):
        for z in (83.2,86.8):
            box("lane_dash",(4,.008,.13),(x,.224,z),"paint_faded",0)
    box("van",(5.1,3.2,2.5),(19,1.82,88.6),"paint_faded",.12)
    kit.no_collision("Review-only assembly of the quarry scenery and scale witnesses.")


def review_sky(eye, look, label):
    """Vertical photographic matte beyond the set, camera-only, for a single perspective."""
    horizon = bpy.data.materials.new("review_dawn_"+label)
    horizon.use_nodes = True
    nodes = horizon.node_tree.nodes
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(str(Path(__file__).resolve().parents[1]/"inputs/w2-sky-b.png"),
                                     check_existing=True)
    tex.extension = "EXTEND"
    emit = nodes.new("ShaderNodeEmission")
    uv_coordinates = nodes.new("ShaderNodeTexCoord")
    separate = nodes.new("ShaderNodeSeparateXYZ")
    haze = nodes.new("ShaderNodeMapRange")
    haze.inputs["From Min"].default_value = -.12
    haze.inputs["From Max"].default_value = .014
    mix = nodes.new("ShaderNodeMixRGB")
    mix.inputs[1].default_value = (.35,.22,.14,1)
    links = horizon.node_tree.links
    links.new(uv_coordinates.outputs["UV"],separate.inputs[0])
    links.new(separate.outputs["Y"],haze.inputs["Value"])
    links.new(haze.outputs[0],mix.inputs[0])
    links.new(tex.outputs["Color"],mix.inputs[2])
    links.new(mix.outputs[0],emit.inputs["Color"])
    horizon.node_tree.links.new(emit.outputs[0],nodes.get("Material Output").inputs["Surface"])
    dx,dz = look[0]-eye[0],look[2]-eye[2]
    d = math.hypot(dx,dz)
    dx,dz = dx/d,dz/d
    dist = 560
    x,z = eye[0]+dist*dx,eye[2]+dist*dz
    base = -58 if label=="approach" else -12
    pts = [(x+u*dz,y,z-u*dx) for u,y in ((-670,base-450),(670,base-450),
                                          (670,base+530),(-670,base+530))]
    card = mesh("review_backdrop",pts,[(0,1,2,3)],"sand")
    card.data.materials[0] = horizon
    uv = card.data.uv_layers.new()
    for loop in card.data.loops:
        uv.data[loop.index].uv = ((0,1,1,0)[loop.vertex_index], (pts[loop.vertex_index][1]-base)/530)
    card.visible_shadow = card.visible_diffuse = card.visible_glossy = False
    return card


def location_views(approach, approach_look, roof, roof_look, *, along_x=False):
    """Keep perspective cameras at the specified world stations independent of set extents."""
    sky1 = review_sky(approach,approach_look,"approach")
    sky2 = review_sky(roof,roof_look,"roof")
    x,y,z = roof
    sizes = (5.1,.13,2.5) if along_x else (2.5,.13,6.8)
    lid = box("trailer_roof",sizes,(x,y-1.685,z),"paint_faded",.045)

    def choose(scene,*args):
        cam = scene.camera
        persp = cam.data.type=="PERSP"
        player = persp and cam.data.lens==18
        sky1.hide_render = player or not persp
        sky2.hide_render = not player
        lid.hide_render = not player
        if persp and not player:
            cam.location = kit.g(*approach)
            cam.rotation_euler = (kit.g(*approach_look)-cam.location).to_track_quat("-Z","Y").to_euler()
    bpy.app.handlers.render_pre.append(choose)
