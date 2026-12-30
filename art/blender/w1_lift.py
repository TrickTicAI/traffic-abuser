"""Last Exit harbour bridge. All dimensions and axes are in the game's frame."""
import math

import kit
import hazard_a as hardware
from props import arc, chamfered, circuit, fade, mesh, optical_material, plate


def grey():
    return kit.mat("bridge_gunmetal", "656974", .45, .52)


def oxide():
    return kit.mat("bridge_oxide_enamel", "A64932", .43, .43)


def amber():
    return kit.mat("bridge_hot_amber", "FF881D", .30, .03, 3.6)


def cement():
    return kit.mat("salt_bleached_concrete", "8E8880", .87)


def silver():
    return hardware.rim()


def box(name, size, at, material, bevel=.025, solid=True):
    obj = kit.box(name, size, at, material, bevel)
    if solid:
        kit.hull_box(name, size, at)
    return obj


def brace(name, p, q, width, depth, cross, axis, material, solid):
    """Plate girder between stations in a vertical plane, including its hull."""
    a, b = p
    c, d = q
    k = .5 * width / math.hypot(c-a, d-b)
    u, v = (b-d)*k, (c-a)*k
    outline = [(a+u,b+v),(c+u,d+v),(c-u,d-v),(a-u,b-v)]
    at = (cross,0,0) if axis == "x" else (0,0,cross)
    obj = kit.prism(name, outline, depth, at, material, axis, 0)
    if solid:
        kit.hull_prism(name, outline, depth, cross, axis)
    return obj


def glow(name, x, y, z, rx, ry, material):
    """A feathered lens halo on an XY plane. A vertex-alpha ramp survives glTF."""
    pts, faces, opacity = [(x,y,z)], [], [.46]
    n = 14
    for j,(r,a) in enumerate(((.40,.32),(.64,.14),(.80,.041),(1,0))):
        for i in range(n):
            t = math.tau*i/n
            pts.append((x+rx*r*math.cos(t), y+ry*r*math.sin(t), z))
            opacity.append(a)
            k = 1+j*n+i
            nxt = 1+j*n+(i+1)%n
            faces.append((0,k,nxt) if j == 0 else (k-n,k,nxt,nxt-n))
    return fade(mesh(name, pts, faces, material), opacity)


def red_lens(name, x, y, z, sign, radius):
    """Stepped Fresnel face. The unpowered backing remains when the lens hides."""
    rings = [(sign*d*radius,r*radius) for d,r in
             ((0,.92),(.035,1),(.12,1),(.15,.89),(.16,.78),(.205,.69),(.20,.56),(.25,.40))]
    lens = kit.lathe(name,rings,(x,y,z),hardware.signal(),"z",16)
    lens.data.materials.append(kit.mat("signal_fresnel_core","FF4532",.26,.04,4.0))
    lens.data.materials.append(kit.mat("signal_fresnel_rings","C7150F",.32,.1,1.6))
    for face in lens.data.polygons:
        tier = face.index//16
        face.material_index = 2 if tier in (1,3,5) else 1 if tier>=6 else 0
    return lens


def tower_outline(y):
    """Steel envelope at a deck-relative elevation. Its inboard face is plumb."""
    return 1.85, 7.25-.07*y, 2.40-.0275*y


