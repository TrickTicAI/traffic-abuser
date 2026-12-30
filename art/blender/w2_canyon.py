"""Dry Run's bedding planes, jointed sandstone slabs and review witnesses.

All dimensions and all profiles below are in Godot metres. The ends of each
24 m course are slices through one continuous bed. An end has neither a
receding bevel nor a change in tint, regardless of the module it abuts.
"""
import math
import random

import bpy
import kit
from mathutils import Matrix


PALETTE = {
    "rock_red": ((.62, .25, .16), .9),
    "rock_rust": ((.45, .17, .11), .9),
    "rock_ochre": ((.76, .47, .24), .9),
    "rock_cream": ((.86, .72, .55), .85),
    "sand": ((.80, .52, .30), 1.0),
    "concrete_old": ((.66, .62, .56), .85),
    "concrete_stain": ((.45, .42, .39), .9),
    "dispatch_charcoal": ((.10, .11, .13), .5),
    "dispatch_yellow": ((.95, .70, .08), .5),
}


def mat(key):
    rgb, rough = PALETTE[key]
    return kit.mat(key, rgb, rough)


def solid_box(name, x0, x1, y0, y1, z0, z1, material, bevel=.04):
    size = (x1-x0, y1-y0, z1-z0)
    mid = ((x1+x0)/2, (y1+y0)/2, (z1+z0)/2)
    kit.box(name, size, mid, material, bevel)
    kit.hull_box(name, size, mid)


def stone_material(key):
    material = mat(key)
    # The glTF stores the exact shared pigment and a per-vertex weathering
    # multiplier. No texture or extra draw call for the bedding shadows.
    nodes = material.node_tree.nodes
    if not nodes.get("Sandstone weathering"):
        vc = nodes.new("ShaderNodeVertexColor")
        vc.layer_name = "weathering"
        mix = nodes.new("ShaderNodeMix")
        mix.name = "Sandstone weathering"
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs[0].default_value = 1
        bsdf = nodes["Principled BSDF"]
        # The glTF exporter recognizes the Color Mix node and writes its
        # constant as baseColorFactor and its attribute as COLOR_0.
        sockets = {socket.identifier:socket for socket in mix.inputs}
        sockets["A_Color"].default_value = bsdf.inputs["Base Color"].default_value
        material.node_tree.links.new(vc.outputs["Color"], sockets["B_Color"])
        result = next(socket for socket in mix.outputs if socket.identifier=="Result_Color")
        material.node_tree.links.new(result,bsdf.inputs["Base Color"])
    return material


def stone(name, bounds, color, seed, *, hull=True, seam=(), relief=None):
    """A block with a split face and a chipped upper and lower arris.

    Folded, flat facets run the length of the bed. Bounds describe the
    contact block. Fine changes in fracture angle stay inside that envelope.
    A free rock can lose much larger flakes from its outside corners.
    """
    x0,x1,y0,y1,z0,z1 = bounds
    w,h,d = x1-x0,y1-y0,z1-z0
    rng = random.Random(seed)
    relief = (.105 if hull else .48) if relief is None else relief
    c = min(relief if not hull else min(relief,.061), w*.14, d*.14)
    # Fracture faces are wide across the grain and very shallow into the
    # road-facing contact plane. Above reach, entire corners can shear away.
    chipped = hull is False and (relief > .2)
    f = rng.uniform(.10,.28) if chipped else min(.045/d,.06)
    t = rng.uniform(.12,.32) if chipped else min(.045/w,.06)
    footprint = [(t,0),(1-t*.65,0),(1,f*.9),(1,1-f),(1-t,1),
                 (t*1.3,1),(0,1-f*1.4),(0,f)]
    if seam:
        footprint = [(0 if u<.5 else 1,v) if
                     (v==0 and -1 in seam) or (v==1 and 1 in seam) else (u,v)
                     for u,v in footprint]
    pts, tones = [], []
    for level in range(4):
        for j,(u,v) in enumerate(footprint):
            end = (v == 0 and -1 in seam) or (v == 1 and 1 in seam)
            inset = c*(rng.uniform(.48,1.0) if level in (0,3) else rng.uniform(0,.13))
            if level == 2:
                inset = 0
            edge = 1 if u<.5 else -1
            x = x0+u*w+edge*inset
            z = z0+v*d+(0 if end else (1 if v<.5 else -1)*inset)
            y = (y0,y0+h*rng.uniform(.08,.22),y1-h*rng.uniform(.09,.27),y1)[level]
            if end:
                x = x0+u*w+edge*(min(.10,relief)*.7 if level in (0,3) else 0)
                y = (y0,y0+h*.14,y1-h*.17,y1)[level]
            pts.append(kit.g(x,y,z))
            tones.append((.84,.97,1,.96)[level]*(1 if end else rng.uniform(.87,1.05)))
    n = len(footprint)
    faces = [tuple(range(n)), tuple(reversed(range(3*n,4*n)))]
    for row in range(3):
        for j in range(n):
            a = row*n+j
            b = row*n+(j+1)%n
            faces.append((b,a,a+n,b+n))
    me = bpy.data.meshes.new(name)
    me.from_pydata(pts, [], faces)
    me.update()
    material = stone_material(color)
    attr = me.color_attributes.new(name="weathering", type="BYTE_COLOR", domain="POINT")
    for j,(entry,value) in enumerate(zip(attr.data,tones)):
        lower = j//n < 2
        entry.color = (min(1,value*(.89 if lower else 1)),min(1,value*.96),
                       min(1,value*(1.06 if lower else .95)),1)
    kit._obj(name, me, material, 0)
    if hull:
        kit.hull_box(name, (w,h,d), ((x0+x1)/2,(y0+y1)/2,(z0+z1)/2))



