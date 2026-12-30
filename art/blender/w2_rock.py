"""Dry Run's retaining works, sandstone falls and Dispatch release plant.

Coordinates and all dimensions in this module use the Godot model frame.
"""
import math
import random

import bpy
from mathutils import Vector
from mathutils.geometry import closest_point_on_tri

import kit


PALETTE = {
    "rock_red": ((.62, .25, .16), .9),
    "rock_rust": ((.45, .17, .11), .9),
    "rock_ochre": ((.76, .47, .24), .9),
    "rock_cream": ((.86, .72, .55), .85),
    "sand": ((.80, .52, .30), 1),
    "concrete_old": ((.66, .62, .56), .85),
    "concrete_stain": ((.45, .42, .39), .9),
    "paint_faded": ((.82, .78, .70), .8),
    "steel_galv": ((.60, .61, .62), .45),
    "steel_rust": ((.48, .24, .13), .8),
    "dispatch_charcoal": ((.10, .11, .13), .5),
    "dispatch_yellow": ((.95, .70, .08), .5),
}


def mat(name):
    color, roughness = PALETTE[name]
    return kit.mat(name, color, roughness)


def surface(name, polygons, material, normal):
    """A single addressable paint skin, even when it has separate islands."""
    vertices, faces = [], []
    direction = kit.g(*normal)
    for polygon in polygons:
        points = [kit.g(*point) for point in polygon]
        # The first three points can be collinear on a chipped edge.
        area = sum((p.cross(points[(i + 1) % len(points)]) for i, p in enumerate(points)), Vector())
        if area.dot(direction) < 0:
            points.reverse()
        start = len(vertices)
        vertices.extend(points)
        faces.append(tuple(range(start, len(vertices))))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    return kit._obj(name, mesh, material, 0)


def face_paint(name, profiles, x, material):
    return surface(name, [[(x, y, z) for z, y in line] for line in profiles],
                   material, (-1, 0, 0))


def solid_box(name, size, center, material, bevel):
    kit.box(name, size, center, material, bevel)
    kit.hull_box(name, size, center)


def review_sun():
    # Direct sun on the rim and warm reflected light from the opposite scarp.
    for name, origin, energy, color in (("rim_sun", (.44, .65, -.85), 2.0, (1, .84, .68)),
                                        ("canyon_bounce", (-.7, .9, .65), 1.15, (1, .94, .84))):
        light = bpy.data.lights.new(name, "SUN")
        light.energy, light.color, light.angle = energy, color, .18
        obj = bpy.data.objects.new(name, light)
        bpy.context.collection.objects.link(obj)
        obj.rotation_euler = (-kit.g(*origin)).to_track_quat("-Z", "Y").to_euler()


