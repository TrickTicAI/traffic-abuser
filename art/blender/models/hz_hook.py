"""Pendulum hook from hz-hook.png, built straight down in its neutral pose.

The trolley and swing have separate origins, and the tip clears the road by
3.6 m at the bottom of the complete hook assembly. The picture's hero view
shows a swing; the straight elevation supplies the rig's rest pose. The
trucker gets the stripes and sensor eyes from either approach. The two falls
are thin non-solid steel cables, with solid swages on the moving block.

Review: r1 established the nested pivots, flared portal, bell and open throat.
r2 split safety paint across the bell and forging, added trolley wheels,
leg armour and beam stiffeners; the five-slice bell passed its hull check.
r3 enlarged the forged hook and bell, added rope sockets, dark dividers on
the warning lenses and a slimmer segmented beam strip. r4 wrapped diagonal
paint around the bell, fitted seven collision slices to the larger block,
added the leg eyes and backed up the roof view to include the feet.
r5 widened the bell and forging, fitted the seven original slices more finely,
and splayed two laid steel ropes between trolley sheaves and rope sockets.
The portal has ochre cast jackets and two independently switched red warnings.
r6 stepped the feet and added side access panels, trimmed the overhead light
to a narrower lens, picked out its individual cells and the belt's lamp faces,
and lightened the hook's forged steel to keep the curved throat visible.
r7 gave the forging a continuous burnished edge and put the splayed sheaves
on a pivoting yoke, keeping both ropes seated through the full swing.
"""
import math
import kit
from kit import box, cyl
import hazard_b as h

CLEAR_HALF = 5.75
BEAM_Y = 8.28
PIVOT = 7.79
LOW = 3.6
BLOCK_Y = 5.95
BELL_SCALE = 1.40
BELL_HEIGHT_SCALE = 1.04
WAIST_RADIUS = .88 * BELL_SCALE
BELT_FLAT = WAIST_RADIUS*math.cos(math.pi/8) + .041
EYE_YAW = -19
EYE_HEIGHT = 3.1
EYE_DISTANCE = 1.07
PLAYER_VIEW = (2.5,4.82,11.3)