def fracture(name, bounds, side, color, seed, *, large=True):
    """A flaked face, a branching vertical fissure and the cross-bed it cuts.

    Each convex flake has a broken perimeter in its face plane, with a low
    ridge facing the sun. All relief stays within 9 cm of its contact block.
    """
    x0,x1,y0,y1,z0,z1 = bounds
    rng = random.Random(seed)
    if side in ("left","right"):
        start,end = z0,z1
        plane = x0 if side=="left" else x1
    else:
        start,end = x0,x1
        plane = z0 if side=="rear" else z1
    sign = -1 if side in ("left","rear") else 1
    length, height = end-start, y1-y0
    def point(u,v,relief):
        a = start+u*length
        b = y0+v*height
        face = plane+sign*relief
        return kit.g(face,b,a) if side in ("left","right") else kit.g(a,b,face)

    verts, faces, tones = [], [], []
    def polygon(corners, tone):
        index = len(verts)
        for corner in corners:
            verts.append(point(*corner))
            tones.append(tone* rng.uniform(.94,1.04))
        poly = list(range(index,len(verts)))
        normal = (verts[index+1]-verts[index]).cross(verts[index+2]-verts[index])
        outward = kit.g(sign,0,0) if side in ("left","right") else kit.g(0,0,sign)
        if normal.dot(outward)<0:
            poly.reverse()
        faces.append(poly)

    # Large stains diffuse through the slab, while the break itself remains
    # angular. Each lens pinches out before an exposed block end.
    # Fine depositional lines taper to a point where a younger bed cuts
    # them off. Their positions vary by ledge; the strong vertical joint is
    # reserved for selected stones and never repeats on every face.
    joint = rng.uniform(.32,.70)
    lean = rng.uniform(-.21,.17)
    # The main split cuts obliquely through an older inclined bedding lens.
    if large:
        polygon([(.035,.26,.005),(.24,.34,.016),(.66,.44,.016),(.96,.60,.007),
                 (.71,.43,.022),(.29,.28,.019)],.76)
        polygon([(.06,.25,.011),(.39,.34,.013),(.64,.405,.008),(.42,.32,.012)],1.08)
        polygon([(joint+lean*.50,.47,.02),(joint+lean*.17,.83,.023),
                 (joint,.98,.010),(joint+.12,.85,.009),(joint+.21,.32,.009)],.88)
    for row in range(3 if large else 1):
        a = rng.uniform(.02,.29)
        b = rng.uniform(.54,.98)
        y = rng.uniform(.10,.35) if row<2 else rng.uniform(.68,.83)
        dip = rng.uniform(-.065,.085)
        polygon([(a,y,.045),(a+(b-a)*.37,y+dip*.7,.05),(b,y+dip,.044),
                 (a+(b-a)*.68,y+dip*.64-.018,.049),(a+(b-a)*.22,y-.008,.048)],
                rng.uniform(.56,.82))
    # A pinched joint, dark at the base, opens onto a chipped sun-facing lip.
    if seed%3==0:
        polygon([(joint,.975,.037),(joint-.025,.82,.04),(joint+lean*.50-.015,.47,.04),
             (joint+lean*.63,.37,.04),(joint+lean-.015,.08,.04),
             (joint+lean+.025,.065,.04),(joint+lean*.5+.012,.48,.04)],.46)
    if seed%3==0:
        polygon([(joint+lean+.04,.09,.035),(joint+lean*.5+.015,.47,.041),
             (joint+lean*.30+.017,.60,.023),(joint+lean*.4+.07,.36,.016)],1.06)
    if large and seed%3==0:
        polygon([(.20,.76,.017),(.44,.75,.015),(.84,.84,.005),(.60,.77,.021)],.72)
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts,[],faces)
    me.update()
    attr = me.color_attributes.new(name="weathering",type="BYTE_COLOR",domain="POINT")
    for entry,tone in zip(attr.data,tones):
        entry.color = (min(1,tone),min(1,tone),min(1,tone),1)
    kit._obj(name,me,stone_material(color),0)