def stained_skin(name, strips, normal, convert):
    """Opaque runoff washes. Vertex colours fade into the surrounding cast."""
    polygons, tints = [], []
    for strip in strips:
        for left, right in zip(strip, strip[1:]):
            positions = (left[:2], right[:2], (right[0], right[2]), (left[0], left[2]))
            polygons.append([convert(*position) for position in positions])
            tints.extend([left[3], right[3], 1, 1])
    # Orient each face in input order to keep colours attached to its ends.
    verts, faces = [], []
    for poly in polygons:
        start = len(verts)
        verts.extend(kit.g(*point) for point in poly)
        idx = tuple(range(start, start+4))
        if (verts[start+1]-verts[start]).cross(verts[start+2]-verts[start]).dot(kit.g(*normal)) < 0:
            idx = idx[::-1]
        faces.append(idx)
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    m = kit.mat("cast_wash", "FFFFFF", .91)
    if not m.node_tree.nodes.get("runoff"):
        vertex_color = m.node_tree.nodes.new("ShaderNodeVertexColor")
        vertex_color.name, vertex_color.layer_name = "runoff", "Wash"
        m.node_tree.links.new(vertex_color.outputs["Color"], m.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    attr = me.color_attributes.new(name="Wash", type="BYTE_COLOR", domain="POINT")
    for point, tint in zip(attr.data, tints):
        point.color = tuple((v*tint)**2.2 for v in PALETTE["concrete_old"][0]) + (1,)
    return kit._obj(name, me, m, 0)


def pour_wash(left, right, y, seed):
    rng = random.Random(seed)
    width = right-left
    knots = [(0, .14), (.065,.22), (.08,1.18), (.093,.35), (.21,.12), (.35,.34),
             (.38,.63), (.40,.31), (.57,.22), (.71,.4), (.73,1.04), (.75,.24),
             (.91,.33), (1,.10)]
    return [(left+u*width, y, y-d*rng.uniform(.65,1.1), rng.uniform(.67,.9)) for u,d in knots]


def review_road(width=9, length=26, center=(0, 0, 0), van=(0, 3)):
    review_sun()
    x, y, z = center
    kit.box("review_road", (width, .14, length), (x, y - .07, z),
            kit.mat("review_pavement", "A39C92", .95), .012)
    for edge in (-1, 1):
        kit.box("edge_paint", (.12, .004, length),
                (x + edge * (width / 2 - .32), y + .002, z), mat("paint_faded"), 0)
    if van:
        kit.box("van_scale", (2.5, 3.2, 5.1), (van[0], y + 1.6, van[1]),
                kit.mat("review_van", "7B8792", .66), .07)


def chevrons():
    # Preserve a single switchable skin. Worn stencil bridges and chipped
    # outer corners reveal actual concrete when seen from an adjacent roof.
    profiles = []
    for base in (3.08, 4.68, 6.28):
        for sign in (-1,1):
            def stroke(u, h):
                return (-4 + sign*u, base + 1.02*(1-u/2.55) + h)
            for u0,u1 in ((0,1.72),(1.755,2.55)):
                ends = [(u0,0),(u1-.065,0),(u1,.052),(u1,.65),(u1-.12,.68),
                        (u1-.20,.645),(u1-.23,.68),(u0,.68)]
                profiles.append([stroke(u,h) for u,h in ends])
    face_paint("light_chevron", profiles, 0, kit.mat("kick_amber", "DFA852", .84, 0, .25))


def panel():
    kit.hull_box("kick_face", (.6, 30.5, 8), (.3, 14.75, -4))
    kit.box("joint_bed", (.546, 30.5, 8), (.327, 14.75, -4), mat("concrete_stain"), .012)
    bottoms = [-.5] + list(range(3, 30, 3))
    for index, lo in enumerate(bottoms):
        hi = (index + 1) * 3
        kit.box("form_lift", (.584, hi - lo - .022, 7.992),
                (.295, (lo + hi) / 2, -4), mat("concrete_old"), .022)
    washes = [pour_wash(-7.95, -.05, y-.046, y) for y in range(3,31,3)]
    stained_skin("lift_runoff", washes, (-1,0,0), lambda z,y: (.002,y,z))
    plugs = []
    for y in range(2, 30, 3):
        for z in (-1.1, -4, -6.9):
            plugs.append([(z + .069 * math.cos(i * math.tau / 8),
                           y + .069 * math.sin(i * math.tau / 8)) for i in range(8)])
    face_paint("tie_sockets", plugs, .001, mat("concrete_stain"))
    foot = [(-7.99, -.47), (-.01, -.47), (-.01, .16), (-.76, .21), (-2.6,.075),
            (-4.5,.13), (-6.35,.32), (-7.3,.24), (-7.99,.16)]
    face_paint("sand_tide", [foot], .001, mat("sand"))
    chevrons()


def panel_joint():
    kit.hull_box("joint", (.5, 30, .5), (.35, 15, -.25))
    kit.box("backer", (.44, 30, .5), (.38, 15, -.25), mat("concrete_stain"), .028)
    for z in (-.065, -.435):
        kit.box("grout_lip", (.09, 30, .13), (.145, 15, z), mat("concrete_stain"), .019)
    kit.box("waterstop", (.07, 30, .19), (.15, 15, -.25),
            kit.mat("joint_rubber", "3B3836", .94), .018)


    for z in (-.205,-.295):
        kit.box("compression_cord", (.04,30,.042),(.126,15,z),
                kit.mat("weatherstrip", "57524B", .88), .012)
    for y in (4.76, 10.76, 16.76, 22.76, 28.76):
        kit.box("waterstop_splice", (.046,.24,.29), (.126,y,-.25), mat("steel_rust"), .014)
        for z in (-.145,-.355):
            kit.cyl("splice_pin", .035,.022,(.114,y,z),mat("steel_galv"),"x",6,0)


def panel_end():
    # The continuous roadway face turns through a right angle into the rock.
    solid_box("return_wall", (.6, 30.5, 2.72), (.3, 14.75, 1.36), mat("concrete_old"), .045)
    for j in range(10):
        lo = -.5 if j == 0 else j*3
        hi = 3*(j+1)
        reach = 3.965 - j*.068
        depth = reach - 2.68
        solid_box("return_lift_%02d" % j, (4, hi-lo, depth), (2,(hi+lo)/2,2.68+depth/2),
                  mat("concrete_old"), .035)
        stained_skin("end_runoff", [pour_wash(.09,3.91,hi-.06,12+j)], (0,0,1),
                     lambda x,y: (x,y,reach+.003))
    kit.box("hazard_back", (3.82, 2.88, .035), (2, 1.51, 3.976),
            mat("dispatch_charcoal"), .015)
    stripes = []
    for x in (.13, 1.05, 1.97):
        stripes.append([(x, .12, 3.999), (x + .46, .12, 3.999),
                        (x + 1.72, 2.9, 3.999), (x + 1.26, 2.9, 3.999)])
    for x in (.18, 1.37, 2.62, 3.82):
        for y in (.22,2.78):
            kit.cyl("face_stud", .047, .020, (x,y,3.99), mat("steel_galv"), "z", 6, 0)
    surface("end_bands", stripes, kit.mat("old_warning_ochre", "C18D43", .85), (0, 0, 1))


def bordering_panels():
    # The waterstop measures half a metre wide. Show it fitted between the
    # neighbouring end faces after render.py has exported the isolated strip.
    for z_offset in (8,-.5):
        start = len(kit.parts)
        panel()
        for obj in kit.parts[start:]:
            obj.location += kit.g(0,0,z_offset)


def bedded_block(name, low, high, front, rear, seed, beds, bevel=.11):
    """Eight-sided bedding planes between hand-set fracture lines.

    Each (height fraction, material) pair starts a geological bed. The
    shallow offsets at its boundary catch the light like an eroded ledge.
    The bottom and top cuts follow the supplied quadrilateral in elevation.
    """
    rng = random.Random(seed)
    mesh = bpy.data.meshes.new(name)
    verts, faces, colors = [], [], []
    stations = [(0, .67 * bevel, beds[0][1]), (.028, 0, beds[0][1])]
    for frac, color in beds[1:]:
        stations.extend([(frac - .012, .23 * bevel, stations[-1][2]),
                         (frac, 0, color)])
    stations.extend([(.966, .1 * bevel, stations[-1][2]), (1, bevel, stations[-1][2])])
    # The broad face has one extra contact point across its width. Bedding
    # pinches toward the other end and crosses this point at an angle.
    offsets = [rng.uniform(-.16, .16) for _ in range(10)]
    for j, (t, inset, color) in enumerate(stations):
        left = low[0][0] * (1 - t) + high[0][0] * t
        right = low[1][0] * (1 - t) + high[1][0] * t
        cut = min(.094, (right - left) * .12, (front - rear) * .1)
        r = [(left+cut+inset, front-inset), (left + (right-left)*.40, front+.043-inset),
             (right-cut-inset, front-inset), (right-inset, front-cut-inset),
             (right-inset, rear+cut+inset), (right-cut-inset, rear+inset),
             (left + (right-left)*.59, rear+inset), (left+cut+inset, rear+inset),
             (left+inset, rear+cut+inset), (left+inset, front-cut-inset)]
        for i, (x, z) in enumerate(r):
            u = max(0, min(1, (x-left)/(right-left)))
            bot = (1-u)*low[0][1] + u*low[1][1]
            top = (1-u)*high[0][1] + u*high[1][1]
            pinch = offsets[i] * math.sin(t * math.pi)
            y = bot + (t + pinch) * (top-bot)
            verts.append(tuple(kit.g(x,y,z)))
        if j:
            for i in range(10):
                prev, curr = (j-1)*10, j*10
                k = (i+1) % 10
                faces.append((prev+i, prev+k, curr+k, curr+i))
                colors.append(stations[j-1][2])
    faces.extend([tuple(reversed(range(10))), tuple(range(len(verts)-10,len(verts)))])
    colors.extend([beds[0][1], beds[-1][1]])
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    materials = list(dict.fromkeys(colors))
    obj = kit._obj(name, mesh, mat(materials[0]), 0)
    for label in materials[1:]:
        mesh.materials.append(mat(label))
    for poly, color in zip(mesh.polygons, colors):
        poly.material_index = materials.index(color)
    # Thin ironstone seams end in pointed lenses instead of tracing a second
    # painted stripe around every block. Each exposed cheek breaks differently.
    flakes = []
    for _ in range(6):
        u = rng.uniform(.05,.81)
        v = rng.uniform(.12,.88)
        width = rng.uniform(.055,.30)
        line = []
        for du, dv in ((0,0),(.39,.031),(1,.016),(.54,-.012),(.16,-.009)):
            q = min(.963, u+du*width)
            t = v+dv
            xx = (1-t)*(low[0][0]*(1-q)+low[1][0]*q) + t*(high[0][0]*(1-q)+high[1][0]*q)
            yy = (1-t)*(low[0][1]*(1-q)+low[1][1]*q) + t*(high[0][1]*(1-q)+high[1][1]*q)
            line.append((xx, yy, front+.049))
        flakes.append(line)
    surface("bedding_lenses", flakes, kit.mat("sandstone_laminae","A15D3C",.96),(0,0,1))
    return obj


def retaining_fall(x0, x1, seams, seed):
    # Oblique shared breaks intersect tilted, staggered courses. The vertical
    # edges next to the vehicle aperture stay on the two contract x-planes.
    rust, red, ochre, cream = "rock_rust", "rock_red", "rock_ochre", "rock_cream"
    recipes = [[(0,rust),(.42,red),(.83,rust)], [(0,red),(.63,ochre),(.76,red)],
               [(0,ochre),(.68,cream),(.78,ochre)], [(0,rust),(.23,red),(.88,ochre)]]
    def lift(x, row):
        if row == 0:
            return 0
        if row == 3:
            return 6
        return 2.04*row + .32*math.sin(.7*x + row*1.3) + .12*math.cos(.35*x)
    for row, cuts in enumerate(seams):
        bottoms = [x0] + cuts + [x1]
        tops = [x0] + [x + .54*math.sin(i*2+row+seed) for i,x in enumerate(cuts)] + [x1]
        for i in range(len(bottoms)-1):
            lo = [(x, lift(x,row)+.008) for x in bottoms[i:i+2]]
            hi = [(x, lift(x,row+1)-.008) for x in tops[i:i+2]]
            bedded_block("scarp", lo, hi, -.115 - .026*((row+i)%3), -5.98,
                         seed + 10*row+i, recipes[(row+i+seed)%4], .085)
    kit.hull_box("left_abutment" if x1<0 else "right_abutment",
                 (x1-x0,6,5.875), ((x1+x0)/2,3,-3.0425))


def rubble_wall():
    retaining_fall(-9, -5.8, [[],[-7.25],[]], 11)
    retaining_fall(-1.4, 9, [[2.4,6.9],[1.15,5.35],[3.55,7.5]], 22)
    bottom = [-9,-6.53,-.56,3.0,9]
    crest = [-9,-7.20,.27,3.8,9]
    for i in range(4):
        lo = [(x,6) for x in bottom[i:i+2]]
        hi = [(x,7.98 - .034*math.sin(1.4*x)) for x in crest[i:i+2]]
        beds = [(0,"rock_red"),(.23,"rock_ochre"),(.54,"rock_cream"),(.67,"rock_ochre")]
        if i == 1:
            bedded_block("needle_lintel", lo, hi, -.12, -5.98, 45+i, beds, .075)
        else:
            split = -2.32 + .37*i
            bedded_block("broken_cap_front", lo, hi, -.12, split+.018, 45+i, beds, .075)
            bedded_block("broken_cap_rear", lo, hi, split-.015, -5.98, 63+i, beds, .09)
    kit.hull_box("ceiling", (18,2,5.875), (0,7,-3.0425))
    # The needle's working surfaces remain exact through the chipped courses.
    for x in (-5.84,-1.36):
        kit.hull_box("cheek_left" if x < -3.6 else "cheek_right", (.08,6,6),(x,3,-3))
        for y,height,bed in ((.9,1.8,"rock_rust"),(2.85,2.1,"rock_red"),(4.95,2.1,"rock_ochre")):
            kit.box("tunnel_cheek", (.08,height,6), (x,y,-3), mat(bed), 0)
    kit.box("slab_soffit", (4.5,.085,6),(-3.6,6.0425,-3),mat("rock_red"),0)
    kit.hull_box("soffit", (4.5,.085,6),(-3.6,6.0425,-3))
    # Thin fracture plates break the silhouette of the fallen upper strata.
    for j,(x,z,w,d) in enumerate(((-8.1,-1.7,1.5,1.1),(-5.2,-3.8,2.7,.92),
                                (-2.7,-4.4,1.8,.76),(.95,-1.05,1.3,.81),
                                (5.5,-1.7,2.7,1.4),(7.15,-3.9,2.35,1.3))):
        kit.prism("peeling_bed",[(x-w/2,7.94),(x+w/2,7.94),(x+w*.31,8.105),
                         (x-w*.23,8.13)], d,(0,0,z),mat("rock_ochre" if j%3 else "rock_red"),"z",.027)
    frame_start = len(kit.parts)
    # Self-contained steel frame sits flush with the entrance, all paint,
    # fixings and lights outside the 4.4 by 6.0 clear rectangle.
    black, yellow = mat("dispatch_charcoal"), mat("dispatch_yellow")
    bolts = mat("steel_galv")
    for x, sign in ((-5.8,-1),(-1.4,1)):
        xc = x+sign*.26
        kit.box("jamb", (.52,6.04,.16), (xc,3.02,.002), black, .035)
        for y in (.45,1.56,2.67,3.78,4.89):
            profile = [(xc-.22,y),(xc+.22,y+.34),(xc+.22,y+.80),(xc-.22,y+.46)]
            surface("jamb_stripe", [[(xx,yy,.086) for xx,yy in profile]], yellow, (0,0,1))
        for y in (.27,2.40,4.59,5.86):
            kit.cyl("anchor_head", .060,.024,(xc,y,.082),bolts,"z",6,0)
    kit.box("header", (5.44,.55,.16),(-3.6,6.275,.002),black,.033)
    for i in range(6):
        x = -6.19+i*.86
        surface("header_stripe", [[(x,6.05,.086),(x+.43,6.05,.086),
                 (x+.76,6.51,.086),(x+.33,6.51,.086)]], yellow, (0,0,1))
    a,b=-5.82,-1.38
    surface("light_arch", [[(a-.10,0,.094),(a,0,.094),(a,6.15,.094),(a-.10,6.15,.094)],
                           [(b,0,.094),(b+.10,0,.094),(b+.10,6.15,.094),(b,6.15,.094)],
                           [(a,6.04,.094),(b,6.04,.094),(b,6.15,.094),(a,6.15,.094)]],
            kit.mat("arch_amber",(1,.62,.10),.4,0,1.5),(0,0,1))
    for obj in kit.parts[frame_start:]:
        obj.location += kit.g(0,0,-.094)
    for side, x in (("l",0),("r",3.6)):
        y = 7.98 - .034*math.sin(1.4*x)
        kit.box("signal_shoe", (.74,.17,.50),(x,y+.045,-.44),black,.043)
        kit.hull_box("beacon_"+side,(.60,.23,.42),(x,y+.10,-.44))
        kit.lathe("light_beacon_"+side,[(-.02,.19),(.04,.22),(.13,.17),(.15,.07)],
                  (x,y+.12,-.44),kit.mat("warning_lens",(1,.25,.05),.32,0,2.5),"y",12)


def fallen_block(name, bounds, angle, seed, stone, vein):
    """A detached, pitched bed with unequal fractured ends.

    Four cross sections describe the whole stone. A row of short tilted hull
    boxes tracks its changing section, including the shear across its length.
    """
    x0,x1,y0,y1,z0,z1 = bounds
    width,height,depth = x1-x0,y1-y0,z1-z0
    pitch = math.radians(angle)
    cs,sn = math.cos(pitch),math.sin(pitch)
    # Size the tilted block inside its requested world-space envelope.
    den = cs*cs-sn*sn
    h = (height*cs-depth*abs(sn))/den
    d = (depth*cs-height*abs(sn))/den
    rng = random.Random(seed)
    xmid,ymid,zmid = (x0+x1)/2, (y0+y1)/2,(z0+z1)/2

    # Each end tapers off a different side of the original bedding plane.
    samples = [(0, -.34*d, .34*d, -.34*h, .31*h),
               (.20, -.49*d, .50*d, -.49*h, .46*h),
               (.68, -.50*d, .46*d, -.50*h, .50*h),
               (1, -.36*d, .40*d, -.34*h, .33*h)]
    cant = rng.uniform(-.64,.64)*h
    shear = rng.uniform(-.66,.66)*d
    shaped = []
    for u,zb,zf,lo,hi in samples:
        offset_y = (u-.5)*cant
        offset_z = (u-.5)*shear
        shaped.append((u, zb+offset_z, zf+offset_z, lo+offset_y, hi+offset_y))
    samples = shaped
    if seed%2:
        samples = [(1-u,-zf,-zb,lo,hi) for u,zb,zf,lo,hi in reversed(samples)]
    # Fit the rotated profile without shearing its collision boxes. Anchor
    # foot stones to the two end planes and keep the crest on its gauge.
    corners = [(y*cs-z*sn, y*sn+z*cs) for _,zb,zf,lo,hi in samples
               for y in (lo,hi) for z in (zb,zf)]
    ymin,ymax = min(p[0] for p in corners),max(p[0] for p in corners)
    zmin,zmax = min(p[1] for p in corners),max(p[1] for p in corners)
    fit = min(height/(ymax-ymin),depth/(zmax-zmin))
    if name == "crest":
        fit = height/(ymax-ymin)
    ymid = y0-fit*ymin
    if z0 == -12:
        zmid = z0-fit*zmin
    elif z1 == 0:
        zmid = z1-fit*zmax
    else:
        zmid -= fit*(zmin+zmax)/2
    def placed(x,y,z):
        return (xmid+x, ymid+fit*(y*cs-z*sn), zmid+fit*(y*sn+z*cs))

    verts, faces, colors = [], [], []
    for j,(u,zb,zf,lo,hi) in enumerate(samples):
        rim = min(.085, .15*(hi-lo), .13*(zf-zb))
        bed = lo+(hi-lo)*rng.uniform(.30,.64)
        band = (hi-lo)*rng.uniform(.025,.17)
        ring = [(zf-rim,lo), (zf,lo+rim), (zf,bed), (zf+.009,bed+band), (zf,hi-rim),
                (zf-rim,hi), (zb+rim,hi), (zb,hi-rim), (zb,bed+band), (zb,bed),
                (zb,lo+rim), (zb+rim,lo)]
        # Tilt the top fracture from its front arris to its back. The small
        # crown break catches daylight across the top of the ledge.
        verts.extend(kit.g(*placed(width*(u-.5), y - (.066 if k in (5,7) else 0), z))
                     for k,(z,y) in enumerate(ring))
        if j:
            for k in range(len(ring)):
                nxt=(k+1)%len(ring)
                faces.append(((j-1)*12+k,(j-1)*12+nxt,j*12+nxt,j*12+k))
                colors.append(vein if k in (2,8) else stone)
    # Carry the bedding across the broken end grain. A small triangular
    # flake between beds exposes the fresh split rather than a blank end cap.
    for j, base in ((0,0),(3,36)):
        for idxs, color in (((0,1,2,9,10,11), stone), ((2,3,8,9), vein),
                            ((3,4,5,6,7,8), stone)):
            face = tuple(base+k for k in idxs)
            faces.append(face[::-1] if j == 0 else face)
            colors.append(color)
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts,[],[face[::-1] for face in faces])
    me.update()
    obj = kit._obj(name,me,mat(stone),0)
    me.materials.append(mat(vein))
    for poly, color in zip(me.polygons,colors):
        poly.material_index = int(color == vein)
    # Meet an end station with a real vertex after the corner chamfer.
    dz = 0
    if z0 == -12:
        dz = z0 - min(-v.y for v in verts)
    elif z1 == 0:
        dz = z1 - max(-v.y for v in verts)
    obj.location += kit.g(0,0,dz)
    zmid += dz
    for i, (a,b) in enumerate(zip(samples,samples[1:])):
        # More subdivisions at a thick broken end, where a single full-width
        # box would fill air beside the fracture.
        count = max(1,math.ceil(max(abs(v-w) for v,w in zip(a[1:],b[1:]))/.115))
        for j in range(count):
            t=(j+.5)/count
            u,zb,zf,lo,hi = [v+(w-v)*t for v,w in zip(a,b)]
            kit.hull_box(f"{name}_{i}_{j}", (width*(b[0]-a[0])/count,fit*(hi-lo),fit*(zf-zb)),
                         placed(width*(u-.5),(lo+hi)/2,(zb+zf)/2),angle)
    return obj