def tower_frame():
    # Square 500 mm legs follow the linearly tapered envelope on both axes.
    # A short stack of overlapping boxes approximates the reachable oblique
    # segments without filling the open bays between them.
    for outside in (False,True):
        for side in (-1,1):
            vertices = []
            for y in (0,40):
                inner,outer,depth = tower_outline(y)
                x0 = outer-.5 if outside else inner
                z0 = depth-.5 if side>0 else -depth
                vertices.extend([(x0,y,z0),(x0+.5,y,z0),(x0+.5,y,z0+.5),(x0,y,z0+.5)])
            mesh("tower_corner_leg",vertices,[(0,1,2,3),(4,7,6,5),(0,4,5,1),
                 (1,5,6,2),(2,6,7,3),(3,7,4,0)],oxide(),.018)
            for lo in range(0,12,2):
                inner,outer,depth = tower_outline(lo+1)
                x = outer-.25 if outside else inner+.25
                kit.hull_box("lower_leg",(.5,2,.5),(x,lo+1,side*(depth-.25)))
    # All braces meet the real tilted legs. Reachable box-section diagonals
    # are subdivided where the cross axis varies to keep each convex hull snug.
    for lo,hi in ((.55,7.4),(7.4,12),(12,18.7),(18.7,25.0),(25.0,31.9),(31.9,36.1)):
        for side in (-1,1):
            for axis in ("x","z"):
                for reverse in (False,True):
                    def point(y):
                        t = (y-lo)/(hi-lo)
                        if reverse:
                            t = 1-t
                        inner,outer,depth = tower_outline(y)
                        if axis == "x":
                            return ((2*t-1)*(depth-.25), outer-.25 if side>0 else inner+.25)
                        return (inner+.25+t*(outer-inner-.50),side*(depth-.25))
                    # Keep both front panels open for the inset double-ended
                    # signal case. The inboard leg and the case form that bay.
                    start,stop = lo+.06,hi-.06
                    if axis=="z" and lo>=12 and hi<=31.9:
                        # Trim the diagonal where it disappears behind the
                        # cabinet; full X bracing remains on both side walls.
                        if reverse:
                            stop = lo+(hi-lo)*.38
                        else:
                            start = lo+(hi-lo)*.62
                    steps = 2 if lo<12 else 1
                    for j in range(steps):
                        ya = start+(stop-start)*j/steps
                        yb = start+(stop-start)*(j+1)/steps
                        a,ca = point(ya)
                        b,cb = point(yb)
                        cross = (ca+cb)/2
                        obj = brace("cross_brace",(a,ya),(b,yb),.30,.30,cross,
                                    axis,grey(),lo<12)
                        for vert in obj.data.vertices:
                            offset = (vert.co.z-(ya+yb)/2)*(cb-ca)/(yb-ya)
                            if axis=="x":
                                vert.co.x += offset
                            else:
                                vert.co.y -= offset
    for y in (7.4,18.7,31.9):
        inner,outer,depth = tower_outline(y)
        centre = (inner+outer)/2
        for side in (-1,1):
            box("ring_front",(outer-inner,.49,.42),(centre,y,side*(depth-.21)),grey(),0,y<12)
            x = outer-.21 if side>0 else inner+.21
            box("ring_side",(.42,.49,2*depth),(x,y,0),grey(),0,y<12)
            for x,hand in ((inner+.25,1),(outer-.25,-1)):
                # Rivet triangles follow the corners of the clipped gusset.
                outline = chamfered(x+hand*.15,y,.78,.80,.12)
                with kit.looks_only():
                    plate("riveted_gusset",outline,.07,side*(depth+.01),oxide(),0)
                    for dx,dy in ((-.18,-.18),(.17,-.18),(0,.20)):
                        kit.cyl("set_rivet",.062,.038,(x+hand*.15+dx,y+dy,side*(depth+.052)),
                                silver(),"z",6,0)
    # An outboard U-shaped service balcony skirts the counterweight. It
    # returns on both faces and stops short of both countdown cabinets.
    inner,outer,depth = tower_outline(18.7)
    edge = outer+1.04
    gold = hardware.yellow()
    kit.box("service_grate",(1.09,.22,2*depth+1.45),((outer+edge)/2,18.47,0),grey(),.02)
    for side in (-1,1):
        z = side*(depth+.62)
        kit.box("return_grate",(edge-4.05,.22,.75),((edge+4.05)/2,18.47,z),grey(),.015)
        for height in (19.03,19.55):
            kit.box("return_rail",(edge-4.05,.075,.07),((edge+4.05)/2,height,z),gold,0)
        for x in (4.08,(edge+4.05)/2,edge):
            kit.box("balcony_stanchion",(.08,1.10,.08),(x,19.0,z),grey(),0)
    for height in (19.03,19.55):
        kit.box("outer_rail",(.07,.075,2*depth+1.24),(edge,height,0),gold,0)
    for z in (-.85,.85):
        kit.box("balcony_stanchion",(.08,1.10,.08),(edge,19.,z),grey(),0)