def tilted_flag(name, bounds, color, seed, angle):
    """One substantial detached slab, its drawn and contact blocks tilted together."""
    center = kit.g(*[(bounds[i]+bounds[i+1])/2 for i in (0,2,4)])
    start = len(kit.parts)
    stone(name,bounds,color,seed)
    fracture(name+"_scar",bounds,"left",color,seed)
    tilt = Matrix.Translation(center) @ Matrix.Rotation(math.radians(angle),4,"X") @ Matrix.Translation(-center)
    for obj in kit.parts[start:]:
        obj.data.transform(tilt)
    kit.hull["shapes"][-1]["rot_x_deg"] = angle


# Top elevation, pigment and face setback at a module joint.
BEDS = [(3.6,"rock_rust",0), (5.4,"rock_ochre",.7), (10.5,"rock_red",1.65),
        (12,"rock_cream",.8), (16.8,"rock_red",2.85), (19.0,"rock_ochre",1.6),
        (24,"rock_rust",3.45), (29.3,"rock_red",4.2), (30.9,"rock_cream",3.45),
        (36,"rock_red",5.15)]


def wall(seed, low=False):
    rng = random.Random(seed)
    y0 = 0
    # Principal near-vertical joint, with occasional break-off at a ledge.
    # Large stains diffuse through the slab, while the break itself remains
    # angular. Each lens pinches out before an exposed block end.
    # Fine depositional lines taper to a point where a younger bed cuts
    # them off. Their positions vary by ledge; the strong vertical joint is
    # reserved for selected stones and never repeats on every face.
    joint = rng.uniform(-5.1,4.8)
    for i,(y1,color,x) in enumerate(BEDS):
        shift = math.sin(i*.72+seed)*1.15
        split = joint + shift
        stops = [-12, rng.uniform(-10,-7), split, rng.uniform(6.8,10.5), 12]
        for k,(z0,z1) in enumerate(zip(stops,stops[1:])):
            end = (-1,) if k==0 else (1,) if k==3 else ()
            front = x if end else max(0, x+rng.uniform(-1.2,1.5))
            bounds = (front,10,y0,y1,z0,z1)
            pigment = color
            if not end and i in (1,3,5,8) and (seed+i+k)%3==0:
                pigment = "rock_ochre" if color=="rock_cream" else "rock_red"
            stone(f"bed_{i}_{k}", bounds, pigment,
                  seed*100+i*4+k, hull=y0<24, seam=end,
                  relief=.105 if y0<24 else .44)
            scar = (max(front,.052),10,y0,y1,z0,z1)
            fracture(f"split_{i}_{k}",scar,"left",pigment,seed*71+i*7+k)
        # A broken flag hinges into the cliff at one end and casts a long
        # wedge of shade across the bed below. No plate touches a tile end.
        if i in (1,3,5,7) and not (low and i==3):
            zc = rng.uniform(-4,3)
            zhalf = rng.uniform(3.5,6.4)
            front = max(.12, x-1.1)
            bounds = (front, x+2.0, y1-.85,y1+.06,zc-zhalf,zc+zhalf)
            if i < 7:
                tilted_flag(f"detached_flag_{i}",bounds,color,seed+i,rng.choice([-7,8]))
            else:
                stone("caprock_lens",bounds,color,seed+i,hull=False)
        if low and y1 == 12:
            break
        y0 = y1
    # A rooted sandstone fin crosses the regular marker beds. The tilted
    # fracture remains continuous through several rock courses, as it does
    # on the left of the key picture. A/B/C break away at different heights.
    zbase,tilt = {11:(-3.3,7),54:(3.1,-11),93:(-.8,-6)}[seed]
    height = 12 if low else {11:24,54:18,93:22}[seed]
    sections = [(1.0,4.7,"rock_rust"),(4.6,6.2,"rock_ochre"),(6.1,11.2,"rock_red"),
                (11.05,15.6,"rock_red"),(15.5,17.2,"rock_ochre"),(17.05,height,"rock_red")]
    for j,(yb,yt,pigment) in enumerate(sections):
        if yb >= height or yt <= yb:
            continue
        yt=min(yt,height-.8)
        if yt-yb<1.2:
            continue
        z = zbase+(yb-1)*math.tan(math.radians(tilt))
        span = max(1.6,4.4-.115*yb)
        face = .12+.080*yb
        bounds = (face,face+2.9,yb,yt,z-span,z+span)
        tilted_flag(f"jointed_buttress_{j}",bounds,pigment,seed*10+j,-tilt)
    if low:
        return
    kit.out_of_reach("The highest kick reaches 22 m. The upper cliff is scenery.",24)