def rock_pile(narrow):
    width = 3.6 if narrow else 7.2
    peak = 4 if narrow else 5
    rng = random.Random(219 if narrow else 152)
    beds = (("rock_red","rock_rust"), ("rock_ochre","rock_red"),
            ("rock_rust","rock_red"), ("rock_red","rock_ochre"),
            ("rock_ochre","rock_cream"))
    # Foot stones span the full module. Recess each higher run to leave a
    # skirt below one metre at every exterior edge.
    tiers = [(0,.86,0,.0, 2 if narrow else 3, 5),
             (.38,1.87,.23,1.09, 2 if narrow else 3, 4),
             (1.15,2.91,.41,2.63, 1 if narrow else 2, 3),
             (2.02,peak-.68,.61,3.65, 1 if narrow else 2, 2)]
    for layer,(lo,hi,xin,zin,columns,rows) in enumerate(tiers):
        xa, xb = -.5*width+xin,.5*width-xin
        za, zb = -12+zin,-zin
        for row in range(rows):
            Z0 = za+(zb-za)*row/rows
            Z1 = za+(zb-za)*(row+1)/rows
            cuts = [xa] + [xa+(xb-xa)*i/columns+rng.uniform(-.30,.30)
                           for i in range(1,columns)] + [xb]
            for col,(X0,X1) in enumerate(zip(cuts,cuts[1:])):
                top = hi - rng.uniform(0,.32)
                angle = rng.uniform(-10,10) if layer else rng.uniform(-6,6)
                offset_z = rng.uniform(-.45,.45) if layer else 0
                overlap = rng.uniform(.03,.30) if layer else .015
                pos = (X0,X1, lo,top, max(za,Z0+offset_z-overlap), min(zb,Z1+offset_z+overlap))
                n=layer*20+row*columns+col
                fallen_block(f"scree_{n}",pos, angle,n+20,*rng.choice(beds))
    for i, (side,z) in enumerate(((-1,-3.7),(1,-9.3),(-1,-7.65),(1,-2.68))):
        x = side*(width*.5-.67)
        fallen_block("split_shale_%d" % i,(x-.58,x+.58,.14,.76,z-.68,z+.68),
                     -11+6*i,310+i,"rock_ochre" if i%2 else "rock_red","rock_rust")
    # Finally the large central keystone, crest at the exact level height.
    z = -5.1 if narrow else -6.8
    fallen_block("crest",(-1.06,1.19,peak-1.25,peak,z-1.32,z+1.31),
                 0,236,"rock_red","rock_cream")