def portal():
    for sign, side in [(-1,"l"), (1,"r")]:
        x = CLEAR_HALF
        def cheek(name, xy, depth, material):
            h.casting(name+"_"+side, [(sign*(x+u),y) for u,y in xy], depth, material)
        cheek("sole", [(0,0),(1.89,0),(1.89,.29),(1.72,.91),(.18,.91),(0,.66)], 1.98, h.iron())
        cheek("ankle",[(.16,.85),(1.72,.85),(1.69,1.07),(1.38,1.63),
                       (.48,1.63),(.16,1.23)],1.70,h.yellow())
        cheek("stanchion", [(.31,.76),(1.62,.76),(.96,8.60),(-.04,8.60)], 1.32, h.yellow())
        for low,high in [(1.72,4.92),(5.04,7.67)]:
            profile = [(-.44,low+.15),(-.22,low),(.37,low),(.45,low+.16),
                       (.45,high-.29),(.23,high),(-.31,high),(-.44,high-.17)]
            # Follow the taper on the outboard face of the post.
            vertices = [(sign*(x+1.62-(y-.76)*.66/7.84+offset),y,z)
                        for offset in (-.016,.052) for z,y in profile]
            faces = [tuple(range(8)),tuple(range(8,16))]
            for k in range(8):
                a,b = k,(k+1)%8
                faces.append((a,b,b+8,a+8))
            h.mesh("outer_access",vertices,faces,h.iron())
        for z in (-1,1):
            socket_x = sign*(x+.57)
            for cy,height in [(6.12,.9),(7.16,1.10)]:
                box("leg_inspection_cover",(.77,height,.093),(socket_x,cy,z*.676),h.iron(),.045)
            h.eye(f"light_sensor_{side}_{'approach' if z>0 else 'exit'}",socket_x,6.33,z*.708,z,.092)
            for u,y in [(.26,8.48),(.75,8.61),(.84,7.86)]:
                h.bolt(sign*(x+u),y,z*.726,.055)
            gusset = [(.32,.93),(1.52,.93),(1.49,1.35),(1.22,1.79),(.68,1.79)]
            kit.prism("gusset",[(sign*(x+u),y) for u,y in gusset],.075,
                      (0,0,z*.68),h.edge(),axis="z",bevel=.033)
            panel = [(.40,1.13),(1.49,1.13),(1.39,2.52),(1.25,2.84),
                     (1.10,5.38),(.88,5.67),(.27,5.46),(.42,2.66)]
            kit.prism("leg_armour",[(sign*(x+u),y) for u,y in panel],.074,
                      (0,0,z*.681),h.yellow(),axis="z",bevel=.033)
            for u,y in [(.60,1.32),(1.13,1.32),(.65,5.28),(.70,2.61)]:
                h.bolt(sign*(x+u),y,z*.726,.051)

            for low,high,u in [(1.30,2.74,.66),(2.82,5.32,.57)]:
                dark = [(u,low),(u+.39,low),(u+.50,low+.17),(u+.33,high),
                        (u+.06,high),(u-.09,high-.20)]
                kit.prism("inlaid_wear_plate", [(sign*(x+a),b) for a,b in dark],.034,
                          (0,0,z*.728),h.deck_steel(),axis="z",bevel=.012)
            h.stripes(1.63,.65,(sign*(x+.94),.44,z*.992),.62)
            for y in (1.06,1.17,1.28):
                box("ankle_vent",(.58,.041,.026),(sign*(x+.93),y,z*.854),h.deck_steel(),0)
            corner = [(-.27,8.31),(.22,8.86),(.88,8.86),(.96,8.62),
                      (1.02,7.64),(.73,7.53),(.22,8.17),(-.27,8.17)]
            kit.prism("corner_plate", [(sign*(x+u),y) for u,y in corner],.085,
                      (0,0,z*.674),h.yellow(),axis="z",bevel=.026)
    span = 2*(CLEAR_HALF+.86)
    h.solid_box("runway",(span,.74,1.24),(0,BEAM_Y,0),h.iron(),.055)
    h.solid_box("rail_cap",(span,.15,1.37),(0,BEAM_Y+.43,0),h.deck_steel(),.025)
    for z in (-1,1):
        box("lower_flange",(span,.12,.14),(0,BEAM_Y-.29,z*.619),h.edge(),.02)
        for j in range(-3,4):
            box("welded_stiffener", (.075,.53,.08),(j*1.65,BEAM_Y+.01,z*.635),h.edge(),0)
    length = CLEAR_HALF*2-.18
    h.solid_box("strip_channel",(length,.14,.67),(0,BEAM_Y-.40,0),h.recess(),.025)
    # A bevel on the underside presents the same warning to both approaches.
    vertices, faces = [], []
    profile = [(-.305,-.45),(.305,-.45),(.305,-.529),(.20,-.557),(-.20,-.557),(-.305,-.529)]
    for j in range(10):
        start = len(vertices)
        for x in (-length/2+j*length/10+.074, -length/2+(j+1)*length/10-.074):
            vertices.extend((x,BEAM_Y+dy,z) for z,dy in profile)
        count = len(profile)
        faces.extend([tuple(range(start,start+count)),tuple(range(start+count,start+2*count))])
        for k in range(count):
            a,b = start+k,start+(k+1)%count
            faces.append((a,b,b+count,a+count))
    strip = h.mesh("light_beam_strip",vertices,faces,h.red())
    strip.data.materials.append(kit.mat("ruby_lamp_face","F82532",.4,.02,3.2))
    for j in range(10):
        strip.data.polygons[j*(count+2)+5].material_index = 1