def rim():
    kit.no_collision("Rim cap mounted at 36 m above the canyon floor.")
    for i,(bottom,top,front,color) in enumerate([(0,2.3,5.05,"rock_rust"),
                                                (2.3,3.9,4.6,"rock_ochre")]):
        for j,(a,b) in enumerate([(-12,-6.4),(-6.4,4.7),(4.7,12)]):
            stone(f"cap_bed_{i}_{j}",(front,10,bottom,top,a,b),color,
                  38+i*3+j,hull=False,seam=(-1,) if j==0 else (1,) if j==2 else ())
    for i,(z0,z1,front,hi) in enumerate([(-12,-8.3,5.8,5.9),(-8.4,-3,5.2,6.7),
                                          (-3.2,3.8,5.65,7.5),(3.4,7.9,6.8,5.0),
                                          (7.8,12,5.8,5.9)]):
        stone(f"rim_tooth_{i}",(front,9.9,3.8,hi,z0,z1),"rock_red",68+i,
              hull=False,seam=(-1,) if i==0 else (1,) if i==4 else ())
        fracture(f"tooth_fracture_{i}",(front,9.9,3.8,hi,z0,z1),"left","rock_red",811+i)
    for i,(x,y,z,w,h,d) in enumerate([(7.4,7.45,.4,2.1,.55,2.8),(6.2,6.65,-6,.9,.56,1.3)]):
        stone(f"loose_flag_{i}",(x,x+w,y,y+h,z,z+d),"rock_ochre",73+i,hull=False)
    for x,y,z in [(8.2,5.85,9.7),(7.3,4.96,6.3)]:
        for i in range(7):
            a = math.tau*i/7
            kit.box("dry_stem",(.055,.44,.055),(x+math.cos(a)*.15,y+.18,z+math.sin(a)*.15),
                    kit.mat("rim_scrub","907148",.98),.014,
                    rot=(math.sin(a)*.67,0,-math.cos(a)*.67))


def witness(x=-6.6, z=5, height=0):
    sun = bpy.data.lights.new("sandstone raking light","SUN")
    sun.color = (1,.82,.65)
    sun.energy = 2.5
    sun.angle = math.radians(5)
    lamp = bpy.data.objects.new("sandstone raking light",sun)
    bpy.context.collection.objects.link(lamp)
    lamp.rotation_euler = kit.g(.84,-.64,-.66).to_track_quat("-Z","Y").to_euler()
    road = kit.mat("review_road","9B9489",.94)
    kit.box("road_witness",(6.4,.18,18),(x,height-.09,z),road,0)
    kit.box("van_witness",(2.5,3.2,5.1),(x,height+1.6,z),
            kit.mat("review_van","84929C",.67),.09)


def rim_context():
    # Mount the cap on its actual support so the roof camera sees a skyline.
    wall(54)
    support = kit.finish("review_support")
    support.location = kit.g(0,-36,0)
    kit.hull["shapes"].clear()
    witness(-10,7,-36)


def paint_band(x0,x1,z0,z1):
    """Diagonal hazard paint wraps around four sides of the waist stratum."""
    solid_box("painted_bed",x0,x1,6,8,z0,z1,mat("dispatch_charcoal"),.035)
    for axis, start, end, face, sign in [
        ("x",z0,z1,x0,-1),("x",z0,z1,x1,1),("z",x0,x1,z0,-1),("z",x0,x1,z1,1)
    ]:
        pitch, width, run = 2.4, 1.12, .96
        for i in range(-1,math.ceil((end-start)/pitch)):
            low = start + i*pitch
            # Clip the oblique ends at each corner of the pillar.
            poly = [(low,6.05),(low+width,6.05),(low+width+run,7.95),(low+run,7.95)]
            for limit,keep in [(start,1),(end,-1)]:
                cut = []
                for a,b in zip(poly,poly[1:]+poly[:1]):
                    aa,bb = keep*(a[0]-limit)>=0,keep*(b[0]-limit)>=0
                    if aa:
                        cut.append(a)
                    if aa != bb:
                        t=(limit-a[0])/(b[0]-a[0])
                        cut.append((limit,a[1]+t*(b[1]-a[1])))
                poly = cut
            if len(poly) >= 3:
                at = (face+sign*.005,0,0) if axis=="x" else (0,0,face+sign*.005)
                kit.prism("caution_paint",poly,.008,at,mat("dispatch_yellow"),axis,0)