def tower():
    cx = 3.15
    kit.out_of_reach("Countdown rack, counterweight guides and sheave house are above the approach roofs.",12)
    px = 4.55
    box("tidal_pier",(5.82,18.00,4.98),(px,-11,0),cement(),.083)
    box("pier_cap",(6.40,2.00,5.60),(px,-1,0),cement(),.085)
    for y in (-18.80,-8.00):
        box("casting_joint",(5.89,.13,5.05),(px,y,0),grey(),.015)
    box("tidal_boot",(5.88,.90,5.04),(px,-19.55,0),kit.mat("tidal_stain","474A47",.81),.03)
    for z in (-1.70,1.70):
        kit.box("quay_lamp_socket",(.11,.44,.88),(1.33,-.52,z),hardware.iron(),.012)
        kit.box("quay_lamp_glass",(.03,.21,.60),(1.266,-.55,z),amber(),.016)
    for x in (2.18,6.93):
        for z in (-2.05,2.05):
            box("cast_foot",(.78,.39,.78),(x,.195,z),grey(),.020)
            for dz in (-.257,.257):
                kit.cyl("anchor_nut",.09,.11,(x,.444,z+dz),silver(),"y",6,0)
    # Lower service cabin inset in the broad foot, with separate access
    # panels and short equipment lights on each approach.
    box("control_housing",(3.76,3.62,3.60),(4.40,1.81,0),grey(),.07)
    for side in (-1,1):
        z=side*1.82
        plate("access_door",chamfered(4.38,1.71,1.86,2.66,.12),.08,z,hardware.iron(),.025)
        for y in (.93,1.13,1.33):
            kit.box("vent_slats",(1.32,.09,.08),(4.38,y,side*1.88),silver(),0)
        kit.box("service_light",(.83,.14,.08),(5.26,3.14,side*1.85),amber(),.01)
        box("bell_box",(1.32,1.32,.64),(cx,6,side*1.54),hardware.black(),.07)
        bell_profile = [(side*k,r) for k,r in ((0,.55),(.04,.56),(.12,.48),(.18,.33))]
        kit.lathe("warning_bell",bell_profile,(cx,6,side*1.77),
                  kit.mat("porcelain_bell","D6D1BE",.38,.22),"z",12)
    flash = []
    for side in (-1,1):
        flash.append(kit.cyl("flasher",.22,.075,(cx,6,side*1.965),amber(),"z",16,.018))
    circuit("light_flash",flash)
    tower_frame()
    for x in (3.03,4.97):
        kit.box("balance_guide",(.16,22,.21),(x,23.12,0),silver(),0)
        kit.cyl("hoist_rope",.07,14,(x,29.6,0),silver(),"y",8,0)
    for i in range(4):
        kit.box("balance_slab",(1.82,.70,1.88),(4.0,19.95+i*.765,0),cement(),0)
    # The ladder follows the outboard leg. Move each rung and cage hoop
    # individually to keep the climber a fixed distance from the sloping wall.
    def ladder_x(y):
        return tower_outline(y)[1]+.27
    for z in (-.32,.32):
        brace("ladder_stile",(ladder_x(12.2),12.2),(ladder_x(36),36),.085,.085,z,"z",silver(),False)
    for i in range(48):
        y = 12.3+i*.50
        kit.box("ladder_rung",(.09,.07,.69),(ladder_x(y),y,0),silver(),0)
    for i in range(8):
        y=13.4+i*3
        arc("ladder_cage",.44,.50,-math.pi/2,math.pi/2,.08,(ladder_x(y),y,0),
            hardware.yellow(),"y",8)
    brace("cage_stringer",(ladder_x(13.4)+.47,13.4),(ladder_x(34.4)+.47,34.4),
          .07,.07,0,"z",hardware.yellow(),False)
    # The carrier still bears on the original cap. The engine house overhangs
    # the outside of the leg, leaving the gate's two saddles where they were.
    kit.box("headstock",(4.18,.48,3.02),(3.94,36.45,0),grey(),.065)
    kit.box("engine_house",(4.00,2.70,2.53),(3.91,38.0,0),oxide(),.09)
    for side in (-1,1):
        z=side*1.35
        kit.box("machinery_glazing",(1.35,.64,.06),(2.86,38.19,z),
                kit.mat("engine_glass","343F47",.30,.38),.026)
        kit.box("eave_lantern",(.79,.13,.13),(2.83,38.88,z),amber(),.018)
        wx=4.79
        arc("sheave_rim",.73,1.14,0,math.tau,.24,(wx,38.34,z),grey(),steps=22)
        for i in range(3):
            kit.box("sheave_spoke",(2.01,.17,.17),(wx,38.34,z),silver(),0,
                    rot=(0,0,i*math.pi/3))
        kit.cyl("sheave_pin",.28,.42,(wx,38.34,z),hardware.yellow(),"z",14,0)
    kit.box("engine_eave",(4.16,.19,2.89),(3.98,39.53,0),grey(),.035)
    kit.box("carrier_seat",(2.60,.43,2.60),(cx,39.785,0),grey(),.032)
    kit.cyl("beacon_base",.26,.15,(5.56,39.69,0),hardware.iron(),"y",12,.015)
    kit.lathe("light_beacon",[(0,.17),(.05,.22),(.20,.20),(.27,.14),(.31,.09)],
              (5.56,39.76,0),hardware.signal(),"y",14)
    # The obstruction marker is much smaller and higher than the deadline.
    glow("fx_glow",5.56,39.96,.29,.65,.65,
         optical_material("headstock_beacon_scatter","FF2414",1,1.6))
    x = cx-.60
    haze = optical_material("bridge_ruby_scatter","FF2314",1,2.1)
    for side in (-1,1):
        # The recessed cabinet spans 12..28 m. Its forward lip is broken
        # around each visor so the lower hood cannot mask the next lamp.
        kit.box("signal_backplane",(2.60,15.92,.47),(2.88,20,side*1.40),hardware.iron(),.09)
        for sx in (-1,1):
            kit.box("cabinet_cheek",(.14,15.88,.48),(2.88+sx*1.23,20,side*1.68),grey(),0)
        for y in (12.20,27.80):
            kit.box("cabinet_lintel",(2.60,.32,.56),(2.88,y,side*1.68),grey(),.025)
    for i in range(5):
        y = 26-i*3
        faces, halos = [], []
        for s in (-1,1):
            z = s*1.75
            kit.cyl("dead_signal",1.06,.26,(x,y,z),hardware.black(),"z",16,0)
            arc("visor",1.04,1.15,.12*math.pi,.88*math.pi,.68,(x,y,s*1.97),
                grey(),steps=10)
            faces.append(red_lens("lamp",x,y,s*1.90,s,.97))
            halos.append(glow("mist",x,y,s*2.35,1.44,1.44,haze))
        circuit("light_count_"+str(i),faces)
        circuit("fx_count_"+str(i),halos)