def tumbling_stone(name, center=(0,0,0), scale=1, seed=0, sides=20):
    """Joined fracture planes around a close rolling sphere. No smooth normals."""
    angles = (-73,-53,-32,-23,0,15,22,49,72)
    verts = [kit.g(0,-1.46,0)]
    faces, colors = [], []
    stone, dark, gold, pale = "rock_red","rock_rust","rock_ochre","rock_cream"
    layers = [dark,stone,dark,gold,stone,stone,pale,gold,stone,stone]
    for j, lat in enumerate(angles):
        for i in range(sides):
            a = math.tau*i/sides
            # A sloping contact that straightens at the equator. Opposed
            # equatorial vertices give the rolling stone its 3.0 m gauge.
            stagger = 0 if lat == 0 else .38*math.sin(j*2.1 + seed)
            az = a+math.tau/sides*stagger
            slope = math.radians(lat + (0 if lat == 0 else
                    6.4*math.sin(az+.7) + 1.8*math.sin(az*3+j*.53+seed)))
            r = 1.485 + .014*math.sin(az*3+lat*.18+seed)
            if lat == 0 and i in (0,sides//2):
                r = 1.5
            verts.append(kit.g(r*math.cos(slope)*math.cos(az),
                               r*.987*math.sin(slope), r*math.cos(slope)*math.sin(az)))
    verts.append(kit.g(0,1.46,0))
    cuts = ((kit.g(.54,.65,.54).normalized(),1.407),
            (kit.g(-.45,-.29,.84).normalized(),1.401),
            (kit.g(-.72,.50,-.49).normalized(),1.411))
    for axis,offset in cuts:
        for point in verts:
            if point.dot(axis) > offset:
                point -= axis*(point.dot(axis)-offset)

    for i in range(sides):
        k = (i+1)%sides
        faces.append((0,1+i,1+k))
        colors.append(layers[0])
        for j in range(len(angles)-1):
            lo,hi = 1+j*sides,1+(j+1)*sides
            bed = layers[j+1]
            if bed == pale and ((i+seed) % sides) < sides//3:
                bed = gold
            if sides == 20 and j == 3 and 2 <= i < sides-3:
                # Split the two existing triangles along an ironstone lens.
                # The new vertices lie on the original facets.
                a,b,c,d = lo+i,hi+i,hi+k,lo+k
                t = .33+.07*math.sin(i*.82)
                t2 = .33+.07*math.sin((i+1)*.82)
                w = .10*math.sin(math.pi*(i-1)/(sides-4))
                w2 = .10*math.sin(math.pi*i/(sides-4))
                start = len(verts)
                verts.extend((verts[a].lerp(verts[b],t), verts[a].lerp(verts[b],t+w),
                              verts[a].lerp(verts[c],(t+t2)/2), verts[a].lerp(verts[c],(t+t2+w+w2)/2),
                              verts[d].lerp(verts[c],t2), verts[d].lerp(verts[c],t2+w2)))
                e,f,g,h,l,m = range(start,start+6)
                faces.extend(((a,e,g),(e,f,h),(e,h,g),(f,b,c),(f,c,h),
                              (a,g,l),(a,l,d),(g,h,m),(g,m,l),(h,c,m)))
                colors.extend((bed,dark,dark,bed,bed,bed,bed,dark,dark,bed))
            else:
                faces.extend(((lo+i,hi+i,hi+k),(lo+i,hi+k,lo+k)))
                colors.extend([bed, dark if j == 1 and (i+seed)%7 == 0 else bed])
        last = 1+(len(angles)-1)*sides
        faces.append((last+k,last+i,1+len(angles)*sides))
        colors.append(layers[-1])
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    materials = list(dict.fromkeys(colors))
    obj = kit._obj(name,me,mat(materials[0]),0)
    for label in materials[1:]:
        me.materials.append(mat(label))
    for face, color in zip(me.polygons, colors):
        face.material_index = materials.index(color)
        if sides == 20:
            points = [me.vertices[idx].co for idx in face.vertices]
            radius = closest_point_on_tri(Vector(), *points).length
            assert 1.38 <= radius and max(p.length for p in points) <= 1.500001, (face.index, radius)
    obj.location = kit.g(*center)
    obj.scale = (scale,)*3
    return obj


def boulder():
    tumbling_stone("falling_stone")
    kit.no_collision("The level supplies the rolling and falling boulder's sphere collider.")
    kit.volume("impact","kill",(3,3,3),(0,0,0))


def boulder_ring():
    hot = kit.mat("impact_vermilion",(1,.25,.05),.77,0,.76)
    edge = kit.mat("signal_red_edge","BC3622",.82,0,.20)
    for name, radii in (("fx_ring",(4.65,4.83,5)),("fx_disc",(0,1.29,1.5))):
        segments = 48 if name == "fx_ring" else 32
        polygons, bands = [], []
        for band,(inner,outer) in enumerate(zip(radii,radii[1:])):
            for i in range(segments):
                a,b = math.tau*i/segments,math.tau*(i+1)/segments
                coords = [(outer,a),(outer,b),(inner,b)]
                if inner:
                    coords.append((inner,a))
                polygons.append([(r*math.cos(t),.018,r*math.sin(t)) for r,t in coords])
                bands.append(band)
        obj = surface(name,polygons,hot,(0,1,0))
        obj.data.materials.append(edge)
        obj.data.materials.append(kit.mat("signal_hot_edge","FF783B",.65,0,1.25))
        for face, band in zip(obj.data.polygons,bands):
            face.material_index = int(band == (1 if name == "fx_ring" else 0))
            if name == "fx_ring" and band == 0 and face.index % 12 < 2:
                face.material_index = 2
    kit.no_collision("Projected boulder shadow and throw-radius warning on the target surface.")
    kit.volume("warn","warn",(10,.03,10),(0,.015,0))


JAW_PIVOT = (-1.29,-2.02,0)


def cable(name, a,b,r,material, sides=6):
    start,end = Vector(a),Vector(b)
    delta = end-start
    obj = kit.cyl(name,r,delta.length,tuple((start+end)*.5),material,"y",sides,0,False)
    obj.rotation_euler = kit.g(*delta).to_track_quat("Z","Y").to_euler()
    return obj


def warning_assembly():
    """Fixed crosshead and throat collar. Only the coloured glass switches."""
    from props import circuit, fade, mesh, optical_material

    yellow, black = mat("dispatch_yellow"), mat("dispatch_charcoal")
    glass = kit.mat("net_vermilion", (1, .25, .05), .26, .03, 2.5)
    shader = glass.node_tree.nodes["Principled BSDF"]
    shader.inputs["Emission Color"].default_value = (1, .023, .002, 1)
    lenses = []
    # The diffuser folds from the roadward face onto the underside. Its end
    # windows remain visible when the approaching runner sees it lengthwise.
    profile = [(-4.44, 2.98), (-4.44, 2.78), (-3.79, 2.27),
               (-3.43, 2.27), (-3.43, 2.98)]
    lenses.append(kit.prism("main_diffuser", profile, 3.38, (0, 0, 0),
                            glass, "z", .045))
    kit.box("signal_brow", (1.13, .65, 3.5), (-3.94, 3.275, 0), yellow, .048)
    for z in (-1.28, -.46, .36, 1.18):
        face_paint("brow_slash", [[(z-.24, 3.00), (z+.055, 3.00),
                                   (z+.30, 3.55), (z+.005, 3.55)]], -4.507, black)

    # Armoured returns expose a broad lens to traffic before it draws level.
    for sign in (-1, 1):
        kit.prism("return_bezel", [(-4.49,2.98), (-4.36,2.40), (-4.11,2.16),
                                   (-2.23,2.26), (-1.70,2.60), (-1.70,3.07)],
                  .14, (0,0,sign*1.69), black, "z", .025)
        lenses.append(kit.prism("return_lens", [(-4.41,2.94), (-4.29,2.45),
                                                (-4.08,2.24), (-2.28,2.34),
                                                (-1.81,2.64), (-1.81,2.96)],
                                .065, (0,0,sign*1.76), glass, "z", .023))
        kit.box("cheek_brow", (2.29,.58,.32), (-2.80,3.285,sign*1.58), yellow, .028)
        z = sign*1.742
        for x in (-3.61, -2.87, -2.13):
            surface("cheek_slash", [[(x-.18,3.03,z), (x+.06,3.03,z),
                    (x+.30,3.54,z), (x+.06,3.54,z)]], black, (0,0,sign))
    for z in (-1.23, 0, 1.23):
        kit.prism("diffuser_keeper", [(-4.46,2.99), (-4.46,2.77), (-3.79,2.25),
                                      (-3.42,2.25), (-3.42,2.31), (-3.77,2.31),
                                      (-4.40,2.80), (-4.40,2.99)], .048, (0,0,z),
                  black, "z", 0)

    # A fixed octagonal sleeve sits above the sweep of the jaw. Its folded
    # lower lip carries eight recessed sections of the same warning circuit.
    outline = [(-3.85,-.81), (-3.34,-1.42), (-1.67,-1.42), (-1.13,-.83),
               (-1.13,.83), (-1.67,1.42), (-3.34,1.42), (-3.85,.81)]
    for (ax,az), (bx,bz) in zip(outline, outline[1:]+outline[:1]):
        dx, dz = bx-ax, bz-az
        length = math.hypot(dx, dz)
        nx, nz = dz/length, -dx/length
        def point(t, y, offset=0):
            return (ax+t*dx+nx*offset, y, az+t*dz+nz*offset)
        # A rolled top flange stiffens the band and clamps the mesh slings.
        def inner(t):
            x, y, z = point(t,-1.07)
            return (-2.49+(x+2.49)*.87,y,z*.87)
        surface("collar_flange", [[point(0,-1.07), inner(0), inner(1), point(1,-1.07)]],
                black, (0,1,0))
        surface("throat_fascia", [[point(0,-1.64), point(1,-1.64),
                                    point(1,-1.07), point(0,-1.07)]], yellow, (nx,0,nz))
        surface("throat_slash", [[point(.10,-1.64,.004), point(.34,-1.64,.004),
                                   point(.69,-1.07,.004), point(.45,-1.07,.004)]], black, (nx,0,nz))
        # Contract each end toward the collar centre to keep the mitres closed.
        def inset(t):
            x, _, z = point(t, -1.86)
            return (-2.49 + (x+2.49)*.85, -1.86, z*.85)
        surface("throat_rebate", [[point(0,-1.64), point(1,-1.64), inset(1), inset(0)]],
                black, (nx,-1,nz))
        lenses.append(surface("throat_lens", [[point(.06,-1.644,.012), point(.94,-1.644,.012),
                                               inset(.94), inset(.06)]], glass, (nx,-1,nz)))
    circuit("light_warn", lenses)

    # Circular inspection optic, angled down over the upstream cheek.
    a, b = Vector((-4.43,3.33,1.03)), Vector((-4.67,3.24,1.14))
    axis = (b-a).normalized()
    cable("inspection_eye_socket", a, b, .39, black, 12)
    cable("light_sensor", b, b+.085*axis, .31,
          kit.mat("cyan_optic", (.2,.9,1), .29, 0, .85), 12)

    # Cross two feathered 5 m discs around the diffuser. Equal pitch and
    # opposing yaw give each approach a roadward and downward facing card.
    centre = Vector((-4.15, 2.53, 0))
    vertices, faces, alpha = [], [], []
    for side in (-1, 1):
        normal = Vector((-.68, -.59, side*.59)).normalized()
        right = normal.cross(Vector((0,1,0))).normalized()
        up = right.cross(normal)
        base = len(vertices)
        vertices.append(centre)
        alpha.append(.67)
        spokes = 14
        for band, (radius, opacity) in enumerate(((.84,.39), (1.68,.115), (2.50,0))):
            for j in range(spokes):
                angle = math.tau*j/spokes
                vertices.append(centre + radius*(math.cos(angle)*right + math.sin(angle)*up))
                alpha.append(opacity)
                a = base + 1 + band*spokes + j
                b = base + 1 + band*spokes + (j+1)%spokes
                faces.append((base,a,b) if not band else (a-spokes,a,b,b-spokes))
    haze = optical_material("net_vermilion_scatter", "FF4210", 1, 1.8)
    fade(mesh("fx_glow", vertices, faces, haze), alpha)


def rock_net(open_angle=0):
    black,yellow,steel = mat("dispatch_charcoal"),mat("dispatch_yellow"),mat("steel_galv")
    cable_mat = kit.mat("galvanised_wire","7E807A",.5,.47)
    for sign in (-1,1):
        z=sign*1.38
        kit.box("anchor_shoe",(1.22,.22,.81),(.68,.11,z),black,.07)
        for x in (.26,1.08):
            for dz in (-.24,.24):
                kit.cyl("rockbolt",.092,.105,(x,.245,z+dz),steel,"y",6,0)
        kit.prism("cantilever_leg",[(.21,.20),(.89,.20),(1.15,3.09),(.57,3.09)],
                  .38,(0,0,z),black,"z",.04)
        cable("understay",(.53,.66,z),(-1.35,2.97,z),.13,steel,8)
        kit.prism("girder_web",[(-4,3.05),(.12,2.76),(1.2,2.92),(1.2,3.49),(-4,3.40)],
                  .31,(0,0,z),black,"z",.043)
        kit.box("top_flange",(5.17,.12,.44),(-1.40,3.48,z),yellow,.028)
        kit.box("spreader_rail",(3.1,.15,.27),(-2.46,2.90,z),steel,.024)
    for x in (-3.83,.79):
        kit.box("crosshead",(.33,.37,3.05),(x,3.15,0),black,.04)
    # A double-helical cable net is open underneath. The gate alone carries
    # the weight at the throat. Four bridles take it to the cantilever.
    rings = []
    for row,(y,rx,rz) in enumerate(((2.30,1.40,1.62),(1.25,1.58,1.74),
                                    (.19,1.65,1.82),(-.93,1.50,1.65),(-1.92,1.10,1.22))):
        points = []
        for i in range(10):
            a = math.tau*(i+.5*(row%2))/10
            points.append((-2.42 + rx*math.cos(a),y,rz*math.sin(a)))
        rings.append(points)
    for j,points in enumerate(rings):
        if j in (0,4):
            for i,pt in enumerate(points):
                cable("selvedge",pt,points[(i+1)%10],.057,black)
        if j:
            for i,pt in enumerate(points):
                for offset in (0,1 if j%2 else -1):
                    cable("sling_wire",pt,rings[j-1][(i+offset)%10],.042,cable_mat,5)
    for i in (1,4,6,9):
        p = rings[0][i]
        cable("bridle",p,(p[0],2.94,1.38 if p[2]>0 else -1.38),.078,steel)
    if not open_angle:
        for i,center in enumerate(((-2.96,-1.01,-.65),(-1.98,-.47,.84),(-2.67,.82,-.47))):
            stone = tumbling_stone("net_stone",center,.64,i+4,12)
            stone.rotation_euler = (.17*i, .24*i, .65*i)

    # The roadward free tip swings down about the z hinge for release.
    kit.cyl("hinge_pin",.15,2.47,JAW_PIVOT,steel,"z",12,.016)
    for z in (-1.13,1.13):
        kit.cyl("release_drum",.26,.31,(-1.30,-1.98,z),black,"z",12,.025)
        kit.cyl("bearing_cap",.18,.07,(-1.30,-1.98,z+math.copysign(.17,z)),yellow,"z",10,.012)
    kit.box("trip_solenoid",(.45,.37,.63),(-3.76,-1.79,0),black,.051)
    cable("latch_line",(-3.76,-1.70,0),(-3.94,2.95,0),.044,yellow)
    first_gate_mesh = len(kit.parts)
    with kit.moving("jaw",JAW_PIVOT,"rotate",(0,0,1),[0,80],
                    "Positive z rotation drops the roadward edge of the lower gate."):
        for z in (-1.12,1.12):
            kit.box("gate_cheek",(2.32,.23,.16),(-2.42,-2.02,z),yellow,.03)
        kit.box("strike_nose",(.22,.24,2.39),(-3.5,-2.04,0),yellow,.047)
        for x in (-3.50,-2.82,-2.12,-1.40):
            kit.box("gate_bar",(.12,.18,2.23),(x,-2.02,0),black,.022)
        # Abutting enamel bars are visible from the road under the gate.
        for z in (-.74,-.16,.42):
            surface("gate_stripes", [[(-3.60,-2.164,z),(-3.40,-2.164,z+.13),
                    (-3.40,-2.164,z+.41),(-3.60,-2.164,z+.28)]], black, (0,-1,0))
    if open_angle:
        from mathutils import Matrix
        pivot = kit.g(*JAW_PIVOT)
        turn = Matrix.Rotation(math.radians(open_angle),4,kit.g(0,0,1))
        transform = Matrix.Translation(pivot) @ turn @ Matrix.Translation(-pivot)
        bpy.context.view_layer.update()
        for obj in kit.parts[first_gate_mesh:]:
            obj.matrix_world = transform @ obj.matrix_world
    warning_assembly()
    for sign in (-1,1):
        for x in (-3.76,-3.31,-2.86):
            z=sign*1.544
            surface("girder_stripe", [[(x,3.09,z),(x+.22,3.09,z),
                    (x+.37,3.35,z),(x+.15,3.35,z)]],yellow,(0,0,sign))
    kit.no_collision("Dispatch's release net is fixed to the rim 32 m above the road.")


def net_context():
    review_road(13.2,38,center=(-20,-32,0),van=(-20,12))
    kit.box("review_rim",(3.3,.48,4),(1.65,-.24,0),mat("rock_red"),.09)