def gate():
    kit.out_of_reach("The finish volume reaches 30 m. The crown rises above it.",30)
    beds = [(0,3.8,"rock_rust",0,16,6), (3.8,6,"rock_ochre",.12,15.6,5.8),
            (8,13,"rock_red",.1,16,6), (13,14.5,"rock_cream",.18,15.55,5.75),
            (14.5,20,"rock_red",.32,15.9,5.6), (20,24,"rock_rust",.14,15.2,5.85),
            (24,25.8,"rock_ochre",.02,15.9,5.94), (25.8,30,"rock_red",.27,14.5,5.4),
            (30,35.5,"rock_rust",1.6,14.5,5.1), (35.5,37.5,"rock_cream",1.1,14.8,5.3),
            (37.5,43,"rock_red",2.1,13.8,4.6), (43,48,"rock_red",2.8,12.9,4.1),
            (48,50,"rock_ochre",3.2,13.1,4.4), (50,55.4,"rock_rust",4,11.6,3.9),
            (55.4,60,"rock_red",4.6,11.8,3.4)]
    for i,(y0,y1,color,x0,x1,r) in enumerate(beds):
        if y0>=43:
            x1 -= 2.3
            x0 -= 1.7
        stone(f"gate_course_{i}",(x0,x1,y0,y1,-r,r),color,900+i,hull=y0<30)
        if r < 5.948:
            fracture(f"gate_scar_{i}",(x0,x1,y0,y1,-r,r),"front",color,904+i)
        if y0 < 30:
            fracture(f"gate_back_{i}",(x0,x1,y0,y1,-r+.052,r),"rear",color,915+i)
        fracture(f"inner_split_{i}",(max(.052,x0),x1,y0,y1,-r,r),"left",color,623+i)
    # Seat the outer tooth in the last reachable course. Its foot covers
    # the exact y=30 contact even after Godot quantizes imported vertices.
    stone("tooth_foot",(10.9,15.92,26.8,30,1.34,5.83),"rock_red",358)
    for i,(x0,x1,z0,z1,bot,top,col) in enumerate([
            (11.2,15.9,1.5,5.8,30.0,35.5,"rock_red"),
            (11.6,15.5,1.9,5.8,35.5,42.2,"rock_red"),
            (11.7,15.1,2.3,5.5,42.2,47.9,"rock_ochre"),
            (11.97,14.75,2.75,5.25,47.9,52.6,"rock_red")]):
        stone(f"split_shoulder_{i}",(x0,x1,bot,top,z0,z1),col,360+i,hull=False,relief=.64)
    paint_band(.06,15.85,-5.9,5.9)


def rock_step():
    kit.hull_box("terrace_drop",(1.2,8.2,12),(.6,-4.4,0))
    for i,(bot,top,color) in enumerate([(-8.5,-5.8,"rock_rust"),(-5.8,-4.1,"rock_ochre"),
                                       (-4.1,-.97,"rock_red")]):
        for k,(a,b) in enumerate([(-6,-1.8+i*.63),(-1.8+i*.63,6)]):
            stone(f"step_bed_{i}_{k}",(.055,1.14,bot,top,a,b),color,204+i*2+k,
                  hull=False,seam=(-1,) if k==0 else (1,),relief=.065)
            for face in ("right","left"):
                fracture(f"step_scar_{face}_{i}_{k}",(.055,1.14,bot,top,a,b),face,color,441+i*2+k)
    beam = [(.01,-.3),(1.2,-.3),(1.2,-.48),(1.125,-.52),(1.125,-.84),
            (1.18,-.87),(1.18,-.97),(.02,-.97),(.02,-.52),(0,-.49)]
    kit.prism("concrete_edge_beam",beam,12,(0,0,0),mat("concrete_old"),"z",0)
    for i,z in enumerate((-4.6,-.85,3.6)):
        kit.prism("drip_stain",[(z,-.50),(z+.12,-.52),(z+.08,-.83),(z+.03,-.74)],
                  .009,(1.127,0,0),mat("concrete_stain"),"x",0)