def boom(broken=False):
    x = -1.70
    pivot = (x,1.15,0)
    white = kit.mat("retro_white","E1DBCC",.39,.22,.13)
    box("anchor_foot",(.68,.16,.83),(x,.08,-.18),cement(),.045)
    profile = [(x-.26,.16),(x+.26,.16),(x+.20,1.33),(x+.11,1.42),(x-.18,1.42)]
    hardware.solid_prism("motor_pedestal",profile,.51,-.30,oxide(),bevel=.032)
    kit.box("access_hatch",(.37,.53,.04),(x,.56,-.025),grey(),.035)
    hardware.bands(x-.30,x+.30,.025,.13,.242,.15,.075,hardware.yellow())
    for s in (-1,1):
        for z in (-.48,.11):
            kit.cyl("anchor_bolt",.048,.05,(x+s*.252,.183,z),silver(),"y",6,0)
    for y in (.44,.54,.64):
        kit.box("hatch_rib",(.23,.027,.026),(x,y,.003),silver(),0)
    for s in (-1,1):
        xx=x+s*.19
        box("flash_housing",(.26,.26,.20),(xx,1.48,-.28),hardware.iron(),.035)
        arc("signal_eyebrow",.112,.137,0,math.pi,.11,(xx,1.48,-.15),grey(),steps=8)
        kit.cyl("light_flash_"+("l" if s<0 else "r"),.104,.033,(xx,1.48,-.16),
                hardware.signal(),"z",12,0)
    with kit.moving("boom",pivot,"rotate",(0,0,1),(0,85),
                    "Breakaway gate. The arm rises toward +y. Its down stop is zero degrees."):
        length = .6 if broken else 3.4
        tip = x+length
        profile = [(x,1.),(tip,1.),(tip,1.30),(x,1.30)]
        if broken:
            profile = [(x,1.),(tip-.085,1.),(tip,1.08),(tip-.12,1.11),
                       (tip-.025,1.23),(tip-.09,1.30),(x,1.30)]
            blade = kit.prism("fractured_blade",profile,.18,(0,0,0),white,"z",.004)
            blade.data.materials.append(silver())
            for face in blade.data.polygons:
                if face.normal.x > .25:
                    face.material_index = 1
            kit.hull_box("blade_stub",(length-.07,.30,.18),(x+(length-.07)/2,1.15,0))
        else:
            box("boom_blade",(length,.30,.18),(x+length/2,1.15,0),
                white,.018)
        if broken:
            for z in (-.075,.075):
                kit.prism("peeled_skin",[(tip-.10,1.17),(tip,1.24),(tip-.08,1.205)],
                          .016,(0,0,z),silver(),"z",0)
        end = tip-(.13 if broken else .015)
        kit.box("breakaway_clamp",(.13,.34,.22),(x+.22,1.15,0),hardware.yellow(),.014)
        for s in (-1,1):
            hardware.bolt(x+.22,1.15,s*.127,.038)
            kit.box("retro_edge",(end-x-.31,.025,.012),((x+.31+end)/2,1.272,s*.108),
                    kit.mat("blade_edge","FFC890",.36,.12,.69),0)
            hardware.bands(x+.08,end,1.015,1.285,s*.095,.63,.20,
                           kit.mat("barrier_vermilion","B93529",.40,.24,.15))
        kit.hull_box("pivot_hub",(.38,.38,.20),(x,1.15,.10))
        kit.cyl("pivot_flange",.235,.14,(x,1.15,.102),grey(),"z",16,.018)
        for i in range(4):
            angle = math.tau*(i+.5)/4
            hardware.bolt(x+.171*math.cos(angle),1.15+.171*math.sin(angle),.175,.036)
        kit.cyl("spindle",.116,.047,(x,1.15,.187),silver(),"z",12,.008)
        # Cranked rear balance cheek is aft of the arm plane on adjacent gates.
        box("balance_crank",(.45,.14,.22),(x-.18,1.15,-.14),grey(),.02)
        box("cast_weight",(.35,.43,.35),(x-.32,1.15,-.29),hardware.yellow(),.04)
        hardware.bands(x-.47,x-.17,1.0,1.29,-.47,.19,.14,hardware.iron())
        lamps = []
        for d in ((.45,) if broken else (.45,1.23,2.01,2.79,3.27)):
            xx=x+d
            for s in (-1,1):
                kit.cyl("stud_bezel",.082,.03,(xx,1.147,s*.109),hardware.black(),"z",10,0)
                lamps.append(kit.cyl("stud",.059,.022,(xx,1.147,s*.131),hardware.signal(),"z",10,0))
        circuit("light_boom",lamps)