def block():
    # Broad-sided octagonal bell, with short tapered shoulders above and below
    # the luminous belt. Orient the flats towards the arriving runner.
    levels = [(-.72,.51),(-.60,.72),(-.34,.88),(.33,.88),(.60,.73),(.72,.53)]
    levels = [(y*BELL_HEIGHT_SCALE,r*BELL_SCALE) for y,r in levels]
    facets = 8
    verts, faces, materials = [], [], []
    vertex_map = {}
    def vertex(xyz):
        key = tuple(round(c,7) for c in xyz)
        if key not in vertex_map:
            vertex_map[key] = len(verts)
            verts.append(xyz)
        return vertex_map[key]

    def point(i, y, r, u):
        a = math.tau * (i+.5) / facets
        b = math.tau * (i+1.5) / facets
        return vertex((r*((1-u)*math.cos(a)+u*math.cos(b)),BLOCK_Y+y,
                       r*((1-u)*math.sin(a)+u*math.sin(b))))

    # Split at the heights where a paint edge crosses a corner. Interpolating
    # between corners (not around the circle) keeps the bell's flats intact.
    def boundaries(y):
        tilt = .81*y + .24
        return [min(1.,max(0.,tilt+k*.5)) for k in range(-4,5)]

    bands = []
    for (ya,ra),(yb,rb) in zip(levels,levels[1:]):
        cuts = [ya] + sorted(y for k in range(-4,5) if ya < (y := (k*.5-.24)/.81) < yb) + [yb]
        for lower,upper in zip(cuts,cuts[1:]):
            radius = lambda y: ra + (rb-ra)*(y-ya)/(yb-ya)
            bands.append((lower,radius(lower),upper,radius(upper)))
    for i in range(facets):
        for ya,ra,yb,rb in bands:
            lower,upper = boundaries(ya),boundaries(yb)
            for k in range(len(lower)-1):
                corners = (point(i,ya,ra,lower[k]),point(i,ya,ra,lower[k+1]),
                           point(i,yb,rb,upper[k+1]),point(i,yb,rb,upper[k]))
                face = tuple(dict.fromkeys(corners))
                if len(face)>=3:
                    faces.append(face)
                    materials.append(k%2)
    for end in (0,-1):
        y,r = levels[end]
        perimeter = [point(i,y,r,u) for i in range(facets) for u in sorted(set(boundaries(y))) if u<1]
        faces.append(tuple(perimeter))
        materials.append(0)
    casting = h.mesh("hook_bell", verts, faces, h.yellow())
    casting.data.materials.append(h.recess())
    for face,material in zip(casting.data.polygons,materials):
        face.material_index = material
    # x/y convex slices through the turned shell. Width at each height follows
    # the eight-sided section clipped by the slab's mid-plane.
    cap = math.cos(math.pi/8)
    ring_z = levels[2][1]*cap
    slices = 11
    for j in range(-(slices//2), slices//2+1):
        z = j * (2*ring_z/slices)
        near = abs(z)
        right = []
        for y,r in levels:
            if near <= r*cap:
                right.append((min(r*cap,r*(math.cos(math.pi/8)+math.sin(math.pi/8))-near),BLOCK_Y+y))
        if len(right) < len(levels):
            for (ya,ra),(yb,rb) in zip(levels,levels[1:]):
                if min(ra,rb)*cap < near < max(ra,rb)*cap:
                    t = (near/cap-ra)/(rb-ra)
                    right.append((near*math.tan(math.pi/8),BLOCK_Y+ya+t*(yb-ya)))
            right.sort(key=lambda point: point[1])
        section = right+[(-x,y) for x,y in reversed(right)]
        kit.hull_prism(f"bell_slice_{j+slices//2}",section,2*ring_z/slices,z,"z")
    warning_belt()


def warning_belt():
    # Follow the eight flats of the bell. Each face has a black gasket holding
    # two separately cut lenses, all operated by a single light_hook_ring.
    rail, lenses = [], []
    rail_faces, lens_faces = [], []
    hot_faces = []
    half = BELT_FLAT*math.tan(math.pi/8)
    for i in range(8):
        angle = math.tau*i/8
        nx,nz = math.cos(angle),math.sin(angle)
        def at(u,dy,r):
            return (r*nx-u*nz,BLOCK_Y+dy,r*nz+u*nx)
        start = len(rail)
        for y,r in [(-.218,BELT_FLAT-.043),(-.184,BELT_FLAT),
                    (.184,BELT_FLAT),(.218,BELT_FLAT-.043)]:
            end = r*math.tan(math.pi/8)
            rail.extend([at(-end,y,r),at(end,y,r)])
        # Each keeper is a closed casting with its back sunk into the bell.
        rail_faces.extend([(start+k,start+k+1,start+k+3,start+k+2) for k in (0,2,4)])
        rail_faces.extend([tuple(start+k for k in loop) for loop in
                           [(0,2,4,6),(1,3,5,7),(0,1,7,6)]])
        for u in (-half/2,half/2):
            w = half*.446
            rim = [(-w,-.100),(-w+.04,-.146),(w-.04,-.146),(w,-.100),
                   (w,.100),(w-.04,.146),(-w+.04,.146),(-w,.100)]
            start = len(lenses)
            for r,width,height in [(BELT_FLAT-.007,1,1),(BELT_FLAT+.008,1,1),
                                   (BELT_FLAT+.012,.77,.63)]:
                lenses.extend(at(u+du*width,y*height,r) for du,y in rim)
            lens_faces.append(tuple(range(start,start+8)))
            for ring in (start,start+8):
                for k in range(8):
                    a,b = ring+k,ring+(k+1)%8
                    lens_faces.append((a,b,b+8,a+8))
            hot_faces.append(len(lens_faces))
            lens_faces.append(tuple(range(start+16,start+24)))
    h.mesh("belt_gasket",rail,rail_faces,h.recess())
    lamps = h.mesh("light_hook_ring",lenses,lens_faces,h.red())
    lamps.data.materials.append(kit.mat("ruby_lamp_face","F82532",.4,.02,3.2))
    for i in hot_faces:
        lamps.data.polygons[i].material_index = 1


def forging():
    # Continuous forged J. Inner and outer stations meet at a pointed nose.
    # Separate convex pieces preserve the open throat in the collision shape.
    stations = [
        ((-.35,4.91),(.04,4.91)), ((-.38,4.52),(-.02,4.52)),
        ((-.46,4.26),(-.13,4.31)), ((-.45,4.02),(-.12,4.20)),
        ((-.32,3.79),(-.02,4.10)), ((-.11,3.65),(.12,4.055)),
        ((.19,LOW),(.27,4.045)), ((.45,3.67),(.42,4.09)),
        ((.66,3.85),(.54,4.18)), ((.75,4.08),(.59,4.29)),
        ((.73,4.29),(.58,4.40)), ((.66,4.47),(.57,4.46)),
        ((.54,4.57),(.54,4.57)),
    ]
    stations = [tuple((x*1.58-.06,LOW+(y-LOW)*1.30) for x,y in station) for station in stations]
    thickness = .53
    # A worn continuous bevel traces the inside and outside of the J even in
    # shadow. Taper the tip in depth as well as elevation, like a forged point.
    verts, faces, materials, loops = [], [], [], []
    for i,(outer,inner) in enumerate(stations):
        half = thickness/2 - max(0,i-8)*.025
        if outer == inner:
            start = len(verts)
            verts.extend((outer[0],outer[1],z) for z in (-half,half))
            loops.append([start]*4+[start+1]*4)
            continue
        loop = []
        for t,z in [(0,-half+.062),(.15,-half),(.85,-half),(1,-half+.062),
                    (1,half-.062),(.85,half),(.15,half),(0,half-.062)]:
            loop.append(len(verts))
            verts.append((outer[0]+t*(inner[0]-outer[0]),outer[1]+t*(inner[1]-outer[1]),z))
        loops.append(loop)
    faces.append(tuple(loops[0]))
    materials.append(0)
    for i,(prev,following) in enumerate(zip(loops,loops[1:])):
        a,b = stations[i]
        c,d = stations[i+1]
        depth = thickness - 2*max(0,i-8)*.025
        kit.hull_prism(f"hook_web_{i}",[a,b,d,c] if c != d else [a,b,c],depth,0,"z")
        for j in range(8):
            k = (j+1)%8
            face = tuple(dict.fromkeys((prev[j],prev[k],following[k],following[j])))
            faces.append(face)
            if j%2 == 0:
                materials.append(2)
            else:
                materials.append(1 if i in (1,3,5,6,9,10) else 0)
    hook = h.mesh("forging",verts,faces,kit.mat("forged_steel","505A62",.52,.36))
    hook.data.materials.append(h.yellow())
    hook.data.materials.append(kit.mat("burnished_forging_edge","B5C1CB",.36,.53,.12))
    for face,material in zip(hook.data.polygons,materials):
        face.material_index = material


def wire_rope(top_x, bottom_x, bottom_y):
    # Three laid strands share one fluted section. Dark valleys rotate with
    # the profile, preserving the twist in the shadow of the trolley.
    dx,dy = bottom_x-top_x,bottom_y-PIVOT
    length = math.hypot(dx,dy)
    ux,uy = -dy/length, dx/length
    steps,sides = 18,9
    verts,faces = [],[]
    valleys = []
    for j in range(steps+1):
        t = j/steps
        for k in range(sides):
            angle = math.tau*(k/sides + length*t/.51)
            r = .060 if k%3 == 0 else .079
            offset = r*math.cos(angle)
            verts.append((top_x+dx*t+ux*offset,PIVOT+dy*t+uy*offset,r*math.sin(angle)))
    for j in range(steps):
        for k in range(sides):
            a,b = j*sides+k,j*sides+(k+1)%sides
            faces.append((a,b,b+sides,a+sides))
            if k%3 == 0:
                valleys.append(len(faces)-1)
    faces.extend([tuple(range(sides)),tuple(range(steps*sides,(steps+1)*sides))])
    with kit.looks_only():
        rope = h.mesh("laid_wire_rope",verts,faces,h.chrome())
    rope.data.materials.append(h.iron())
    for index in valleys:
        rope.data.polygons[index].material_index = 1


def build():
    kit.hull_info(0,(0,0,0))
    portal()
    with kit.moving("trolley",(0,BEAM_Y,0),"translate",(1,0,0),[-4.6,4.6],
                    "Travel horizontally along the top rail."):
        h.solid_box("hoist",(1.64,1.02,1.60),(0,BEAM_Y+.045,0),h.deck_steel(),.08)
        for face in (-1,1):
            z = face*.81
            for wx in (-.96,.96):
                center = (wx,BEAM_Y+.42,face*.55)
                cyl("running_wheel",.38,.28,center,h.recess(),"z",20,.022)
                outline = [(wx+.38*math.cos(math.tau*k/16),BEAM_Y+.42+.38*math.sin(math.tau*k/16))
                           for k in range(16)]
                kit.hull_prism(f"running_wheel_{wx}_{face}",outline,.28,center[2],"z")
                cyl("spindle_face",.24,.040,(wx,BEAM_Y+.42,face*.70),h.edge(),"z",12,.018)
            box("hoist_brow",(1.47,.23,.085),(0,BEAM_Y+.43,face*.812),h.yellow(),.045)
            for sign in (-1,1):
                box("keeper_cheek",(.18,.66,.10),(sign*.78,BEAM_Y+.03,face*.824),h.yellow(),.035)
                h.bolt(sign*.78,BEAM_Y+.22,face*.885,.047)
            h.stripes(1.34,.29,(0,BEAM_Y-.20,z),.37)
            h.eye("light_sensor" if face==1 else "light_sensor_front",
                  0,BEAM_Y+.21,z,face,.106)
        cyl("yoke_axle",.13,.45,(0,PIVOT,0),h.edge(),"z",12,.01)
        with kit.moving("swing",(0,PIVOT,0),"rotate",(0,0,1),[-50,50],
                        "Pendulum rotation at the cable sockets; zero hangs vertically."):
            h.solid_box("sheave_yoke",(.92,.18,.23),(0,PIVOT+.02,0),h.deck_steel(),.045)
            for sign in (-1,1):
                cyl("lead_sheave",.153,.20,(sign*.35,PIVOT+.057,0),h.edge(),"z",12,.012)
            block()
            forging()
            top = BLOCK_Y+.72*BELL_HEIGHT_SCALE
            for sign in (-1,1):
                x = sign*.66
                mid = (x,top+.018,0)
                h.solid_box(f"rope_socket_{sign}",(.30,.22,.37),mid,h.iron())
                cyl("swage",.117,.16,(x,top+.148,0),h.edge(),"y",10,.012)
                kit.hull_box(f"swage_{sign}",(.20,.16,.20),(x,top+.148,0))
                wire_rope(sign*.35,x,top+.207)
            diameter = 2*(BELT_FLAT+.012)
            kit.volume("hook_throw","throw",(diameter,top-LOW,diameter),(0,(top+LOW)/2,0))