def cut_wall():
    for i,(y0,y1,color,x) in enumerate([(0,3.2,"rock_rust",3.01),(3.2,4.8,"rock_ochre",3.05),
                                     (4.8,10.6,"rock_red",3),(10.6,12.1,"rock_cream",3.13),
                                     (12.1,16,"rock_red",3.07)]):
        for k,(a,b) in enumerate([(-6,-2.5+i*.8),(-2.5+i*.8,6)]):
            stone(f"blast_bed_{i}_{k}",(x,6,y0,y1,a,b),color,440+i*2+k,
                  seam=(-1,) if k==0 else (1,))
            fracture(f"blast_scar_{i}_{k}",(x,6,y0,y1,a,b),"left",color,422+i+k,large=False)
    # Half-round witness marks from the three drill fans. Backed by the
    # intact face, open toward the road, each has a sun and a shadow cheek.
    for i,z in enumerate((-4.65,-3.1,-1.62,1.36,3.03,4.49)):
        start = (2.7,4.1,3.3,6.1,5.25,4.8)[i]
        for a,b,x,ink in [(3.2,4.8,3.05,"rock_rust"),(4.8,10.6,3,"rock_rust"),
                           (10.6,12.1,3.13,"rock_ochre"),(12.1,15.75,3.07,"rock_rust")]:
            y0,y1 = max(a,start)+.12,b-.14
            if y1<=y0:
                continue
            z0,z1 = z+.018*y0,z+.018*y1
            # V-shaped split, one side warm, one side dark. Both stay
            # within 3.5 cm of the blasted wall's measured contact face.
            outline = [(z0-.042,y0+.09),(z0+.058,y0),(z1+.06,y1),(z1-.04,y1-.025)]
            obj = kit.prism("half_cast",outline,.018,(x-.018,0,0),mat(ink),"x",0)
            attr = obj.data.color_attributes.new(name="weathering",type="BYTE_COLOR",domain="POINT")
            for entry in attr.data:
                entry.color = (.65,.61,.60,1)
    for i,(a,b,x,y) in enumerate([(-5.4,-3.6,2.35,.72),(-4.3,-2.9,2.04,.43),
                                  (-1.8,1.8,1.8,.84),(.2,2.9,2.5,1.44),(3.2,5.6,2.1,.51)]):
        fallen(f"scree_{i}",(x,3.5,0,y,a,b),"rock_ochre" if i==2 else "rock_red",552+i)


def fallen(name, bounds, pigment, seed):
    """Tumbled sandstone with two broken ends and a long inclined upper face.

    A polygon in x/y describes the actual fracture. Thin horizontal slices
    of that same polygon give the requested stepped *box* contacts. End
    chips are at most 6 cm deep and the slices are at most 10 cm tall.
    """
    x0,x1,y0,y1,z0,z1 = bounds
    w,h = x1-x0,y1-y0
    rng = random.Random(seed)
    profile = [(0,.17),(.18,0),(.79,.035),(1,.25),(.87,.72),
               (rng.uniform(.43,.72),1),(.17,rng.uniform(.67,.93))]
    outline = [(x0+w*u,y0+h*v) for u,v in profile]
    cx,cy = (x0+x1)/2,(y0+y1)/2
    vertices, tones = [], []
    for depth,scale in [(z0,.72),(z0+.055,1),(z1-.055,1),(z1,.74)]:
        slide = rng.uniform(-.06,.06)*w if scale<1 else 0
        for x,y in outline:
            vertices.append(kit.g(cx+(x-cx)*scale+slide,cy+(y-cy)*scale,depth))
            tones.append(rng.uniform(.70,.88)+.10*(y-y0)/h)
    n=len(outline)
    faces = [tuple(reversed(range(n))),tuple(range(3*n,4*n))]
    for row in range(3):
        for j in range(n):
            a,b = row*n+j,row*n+(j+1)%n
            faces.append((a,b,b+n,a+n))
    me = bpy.data.meshes.new(name)
    me.from_pydata(vertices,[],faces)
    me.update()
    attr = me.color_attributes.new(name="weathering",type="BYTE_COLOR",domain="POINT")
    for entry,tone in zip(attr.data,tones):
        entry.color=(tone,tone*.96,tone*.92,1)
    kit._obj(name,me,stone_material(pigment),0)
    count = math.ceil(h/.10)
    for j in range(count):
        low,high = y0+j*h/count,y0+(j+1)*h/count
        xs = [x for x,y in outline if low<=y<=high]
        for a,b in zip(outline,outline[1:]+outline[:1]):
            for y in (low,high):
                if min(a[1],b[1])<=y<=max(a[1],b[1]) and a[1]!=b[1]:
                    xs.append(a[0]+(y-a[1])*(b[0]-a[0])/(b[1]-a[1]))
        left,right = min(xs),max(xs)
        kit.hull_box(f"{name}_{j}",(right-left,high-low,z1-z0),
                     ((left+right)/2,(low+high)/2,(z0+z1)/2))