def girder(name, x, start, end, width, thickness, material, bevel=.014):
    """A rectangular truss member in the YZ plane, with its oriented box hull."""
    z0,y0 = start
    z1,y1 = end
    dz,dy = z1-z0,y1-y0
    angle = math.atan2(-dy,dz)
    size = (width,thickness,math.hypot(dz,dy))
    at = (x,(y0+y1)/2,(z0+z1)/2)
    kit.box(name,size,at,material,bevel,rot=(angle,0,0))
    kit.hull_box(name,size,at,math.degrees(angle))


def road_plate():
    """One slab with inlaid paint. Every top vertex, including paint, is y=0."""
    lens_centres = [-5.7,-3.8,-1.9,0,1.9,3.8,5.7]
    xs = sorted({-6.6,-5.56,-5.44,-1.87,-1.73,1.73,1.87,5.44,5.56,6.6,
                 *(x+d for x in lens_centres for d in (-.48,.48))})
    zs = [-40,-39.86,-39.31,-39.16,-38,-35,-30,-27,-22,-19,-14,-11,-6,-3,0]
    nx = len(xs)
    points = [(x,0,z) for z in zs for x in xs]
    faces, indices, inserts = [], [], []
    for j in range(len(zs)-1):
        for i in range(nx-1):
            k = j*nx+i
            mid = (xs[i]+xs[i+1])/2
            face = (k,k+nx,k+nx+1,k+1)
            if j==1 and any(abs(mid-x)<.48 for x in lens_centres):
                inserts.append(mesh("flush_tip_lens",[points[v] for v in face],
                                    [(0,1,2,3)],hardware.signal()))
                faces.append(tuple(range(len(points),len(points)+4)))
                points.extend((points[v][0],-.006,points[v][2]) for v in face)
                indices.append(3)
            else:
                faces.append(face)
                edge = 5.44 < abs(mid) < 5.56
                dashed = 1.73 < abs(mid) < 1.87 and j in (4,6,8,10,12)
                indices.append(3 if j<3 else 2 if edge else int(dashed))
    rim = list(range(nx))+[j*nx+nx-1 for j in range(1,len(zs))]
    rim += list(range(nx*len(zs)-2,nx*len(zs)-nx-1,-1))
    rim += [j*nx for j in range(len(zs)-2,0,-1)]
    first = len(points)
    points += [(points[k][0],-.45,points[k][2]) for k in rim]
    for j,k in enumerate(rim):
        n = (j+1)%len(rim)
        faces.append((k,rim[n],first+n,first+j))
        indices.append(3)
    faces.append(tuple(range(first,len(points))))
    indices.append(3)
    obj = mesh("wearing_course",points,faces,kit.mat("wet_wearing_course","41454A",.39,.12))
    for m in (kit.mat("worn_thermoplastic","D9D8D1",.60,.06,.12),
              kit.mat("edge_ochre","CB9946",.56,.05,.10),grey()):
        obj.data.materials.append(m)
    for face,idx in zip(obj.data.polygons,indices,strict=True):
        face.material_index = idx
    kit.hull_box("moving_road",(13.2,.45,40),(0,-.225,-20))
    return inserts