def talus():
    # The long dimension follows the road. The highest stones lean into +x.
    for i,(x0,x1,a,b,y,color) in enumerate([
        (-3,-.7,-5.8,-2.7,.55,"sand"),(-2.3,.9,-3.2,.8,1.2,"rock_red"),
        (-2.9,-.3,1.5,3.7,.65,"rock_ochre"),(-2,1.4,3.1,6.3,1.1,"rock_rust"),
        (-.7,2.5,-7,-3.3,1.65,"rock_red"),(0,3,-3.75,.55,2.4,"rock_rust"),
        (-.25,2.8,.6,3.5,1.85,"rock_red"),(.7,3,3.2,7,2.13,"rock_ochre"),
        (1.5,3,-2.6,-.3,3,"rock_ochre")]):
        fallen(f"fall_block_{i}",(x0,x1,0,y,a,b),color,380+i)

    for i,(x,z,y,w,d) in enumerate([(-2.5,-4.1,.53,.72,1.07),(-1.74,4.17,1.09,.95,1.64),
                                     (-2.15,.79,0,.85,1.6),(-.7,5.1,1.08,1.03,1.3),
                                     (-1.15,-5.1,0,.83,1.46),(.62,1.62,1.81,.77,1.17)]):
        tilted_flag(f"thin_spall_{i}",(x,x+w,y+.13,y+.34,z,z+d),"rock_ochre" if i%3==0 else "rock_red",
                    773+i,(-1)**i*8)


def spire():
    kit.no_collision("Freestanding needle on the canyon floor, outside the viaduct.")
    for i,(bottom,top,x0,x1,z0,z1,col) in enumerate([
        (0,3.6,-4.5,4.5,-4.5,4.5,"rock_rust"),(3.6,6.2,-3.9,4.2,-3.95,4.1,"rock_red"),
        (6.2,7.7,-3.5,4.2,-3.5,4.2,"rock_ochre"),(7.7,12.9,-2.9,3.55,-3.1,3.1,"rock_red"),
        (12.9,14.4,-2.65,3.72,-2.8,3.35,"rock_cream"),(14.4,19.7,-2.1,3.1,-2.4,2.85,"rock_red"),
        (19.7,23.2,-1.7,2.6,-1.65,2.3,"rock_rust"),(23.2,24.8,-1.73,2.76,-1.72,2.55,"rock_ochre"),
        (24.8,28,-1.1,2.5,-1.32,1.85,"rock_red")]):
        if i>=5:
            x1-=.75
            z1-=.35
        stone(f"spire_bed_{i}",(x0,x1,bottom,top,z0,z1),col,665+i,hull=False)


    for i,(x0,x1,z0,z1,y0,y1,col) in enumerate([
            (-3.6,-1.05,.1,3.52,3.5,10.7,"rock_red"),(-3.6,-1.4,.6,3.6,10.7,13.6,"rock_ochre"),
            (-3.45,-1.59,.78,3.33,13.6,19.2,"rock_red"),(-3.36,-2.02,1.07,3.02,19.2,21.8,"rock_rust")]):
        stone(f"splinter_{i}",(x0,x1,y0,y1,z0,z1),col,475+i,hull=False,relief=.46)


    stone("summit_flag",(-1.64,1.87,26.94,27.64,-1.43,1.82),
          "rock_ochre",890,hull=False,relief=.31)


def solid_profile(name, outline, front, back, material):
    center = (back+front)*.5
    depth = front-back
    obj = kit.prism(name,outline,depth,(0,0,center),material,"z",0)
    if material.name.startswith("rock_"):
        attr = obj.data.color_attributes.new(name="weathering",type="BYTE_COLOR",domain="POINT")
        for entry in attr.data:
            entry.color = (1,1,1,1)
    kit.hull_prism(name,outline,depth,center,"z")


def portal(lanes):
    half = (3.6*lanes+2.4+1.2)/2
    # Vertical cheeks and a low segmental vault. Crown y=8, outside skin y=9.1.
    curve = [(-1,5.65),(-.91,6.63),(-.7,7.43),(-.38,7.89),(0,8),
             (.38,7.89),(.7,7.43),(.91,6.63),(1,5.65)]
    inside = [(u*half,y) for u,y in curve]
    outer = [(u*(half+1.12),y+1.1-.45*abs(u)**2) for u,y in curve]
    shell = mat("concrete_old")
    for s in (-1,1):
        jamb = sorted((s*half,s*(half+1.12)))
        solid_profile("cast_jamb_"+str(s),[(jamb[0],0),(jamb[1],0),
                      (jamb[1],5.65+(.65 if s==1 else 0)),
                      (jamb[0],5.65+(.65 if s==-1 else 0))],-.18,-2,shell)
    for i,(a,b) in enumerate(zip(inside,inside[1:])):
        solid_profile(f"ring_{i}",[a,b,outer[i+1],outer[i]],-.18,-2,shell)
    # Horizontal sandstone beds sit behind the concrete lip. The spandrels
    # fill the curved shoulders between the outer arch and the straight bed.
    for i,(a,b) in enumerate(zip(outer,outer[1:])):
        solid_profile(f"spandrel_{i}",[a,b,(b[0],9.4),(a[0],9.4)],-.7,-5.7,mat("rock_red"))
    for i,(y0,y1,color) in enumerate([(0,3.8,"rock_rust"),(3.8,6.35,"rock_ochre"),
                                      (6.35,9.4,"rock_red"),(9.4,13.8,"rock_red"),
                                      (13.8,15.3,"rock_cream"),(15.3,20,"rock_red")]):
        split = half+1.12 if y0<9.4 else -.6+i*.73
        intervals = [(-15,-split),(split,15)] if y0<9.4 else [(-15,split),(split,15)]
        for k,(x0,x1) in enumerate(intervals):
            if i==5:
                x0+=1.25 if k==0 else .18
                x1-=1.28 if k==0 else .95
                y1=18.38 if k==0 else 20
            front = (-.9,-.52,-.83,-.67,-.34,-1.15)[i]
            stone(f"bluff_{i}_{k}",(x0,x1,y0,y1,-6.2,front),color,511+i*2+k)
            fracture(f"portal_scar_{i}_{k}",(x0,x1,y0,y1,-6.2,front),
                     "front",color,607+i*2+k)
    # Collapse has broken the crown into two lower shoulders. One narrow
    # outer rib extends to the datum at each side; the bluff is 30 m wide.
    # The cheeks around the mouth stay massive enough to suggest a cutting.
    for i,(x0,x1,y0,y1,front,col) in enumerate([
        (-15,-12.8,0,5.6,-.27,"rock_rust"),(-14.7,-12.3,5.6,10.4,-.30,"rock_red"),
        (-14.4,-11.9,10.4,12.1,-.35,"rock_ochre"),(11.7,15,0,7.6,-.22,"rock_red"),
        (11.4,14.8,7.6,12.2,-.28,"rock_red")]):
        stone(f"shoulder_{i}",(x0,x1,y0,y1,-3.0,front),col,842+i)
    for i,(x0,x1,y0,y1,front) in enumerate([
            (-13.5,-7.8,17.4,19.25,-.82),(-7.9,-1.35,17.5,18.8,-.59),
            (4.9,12.5,14.65,16.2,-.41)]):
        stone(f"brow_{i}",(x0,x1,y0,y1,-4.8,front),"rock_red",731+i)
    # Projecting keystone and spring blocks throw a shadow around the ring.
    solid_profile("crown_key",[(-.66,8.0),(.66,8.0),(.84,9.25),(-.84,9.25)],
                  0,-.4,mat("concrete_old"))
    for side in (-1,1):
        x0,x1=sorted((side*half,side*(half+1.32)))
        solid_box("spring_block_"+str(side),x0,x1,5.25,5.65,-1.5,0,shell,.03)
    # The tunnel remains passable in both directions. The bore progressively
    # loses all reflected light after the projecting portal lip.
    for j,(front,back,tone) in enumerate([(-2,-7,"504849"),(-7,-15,"2C292B"),(-15,-24,"141318")]):
        lining = kit.mat(f"bore_recess_{j}",tone,.99)
        for s in (-1,1):
            x = sorted((s*half,s*(half+.7)))
            solid_box(f"lining_{j}_{s}",*x,0,5.65,back,front,lining,0)
        for i,(a,b) in enumerate(zip(inside,inside[1:])):
            solid_profile(f"vault_{j}_{i}",[a,b,(b[0],b[1]+.7),(a[0],a[1]+.7)],
                          front,back,lining)
    # An unlit optical stop makes trains of arriving trucks emerge from
    # darkness. It has no contact shape. Hide its named mesh if extending
    # a lit or traversable route beyond the 24 m scenic bore.
    shadow = kit.mat("bore_shadow","08070B",1.0)
    outline = [(-half,0),(half,0),*reversed(inside)]
    with kit.looks_only():
        kit.prism("rear_blackout",outline,.012,(0,0,-23.99),shadow,"z",0)


def portal_witness(lanes):
    witness(-3.15,8)
    width = lanes*3.6+2.4
    kit.box("approach_and_bore",(width,.20,54),(0,-.12,2),
            kit.mat("review_road","9B9489",.94),0)