def side_truss(side, fixed):
    x = side*7.20
    z0,z1 = (-6,6) if fixed else (-40,0)
    height = lambda z: 6.0 if fixed else 6.0+z*.075
    length = z1-z0
    box("lower_chord",(.60,.57,length),(x,-.10,(z0+z1)/2),grey(),0 if fixed else .015)
    # Narrow open drainage strip beyond the kerb, outside the vehicle deck.
    box("kerb",(.20,.52,length),(side*6.70,.15,(z0+z1)/2),grey(),0 if fixed else .015)
    inner_light = kit.mat("kerb_reflector","DF9D31",.47,.16,.17)
    for i in range(round(length)):
        z = z0+i+.5
        with kit.looks_only():
            kit.box("grate_bar",(.24,.075,.11),(side*6.88,-.055,z),silver(),0)
        if i%2 == 0:
            stripe = [(z-.46,-.01),(z+.15,-.01),(z+.43,.33),(z-.18,.33)]
            kit.prism("kerb_hazard",stripe,.012,(side*6.594,0,0),inner_light,"x",0)
    inset = 0 if fixed else .025
    girder("upper_chord",x,(z0+inset,height(z0)-.195),
           (z1-inset,height(z1)-.195),.57,.39,oxide(),0 if fixed else .015)
    bays = 4 if fixed else 10
    pitch = length/bays
    for i in range(bays):
        a,b = z0+i*pitch,z0+(i+1)*pitch
        ya,yb = (.10,height(b)-.20) if i%2==0 else (height(a)-.20,.10)
        girder("warren_diagonal",x,(a+.28,ya),(b-.28,yb),.42,.52,oxide())
    for j in range(1,bays):
        z = z0+j*pitch
        y = height(z)-.23 if j%2 else .16
        half = .32 if j%2 else .45
        with kit.looks_only():
            for sx in (-1,1):
                outer = x+sx*.23
                plate_outline = [(z-.58,y),(z-.36,y-half),(z+.36,y-half),
                                 (z+.58,y),(z+.34,y+half*.5),(z-.34,y+half*.5)]
                kit.prism("truss_fishplate",plate_outline,.086,(outer,0,0),grey(),"x",0)
                for dz in (-.30,.30):
                    hardware.bolt(outer+sx*.055,y,z+dz,.078,"x")
    for i in range(bays//2):
        z = z0+(2*i+1)*pitch
        box("vertical_tie",(.22,height(z)-.34,.23),(x,(height(z)-.34)/2,z),
            grey(),.012)
    lenses = []
    for i in range(bays):
        z = z0+(i+.5)*pitch
        y = height(z)-.32
        box("lamp_saddle",(.60,.43,.93),(x,y,z),grey(),.035)
        lenses.append(kit.box("chord_lantern",(.48,.22,.52),(x,y+.235,z),amber(),.037))
        lenses.append(kit.box("approach_lantern",(.47,.26,.11),(x,y,z+.49),amber(),.025))
    if not fixed:
        for z in (z0+.31,z1-.31):
            box("end_post",(.56,height(z)-.19,.51),(x,(height(z)-.19)/2,z),oxide(),.026)
    circuit("light_chord_"+("l" if side<0 else "r"),lenses)


def leaf():
    with kit.moving("leaf",(0,0,0),"rotate",(1,0,0),(0,45),
                    "Entire model rotates with the road, lifting its -z tip."):
        red = road_plate()
        for side in (-1,1):
            side_truss(side,False)
        for i in range(10):
            z = -1.9-i*4
            box("transverse_floorbeam",(14.60,.57,.32),(0,-.65,z),grey(),.025)
        for x in (-3.8,3.8):
            box("longitudinal_stringer",(.28,.55,39.8),(x,-.72,-20),grey(),.015)
        box("striped_nose",(15,.65,.35),(0,-.38,-39.75),hardware.iron(),.035)
        hardware.bands(-7.35,7.35,-.63,-.10,-39.932,1.05,.38,hardware.yellow())
        for x in (-6.96,-5.35,-3.56,-1.78,0,1.78,3.56,5.35,6.96):
            kit.box("nose_bezel",(.59,.29,.036),(x,-.26,-39.955),grey(),.018)
            red.append(kit.box("nose_lens",(.48,.20,.035),(x,-.26,-39.982),
                               hardware.signal(),.023))
        for side in (-1,1):
            x = side*7.20
            box("tip_repeater",(.60,.68,.54),(x,2.70,-39.70),grey(),.05)
            red.append(kit.box("tip_repeater_lens",(.49,.45,.07),(x,2.72,-39.405),
                               hardware.signal(),.04))
        circuit("light_tip",red)


def fixed_span():
    for side in (-1,1):
        side_truss(side,True)
        box("portal_leg",(.55,7.56,.50),(side*7.20,3.78,-2),grey(),.035)
    for x in (-7.20,7.20):
        for dx in (-.16,.16):
            kit.box("portal_fishplate",(.16,.86,.55),(x+dx,7.67,-2),oxide(),.015)
        kit.hull_box("portal_joint",(.50,.86,.55),(x,7.67,-2))
    for y in (7.67,8.82):
        box("portal_flange",(14.94,.32,.54),(0,y,-2),grey(),.025)
    for i in range(8):
        a = -7.20+i*1.8
        ya,yb = (7.70,8.79) if i%2 else (8.79,7.70)
        brace("portal_lacing",(a,ya),(a+1.8,yb),.20,.24,-2,"z",oxide(),True)


def hinge():
    x = 2.14
    box("pier",(2.60,18.55,3.94),(x,-10.725,0),cement(),.075)
    box("pier_coping",(2.85,.60,4.10),(x,-1.17,0),cement(),.055)
    box("soleplate",(2.40,.22,3.52),(x,-.78,0),grey(),.045)
    profile = [(-1.52,-.68),(1.52,-.68),(1.40,.59),(.84,1.27),
               (.46,1.53),(-.52,1.53),(-1.39,.65)]
    hardware.solid_prism("bearing_stand",profile,1.92,x,grey(),"x",.055)
    # Axis intersects the moving leaf's origin at y=z=0. The armour above it
    # houses the grease pump and flasher, mechanically separate from the shaft.
    hood = [(-.93,1.17),(.92,1.17),(.76,2.45),(.52,2.69),(-.59,2.69),(-.95,2.30)]
    hardware.solid_prism("pump_enclosure",hood,1.55,x,oxide(),"x",.055)
    for side in (-1,1):
        face = x+side*.98
        kit.cyl("roller_race",.91,.20,(face,0,0),hardware.iron(),"x",24,.035)
        kit.cyl("bearing_cap",.75,.155,(face+side*.13,0,0),oxide(),"x",20,.035)
        for i in range(8):
            t = i*math.tau/8
            hardware.bolt(face+side*.218,.61*math.cos(t),.61*math.sin(t),.083,"x")
        # Circular axial silhouette, also checked from beneath the deck.
        ring = [(.89*math.cos(math.tau*i/16),.89*math.sin(math.tau*i/16)) for i in range(16)]
        kit.hull_prism("race",ring,.19,face,"x")
        kit.hull_prism("hub",[(a*.83,b*.83) for a,b in ring],.15,face+side*.13,"x")
    kit.cyl("trunnion_spigot",.38,.32,(x-1.28,0,0),silver(),"x",20,.025)
    kit.hull_box("axle",(.32,.59,.59),(x-1.28,0,0))
    for side in (-1,1):
        face = x+side*.79
        kit.prism("service_panel",[(-.64,1.55),(.63,1.55),(.52,2.43),(-.58,2.43)],
                  .09,(face,0,0),hardware.iron(),"x",.023)
        hardware.bands(-.54,.48,1.68,2.25,face+side*.054,.52,.32,hardware.yellow(),"x")
        for z in (-1.37,1.37):
            kit.cyl("hold_down",.115,.13,(x+side*.90,-.61,z),silver(),"y",8,.01)
        for z in (-1.05,1.05):
            rib = [(z-.14,-.60),(z+.14,-.60),(z+.08,.64),(z,.79),(z-.08,.64)]
            kit.prism("cast_web",rib,.22,(x+side*.99,0,0),grey(),"x",0)
    for y in (-19.40,-8.9,-2.18):
        box("pier_seam",(2.63,.105,3.97),(x,y,0),grey(),.01)
    box("beacon_mount",(.61,.14,.60),(x,2.73,0),hardware.iron(),.028)
    kit.lathe("light_flash",[(0,.19),(.025,.23),(.07,.23),(.083,.215),
               (.12,.225),(.16,.21),(.19,.16),(.20,.10)],(x,2.80,0),amber(),"y",12)
    kit.hull_box("beacon",(.37,.20,.37),(x,2.90,0))


def gate():
    kit.no_collision("The portal marks the finish plane. The player passes through its opening.")
    green = kit.mat("exit_signal_green","36FF78",.32,.04,3.40)
    # A 20 m carrier with open webs and paired lower pin connections.
    for side in (-1,1):
        x = side*9.18
        kit.box("saddle_foot",(1.55,.14,1.55),(x,40.07,0),grey(),.028)
        for z in (-.46,.46):
            kit.prism("carrier_saddle",[(x-.68,40.12),(x+.68,40.12),
                       (x+.45,41.02),(x-.42,41.02)],.22,(0,0,z),oxide(),"z",.022)
        kit.box("saddle_cap",(1.18,.15,1.22),(x,40.94,0),grey(),.025)
        for dx in (-.57,.57):
            for z in (-.59,.59):
                kit.cyl("bearing_nut",.09,.09,(x+dx,40.18,z),silver(),"y",6,0)
    for y in (40.40,41.60):
        kit.box("carrier_flange",(20,.33,.87),(0,y,0),grey(),.035)
    for i in range(10):
        x = -9.77+i*1.954
        ya,yb = (40.48,41.52) if i%2==0 else (41.52,40.48)
        brace("carrier_web",(x,ya),(x+1.954,yb),.26,.53,0,"z",oxide(),False)
    # Four rigid pin hangers seat the header immediately beneath the carrier.
    for x in (-7.52,-5.65,5.65,7.52):
        kit.box("hanger_cheek",(.40,.95,.57),(x,40.15,0),oxide(),.05)
        kit.cyl("hanger_pin",.15,.70,(x,40.28,0),silver(),"z",12,.017)
    plate("marquee_case",chamfered(0,38.0,16.32,4.30,.22),.78,0,grey(),.055)
    plate("marquee_seal",chamfered(0,38.0,16.11,4.09,.095),.08,.42,hardware.iron(),.012)
    from w1_lamps import dot_matrix
    face = mesh("light_board",[(-8,36,.47),(8,36,.47),(8,40,.47),(-8,40,.47)],
                [(0,1,2,3)],dot_matrix(16,4))
    uv = face.data.uv_layers.new(name="UVMap")
    for loop in face.data.loops:
        uv.data[loop.index].uv = ((0,0),(1,0),(1,1),(0,1))[loop.vertex_index]
    # A single bright seal around the face has cut corners like the port's
    # variable-message signs. The interior quad remains free for the level.
    from props import frame
    outer = chamfered(0,38.0,16.48,4.48,.21)
    inner = chamfered(0,38.0,16.02,4.02,.014)
    frame("light_frame",outer,inner,.10,.478,green,.012)
    for side in (-1,1):
        label = "l" if side<0 else "r"
        x = side*8
        kit.box("rail_spine",(.43,40.40,.41),(x,20.20,0),hardware.iron(),.035)
        for y in (1.1,6.4,11.7,17.0,22.3,27.6,32.9,38.2):
            kit.box("stand_off",(.85,.24,.30),(x+side*.37,y,-.07),grey(),.018)
            plate("clamp",chamfered(x,y,.54,.59,.10),.11,.203,oxide(),.013)
        # Independent deck-to-carrier lines; the top sections continue behind the board.
        kit.box("light_side_"+label,(.28,41.0,.14),(x,20.5,.255),green,.020)
        arrows = []
        for y in (5.0,19.0,40.95):
            # The top arrow is on a bracket outside the text rectangle,
            # brought in front of the adjacent tower's sheave wheel.
            high = y > 36
            centre = x-side*.67 if high else x-side*.44
            depth = 1.84 if high else .19
            if high:
                kit.box("arrow_outrigger",(.25,.22,1.83),(x,y,.91),grey(),.019)
                kit.box("arrow_cross_arm",(.89,.23,.27),(x-side*.34,y,1.74),grey(),.018)
            shoulder = [(centre+side*u,y+v) for u,v in
                        ((.64,-.88),(.10,-.88),(-.76,0),(.10,.88),(.64,.88),(-.19,0))]
            arrow = [(centre+side*u,y+v) for u,v in
                     ((.49,-.69),(.15,-.69),(-.54,0),(.15,.69),(.49,.69),(-.13,0))]
            plate("arrow_shield",shoulder,.21,depth,grey(),.024)
            arrows.append(plate("direction",arrow,.067,depth+.132,green,.012))
        circuit("light_chevron_"+label,arrows)
    haze = optical_material("exit_green_scatter","1BFF63",1,1.18)
    ring, faces, opacity = [], [], []
    for j,(offset,alpha) in enumerate(((-.58,0),(-.24,.065),(-.09,.22),
                                        (.09,.22),(.26,.070),(.68,0))):
        outline = chamfered(0,38,16.25+2*offset,4.25+2*offset,.16)
        for x,y in outline:
            ring.append((x,y,.55))
            opacity.append(alpha)
        if j:
            for i in range(8):
                a,b = (j-1)*8+i,(j-1)*8+(i+1)%8
                faces.append((a,b,b+8,a+8))
    fade(mesh("fx_glow",ring,faces,haze),opacity)
