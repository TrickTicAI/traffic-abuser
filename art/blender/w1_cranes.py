"""Quayside steelwork. All drawings are in metres in the Godot frame."""
import math

import kit
from hazard_a import bands, bolt, eye, solid_box, solid_prism
from kit import box, cyl, mat, moving, prism
from props import fade, mesh, optical_material

HINGE = (-13.5, 42.0, 0)
CROWN = (-9.0, 69.0)
TIP = -61.5
TAIL = 29.5
TRACK = 3.2

# Display RGB, 0–255. Previous yard red-orange: (186, 66, 38), #BA4226.
YARD_CRANE_PAINT = (242, 191, 44)


def paint():
    return mat("dock_vermilion", "BA4226", .49, .34)


def ochre():
    return mat("sunlit_oxide", "ED7043", .49, .30)


def dark():
    return mat("tarred_steel", "313640", .57, .49)


def iron():
    return mat("worn_steel", "63717B", .44, .52)


def ivory():
    return mat("fog_white", "CFCEC1", .51, .26)


def yellow():
    return mat("hoist_ochre", "EDAC30", .44, .27)


def beacon(name, x, y, z, amber=False, small=False):
    """Keep the lens and its contrasting pedestal legible along the quay."""
    r = .44
    cyl("beacon_foot", r * 1.24, .28, (x, y+.14, z), dark(), "y", 8, 0)
    lens = mat("amber_lens", "FF671D", .28, 0, 3.6) if amber else mat("aviation_red", "FF3529", .31, 0, 8)
    cy = y+.28+r*.825
    cyl(name, r, r*1.65, (x,cy,z), lens, "y", 8, 0, False, radius2=r*.83)
    radius = 3.0 if small else (1.5 if amber else 2.5)
    material = (optical_material("yard_halo", "FF500F", 1, 3.8) if amber else
                optical_material("obstruction_halo", "FF160C", 1, 7.0))
    glow(name.replace("light_beacon","fx_glow"), (x,cy,z), radius, material, crossed=True)


def glow(name, center, radius, material, *, crossed=False, tilt=0, height_scale=1):
    """Cross the obstruction lights for all azimuths. A worklight faces its reflector."""
    x,y,z = center
    verts, faces, alpha = [], [], []
    rings = ((.28,.78),(.65,.23),(1,0)) if crossed else ((.30,.30),(1,0))
    for axis in range(2 if crossed else 1):
        start = len(verts)
        verts.append((x,y,z))
        alpha.append(.98 if crossed else .62)
        for band,(ring,opacity) in enumerate(rings):
            for i in range(8):
                angle = i*math.tau/8
                u,v = ring*radius*math.cos(angle),ring*radius*math.sin(angle)*height_scale
                verts.append((x+u,y+v*math.cos(tilt),z+v*math.sin(tilt)) if axis==0 else (x,y+v,z+u))
                alpha.append(opacity)
            for i in range(8):
                a=start+1+band*8+i
                b=start+1+band*8+(i+1)%8
                faces.append((a-8,a,b,b-8) if band else (start,a,b))
    fade(mesh(name,verts,faces,material),alpha)


def flood(name, x, y, z, face, width=1.65, *, yard=False):
    """Recess a frosted lens into an angled, black-backed worklight."""
    tilt = face * .60
    box("flood_shell", (width+.32,.62,.74), (x,y,z), dark(), .10, rot=(tilt,0,0))
    lens = (mat("yard_work_lens","FFF6E4",.27,.05,4.4) if yard else
            mat("flood_daylight","FFEDCB",.27,.05,4.4))
    halo = (optical_material("yard_work_halo","FFF1D9",1,1.9) if yard else
            optical_material("flood_halo","FFE1AD",1,2.75))
    box(name, (width,.43,.09), (x,y-.23,z+face*.31), lens, .04, rot=(tilt,0,0))
    glow(name.replace("light_", "fx_glow_"), (x,y-.33,z+face*.45), 1.5,
         halo, tilt=tilt, height_scale=.62 if yard else 1)


def web(name, a, b, width, depth, plane, material, axis="z", bevel=0):
    """Plate in one elevation with square-cut ends. a,b are (run,height)."""
    dx, dy = b[0]-a[0], b[1]-a[1]
    factor = width / (2*math.hypot(dx,dy))
    u, v = -dy*factor, dx*factor
    profile = [(a[0]+u,a[1]+v),(b[0]+u,b[1]+v),(b[0]-u,b[1]-v),(a[0]-u,a[1]-v)]
    centre = (0,0,plane) if axis == "z" else (plane,0,0)
    return prism(name, profile, depth, centre, material, axis, bevel)


def stakes(x, z, size=1):
    """Double-ended buffer with diagonal enamel and exposed dark cheeks."""
    face = 1 if z > 0 else -1
    box("buffer_cheek", (1.84*size,.72,.09), (x,1.77,z), dark(), .04)
    bands(x-.84*size,x+.84*size,1.48,2.05,z+face*.05,.63,.36,yellow())


def wheel_pack(x, z, radius, width, rail=False):
    """A wheel tread and inboard/outboard hubs. The prism matches its flats."""
    h = radius + (.16 if rail else 0)
    tyre = dark() if rail else mat("yard_tyre", "202128", .86, .05)
    ring = [(z+radius*math.cos(i*math.tau/12),h+radius*math.sin(i*math.tau/12)) for i in range(12)]
    solid_prism("flanged_wheel" if rail else "pneumatic", ring, width, x, tyre, "x", 0 if rail else .025)
    for sign in (-1,1):
        cyl("axle_end", radius*.57, .095, (x+sign*(width/2+.03),h,z), iron(), "x", 10, 0)


def portal():
    # The sills and running gear sit well outside the paved edge.
    for side in (-1,1):
        x = side*13.5
        solid_box("rail", (.48,.16,25.4), (x,.08,0), iron(), .035)
        solid_box("sill", (1.86,1.36,23.8), (x,2.09,0), dark(), .10)
        for face in (-1,1):
            z = face*9
            for dz in (-1.25,1.25):
                wheel_pack(x,z+dz,.91,1.16,rail=True)
            solid_box("bogie_cap", (2.26,.96,5.55), (x,2.76,z), paint(), .12)
            solid_box("pin_plinth", (2.52,.60,2.65), (x,3.48,z), iron(), .09)
            solid_box("portal_leg", (2.58,8.35,2.34), (x,7.825,z), paint(), .12)
            box("portal_shoulder", (2.58,2.35,2.34), (x,13.175,z), paint(), .12)
            stakes(x,face*11.92)
        box("side_portal", (2.28,1.75,19.90), (x,14,0), paint(), .095)
    for side in (-1,1):
        z = side*9
        profile=[(-14.64,12.7),(-12.8,12.7),(-10.5,13.1),(10.5,13.1),(12.8,12.7),
                 (14.64,12.7),(14.64,15.38),(-14.64,15.38)]
        prism("quay_portal",profile,2.34,(0,0,z),ochre(),"z",.095)
        for hand in (-1,1):
            x = hand*13.5
            for dy in (12.98,14.98):
                for dx in (-.73,.73):
                    bolt(x+dx,dy,z+side*1.185,.13)


def service_ladder(x, z, base, end):
    with kit.looks_only():
        for dx in (-.54,.54):
            box("ladder_stile",(.14,end-base,.15),(x+dx,(base+end)/2,z),yellow(),0)
        for i in range(math.floor((end-base)/.52)):
            box("rung",(1.13,.10,.12),(x,base+.32+i*.52,z),iron(),0)
        # Cage half-hoops turn the corner with three bold bars.
        for y in range(math.ceil(base+2),math.floor(end),2):
            for dx in (-.60,.60):
                box("cage_return",(.09,.11,.64),(x+dx,y,z+.24),dark(),0)
            box("cage_band",(1.29,.11,.10),(x,y,z+.56),yellow(),0)


def stair_tower():
    """Sawtooth flights on the front landside frame, reached from the 14 m portal."""
    z=7.55
    for x in (7.55,14.38):
        for depth in (-.93,.93):
            box("stair_standard",(.22,26.5,.22),(x,28.38,z+depth),dark(),0)
    for i in range(7):
        y=15.34+3.72*i
        a,b=(7.65,14.27) if i%2==0 else (14.27,7.65)
        web("stringer",(a,y),(b,y+3.72),.34,1.91,z,dark())
        web("handrail",(a,y+.89),(b,y+4.61),.12,.13,z+.91,yellow())
        for j in range(6):
            t=(j+.5)/6
            box("stair_nosing",(1.14,.15,1.82),(a+(b-a)*t,y+3.72*t+.12,z),iron(),0)
        box("landing",(1.80,.31,2.18),(b,y+3.72,z),ochre(),0)
        if i in (0,3,6):
            box("light_stair_"+str(i+1),(.98,.23,.13),(b,y+3.74,z+1.13),
                mat("stair_sodium","FFA447",.38,0,3.2),.025)
        box("guardpost",(.13,.99,.13),(b,y+4.19,z+.91),yellow(),0)
    box("bridge_landing",(2.0,.35,4.7),(14.27,41.37,5.66),dark(),.05)


def portal_fittings():
    service_ladder(-13.5,10.56,3.3,15.65)
    for x,side in ((-13.5,"l"),(13.5,"r")):
        for z in (-9,9):
            box("socket",(2.72,1.23,2.47),(x,4.13,z),dark(),.055)
            bands(x-1.2,x+1.2,3.64,4.60,z+math.copysign(1.25,z),.84,.52,yellow())
            box("splice_plate",(2.02,.86,.08),(x,7.8,z+math.copysign(1.19,z)),ochre(),.025)
        flood("light_flood_portal_"+side,x*.70,12.88,9.73,1,1.17)
    # A route from the waterside ladder across the front portal to the stair.
    box("portal_catwalk",(22.2,.23,1.22),(-2.80,15.4,9.88),dark(),.04)
    box("rail",(22.1,.16,.13),(-2.80,16.51,10.4),yellow(),0)
    for x in range(-13,9,3):
        box("standard",(.13,1.12,.13),(x,15.96,10.40),iron(),0)
    for sign,side in ((-1,"l"),(1,"r")):
        x=sign*13.5
        box("leg_witness",(1.65,.42,.08),(x,5.50,10.19),dark(),.025)
        box("light_marker_"+side,(1.14,.18,.05),(x,5.51,10.245),
            mat("clearance_amber","FF9226",.31,0,2.6),.02)
        cheek=[(sign*u,y) for u,y in ((10.99,13.16),(12.48,12.13),(14.60,12.13),(14.60,14.56),(12.52,14.56))]
        prism("portal_gusset",cheek,.22,(0,0,10.18),dark(),"z",.035)
        for u,y in ((12.58,12.56),(14.04,12.56),(12.58,14.07),(14.04,14.07)):
            bolt(sign*u,y,10.305,.165)
    stair_tower()


def upper_legs():
    # Four raking box sections converge from the full rail footprint to the narrow trolley track.
    for x in (-13.5,13.5):
        for sign in (-1,1):
            web("raking_leg",(sign*9,14.5),(sign*TRACK,42),2.58,2.64,x,paint(),"x",.13)
    for z in (-TRACK,TRACK):
        web("knee",(-13.5,41.6),(-2,32.8),1.05,1.18,z,ochre(),bevel=.06)
        web("knee",(-2,32.8),(13.5,41.6),1.05,1.18,z,ochre(),bevel=.06)
        web("kingpost",(-2,32.8),(-2,42),.8,1.04,z,dark(),bevel=.05)


def track_and_mast():
    for z in (-TRACK,TRACK):
        prism("backreach", [(-14.4,40.8),(25.2,40.8),(TAIL,41.8),(TAIL,43.35),
                            (18,44.0),(-14.4,43.6)], 1.3,(0,0,z),paint(),"z",.09)
        box("trolley_rail",(43.5,.28,1.53),(7.68,40.83,z),dark(),.045)
        web("mast_fore",(-13.5,43.0),CROWN,1.56,1.46,z,ochre(),bevel=.08)
        web("mast_back",(5.5,43.3),CROWN,1.20,1.42,z,paint(),bevel=.07)
        web("backstay",CROWN,(27.1,43.4),.49,.60,z,dark())
    for x in (-12,-1,10,22,28):
        box("crosshead",(1.55,1.25,7.6),(x,42.7,0),dark(),.08)
    box("mast_head",(2.80,1.30,8.1),(-9,69.38,0),dark(),.14)
    beacon("light_beacon_apex",-9,70.03,2.9)
    beacon("light_beacon_back",28.2,43.53,TRACK)
    for i,x in enumerate((-8,8,24)):
        flood("light_flood_girder_"+str(i+1),x,40.45,TRACK,1)
    # Service deck and differently pitched sheet-metal machinery enclosure.
    box("engine_deck",(13,.65,8.8),(17,44.05,0),dark(),.09)
    prism("motor_house",[(11.5,44.35),(22.55,44.35),(22.55,47.7),
                         (21.3,48.68),(12.12,48.68),(11.5,47.75)],6.35,(0,0,0),ivory(),"z",.12)
    box("weather_cap",(11.54,.38,6.84),(17.03,48.8,0),ochre(),.10)
    for y in (44.99,45.53):
        box("gallery_rail",(13.02,.11,.12),(17,y,4.25),yellow(),0)
    for x in (10.62,13.84,17,20.16,23.38):
        box("gallery_post",(.13,1.19,.13),(x,44.97,4.25),dark(),0)
    for z in (-3.21,3.21):
        box("door_panel",(5.05,2.03,.11),(15.18,46.55,z),dark(),.07)
        for x in (13.15,14.15,15.15,16.15,17.15):
            box("louvre",(.45,1.62,.17),(x,46.54,z*1.022),iron(),0)


def boom_arm():
    x0=HINGE[0]
    for z in (-TRACK,TRACK):
        box("bottom_chord",(48,.89,1.12),((TIP+x0)/2,41.68,z),paint(),.08)
        # The outer end shallows toward the snout. Alternating webs leave open sky.
        stations=[x0-i*8 for i in range(7)]
        crown=[45.9,45.9,45.7,45.5,45.16,44.40,43.45]
        for i in range(6):
            web("top_chord",(stations[i],crown[i]),(stations[i+1],crown[i+1]),.64,.75,z,ochre())
            ends = (42.03,crown[i+1]) if i%2 == 0 else (crown[i],42.03)
            web("boom_web",(stations[i],ends[0]),(stations[i+1],ends[1]),.55,.66,z,paint())
        for x in (TIP,x0):
            web("end_stile",(x,41.7),(x,43.5 if x==TIP else 45.9),.79,1.0,z,paint())
    for i,x in enumerate((TIP+.4,TIP+16,TIP+32,x0)):
        box("diaphragm",(1.04,.74,7.1),(x,41.88,0),dark(),.055)
        if i<3:
            flood("light_flood_boom_"+str(i+1),x,41.37,2.86,1)
    for x,y in ((-54,44.45),(-33.5,45.6)):
        for z in (-TRACK,TRACK):
            cyl("pendant_clevis",.85,.93,(x,y,z),ochre(),"z",10,0)
            cyl("lug_pin",.34,1.07,(x,y,z),dark(),"z",8,0)
    cyl("hinge_pin",1.16,8.85,HINGE,iron(),"z",12,.05)
    beacon("light_beacon_tip",TIP+.28,43.7,TRACK)


def pendants():
    # The two independent pairs share the masthead. Keep each set independently
    # poseable so a parked, raised boom has its rigging attached at both ends.
    for name, x, y in (("pendant_outer",-54.0,44.45),("pendant_inner",-33.5,45.6)):
        with moving(name,(*CROWN,0),"aim",(0,0,1),note="Rotate about masthead and scale along each stay to follow its boom lug."):
            for z in (-TRACK,TRACK):
                web("pendant",CROWN,(x,y),.58,.48,z,iron())


def carriage(x, rail_y, grip_y, travel, drop):
    """Origin of the lower assembly is the ISO corner engagement plane."""
    with moving("trolley",(x,rail_y,0),"translate",(1,0,0),travel,"Travel in metres along the main girder."):
        box("trolley_bridge",(4.8,1.34,7.65),(x,rail_y,0),dark(),.18)
        box("winch_motor",(3.39,1.06,3.32),(x,rail_y+.90,0),ochre(),.15)
        for z in (-3.64,3.64):
            box("runner_bogie",(4.96,1.09,.70),(x,rail_y+.36,z),yellow(),.14)
            for dx in (-1.52,1.52):
                cyl("guide_roller",.46,.18,(x+dx,rail_y+.38,z*1.10),dark(),"z",12,.025)
        cab_z=4.05
        prism("cab",[(x-2.03,rail_y-.52),(x+.59,rail_y-.52),(x+.59,rail_y-2.39),
                     (x+.1,rail_y-2.78),(x-1.52,rail_y-2.78),(x-2.03,rail_y-2.16)],2.33,(0,0,cab_z),yellow(),"z",.12)
        box("light_cab",(2.13,1.30,.075),(x-.70,rail_y-1.47,cab_z+1.18),
            mat("cab_glass","58A9B3",.23,.33,.60),.14)
        box("cab_mullion",(.13,1.38,.09),(x-.33,rail_y-1.47,cab_z+1.23),dark(),.02)
        box("cab_visor",(2.54,.23,.64),(x-.72,rail_y-.70,cab_z+1.25),dark(),.045)
        eye(x+.12,rail_y-2.36,cab_z+1.22,1,.31)
        line_top=rail_y-.52
        with moving("hoist_lines",(x,line_top,0),"scale",(0,1,0),note="Scale Y by (rest length - spreader offset) / rest length."):
            for dx in (-.88,.88):
                for z in (-2.63,2.63):
                    box("hoist_rope",(.135,line_top-grip_y-.70,.135),(x+dx,(line_top+grip_y+.70)/2,z),iron(),0)
        with moving("spreader",(x,grip_y,0),"translate",(0,1,0),drop,"Container top mounts at this origin."):
            for dx in (-.88,.88):
                box("head_beam",(.38,.63,11.78),(x+dx,grip_y+.41,0),yellow(),.065)
            for z in (-5.82,-2.63,2.63,5.82):
                box("spreader_cross",(2.42,.68,.43),(x,grip_y+.34,z),yellow(),.06)
                for dx in (-.89,.89):
                    box("twistlock",(.44,.26,.51),(x+dx,grip_y+.13,z),dark(),.035)


def sts():
    portal()
    kit.out_of_reach("The carrier frame and bridge above the portal are inaccessible from traffic.", 12)
    portal_fittings()
    upper_legs()
    track_and_mast()
    with moving("boom",HINGE,"rotate",(0,0,-1),[0,80],"Elevate the -X jib about the hinge Z line, clockwise from +Z."):
        boom_arm()
    pendants()
    carriage(-21,40.40,31.30,[-36,46],[-10,5.5])

def scale_boxes():
    """A 3.2 m van and a 40-foot container in the review render only."""
    box("scale_van", (2.5,3.2,5.1), (0,1.6,8.8), mat("scale_van","929DA5"), .14)
    box("scale_container", (2.44,2.6,12.2), (7.4,1.3,-1), mat("scale_container","41797F"), .035)


def yard_power_pack(x):
    """Diesel-electric genset at axle height between the landside wheel packs."""
    solid_box("generator_bed",(1.76,.34,4.75),(x,2.83,0),iron(),.065)
    solid_box("generator",(1.79,2.45,4.51),(x,4.16,0),ivory(),.13)
    for face in (-1,1):
        box("engine_vent",(.09,1.25,3.30),(x+face*.91,4.29,0),dark(),.045)
        for z in (-1.27,-.76,-.25,.26,.77,1.28):
            box("louvre",(.10,1.02,.18),(x+face*.98,4.29,z),iron(),.025)
    solid_box("service_hood",(2.02,.27,4.64),(x,5.43,0),ochre(),.06)


def yard_leg_plate(name, outline, depth, x, material, bevel):
    """Split each convex leg plate at the 12 m reach limit with a matching solid cut."""
    for lower in (True,False):
        clipped=[]
        for a,b in zip(outline,outline[1:]+outline[:1]):
            inside=(a[1]<12)==lower
            if inside:
                clipped.append(a)
            if (a[1]<12)!=(b[1]<12):
                t=(12-a[1])/(b[1]-a[1])
                clipped.append((a[0]+(b[0]-a[0])*t,12))
        if lower:
            solid_prism(name,clipped,depth,x,material,"x",bevel)
        else:
            prism(name+"_upper",clipped,depth,(x,0,0),material,"x",bevel)


def yard_leg_details(x, sign, side):
    # Taper-matched armour collars on both ends of each two-sided tyre frame.
    def edges(y):
        t=(y-2.94)/(18.9-2.94)
        return (3.75-1.49*t, 5.72-1.52*t)

    for face in (-1,1):
        for y0,y1 in ((3.12,4.83),(11.94,13.20),(17.22,18.47)):
            inner,outer=edges(y0)
            top_inner,top_outer=edges(y1)
            outline=[(face*(inner-.055),y0),(face*(outer+.055),y0),
                     (face*(top_outer+.055),y1),(face*(top_inner-.055),y1)]
            prism("leg_sleeve",outline,2.25,(x,0,0),dark(),"x",.055)
        name=f"light_marker_{side}_{'front' if face>0 else 'rear'}"
        box(name,(1.24,.17,.045),(x,4.56,face*(edges(4.56)[1]+.089)),
            mat("clearance_amber","FF9226",.31,0,2.6),.02)
        # Lay the warning enamel flush along the slope of the black collar.
        first_band=len(kit.parts)
        bands(x-1.03,x+1.03,-.52,.52,0,.94,.59,yellow())
        for band in kit.parts[first_band:]:
            band.location=kit.g(0,3.79,face*(edges(3.79)[1]+.073))
            band.rotation_euler.x=face*math.atan(edges(4)[1]-edges(3)[1])
        za,zb=face*(edges(6.3)[1]+.045),face*(edges(9.6)[1]+.045)
        web("clearance_frame",(za,6.3),(zb,9.6),.077,.43,x,dark(),"x")
        web(f"light_strip_{side}_{'front' if face>0 else 'rear'}",
            (za+face*.045,6.48),(zb+face*.045,9.41),.035,.25,x,
            mat("reflective_ivory","FFECCC",.39,.03,1.55),"x")
        # These knees terminate on the wheel uprights outboard of the drive course.
        a=(face*3.64,15.2)
        b=(0,10.3)
        dy, dz=b[1]-a[1], b[0]-a[0]
        t=.26/math.hypot(dz,dy)
        u,v=-dy*t,dz*t
        profile=[(a[0]+u,a[1]+v),(b[0]+u,b[1]+v),(b[0]-u,b[1]-v),(a[0]-u,a[1]-v)]
        yard_leg_plate("drive_frame_knee",profile,.66,x,ochre(),.04)
    solid_box("knee_tie",(.67,.59,8.32),(x,10.28,0),dark(),.055)
    if sign<0:
        box("ladder_head_platform",(1.60,.24,3.25),(x,18.84,4.62),iron(),.04)
        for depth in (4.9,5.85):
            box("landing_rail",(1.54,.13,.13),(x,19.77,depth),yellow(),0)
            for dx in (-.69,.69):
                box("guardpost",(.13,.95,.13),(x+dx,19.31,depth),yellow(),0)


def rtg():
    first_part = len(kit.parts)
    kit.out_of_reach("The elevated yard bridge and reeving are set dressing above traffic.",12)
    for sign, side in ((-1,"l"),(1,"r")):
        x=sign*10.55
        solid_box("yard_sill",(1.92,1.16,13.96),(x,2.04,0),dark(),.12)
        for face in (-1,1):
            for offset in (-1.06,1.06):
                wheel_pack(x,face*4.69+offset,1.14,1.78)
            solid_box("rocker",(2.08,.83,4.61),(x,2.63,face*4.69),paint(),.12)
            # Toe and shoulder are vertical at the road-facing side (x = +/-9.50).
            profile=[(face*z,y) for z,y in ((3.75,2.94),(5.72,2.94),(4.20,18.9),(2.26,18.9))]
            yard_leg_plate("yard_leg",profile,2.1,x,paint(),.11)
            for y,z in ((3.35,4.72),(12.7,3.81),(17.92,3.33)):
                cyl("hinge_boss",.54,.12,(x+sign*1.08,y,face*z),dark(),"x",10,.025)
            stakes(x,face*7.0)
        yard_leg_details(x,sign,side)
        box("end_truck",(2.58,1.54,9.56),(x,19.08,0),ochre(),.13)
        box("cap",(2.68,.47,9.78),(x,20.02,0),dark(),.085)
        beacon("light_beacon_"+side,x,20.25,3.83,amber=True)
    for face in (-1,1):
        z=face*TRACK
        profile=[(-11.6,18.38),(-9.4,18),(9.4,18),(11.6,18.38),
                 (11.6,20.03),(8.93,20.74),(-8.93,20.74),(-11.6,20.03)]
        prism("yard_girder",profile,1.25,(0,0,z),ochre(),"z",.13)
        box("rail_flange",(22.14,.32,1.56),(0,18.26,z),dark(),.055)
        for i,x in enumerate((-7.8,7.8)):
            flood(f"light_flood_{'front' if face>0 else 'rear'}_{i+1}",x,18.51,z+face*.54,face,1.18,yard=True)
    yard_power_pack(10.55)
    service_ladder(-10.55,5.89,3.20,18.80)
    for face in (-1,1):
        z=face*(TRACK+.66)
        for side in (-1,1):
            x=side*6.9
            box("bumper_panel",(4.35,.72,.10),(x,19.51,z),dark(),.045)
            bands(x-2.07,x+2.07,19.22,19.80,z+face*.06,.88,.46,yellow())
        box("girder_cap",(19.7,.24,1.51),(0,20.72,face*TRACK),dark(),.055)
    carriage(0,19.54,16.95,[-7,7],[-12,0])
    paint_yard_steel(kit.parts[first_part:])


def paint_yard_steel(parts):
    """One enamel for the RTG frame, cabinet, rails and lifting gear."""
    enamel = mat("yard_crane_paint", tuple(c / 255 for c in YARD_CRANE_PAINT), .49, .30)
    coatings = {paint(), ochre(), yellow(), ivory()}
    for obj in parts:
        if obj.data.materials[0] not in coatings or obj.name.startswith("enamel_band"):
            continue
        # The workshop names its joined meshes after slot zero. Keep those
        # stable and bind the painted faces to the shared yard enamel instead.
        obj.data.materials.append(enamel)
        for face in obj.data.polygons:
            face.material_index = 1


def far(angle):
    """Long-distance paired portals. The same hinge, masthead and reaches as the hero."""
    kit.no_collision("Placed on the distant quay beyond every route and landing.")
    for x in (-13.5,13.5):
        box("sill",(2.55,2.10,23.8),(x,1.05,0),dark(),0)
        for s in (-1,1):
            box("pier",(2.58,13.4,2.56),(x,8,s*9),paint(),0)
            web("raker",(s*9,14),(s*TRACK,42.1),2.44,2.65,x,paint(),"x")
    for s in (-1,1):
        box("portal",(29.15,2.65,2.54),(0,14,s*9),ochre(),0)
    box("bridge",(43.8,2.68,7.22),(7.64,42.25,0),paint(),0)
    box("house",(11.45,4.55,6.7),(17.2,45.85,0),ivory(),0)
    for z in (-TRACK,TRACK):
        web("haunch",(-13.5,41.7),(-2,32.8),1.38,1.2,z,ochre())
        web("haunch",(-2,32.8),(13.5,41.7),1.38,1.2,z,ochre())
        web("suspender",(-2,32.8),(-2,42),1.04,1.1,z,dark())
    box("house_roof",(12.1,.53,7.04),(17.2,48.22,0),ochre(),0)
    box("house_vents",(4.9,1.49,.16),(17.9,46.4,3.39),dark(),0)
    park=9 if angle else -26
    box("trolley",(4.6,2.1,7.7),(park,41,0),dark(),0)
    box("cab",(2.2,2.6,2.6),(park-1.0,39.2,3.8),yellow(),0)
    for dx in (-.94,.94):
        box("rope",(.26,8.4,.40),(park+dx,35.9,0),iron(),0)
    box("landed_head",(2.56,.88,11.8),(park,31.39,0),yellow(),0)
    r=math.radians(angle)

    def lifted(x,y):
        dx,dy=x-HINGE[0],y-HINGE[1]
        return (HINGE[0]+dx*math.cos(r)+dy*math.sin(r),HINGE[1]-dx*math.sin(r)+dy*math.cos(r))

    for z in (-TRACK,TRACK):
        web("tower",(-13.5,42.7),CROWN,1.80,1.65,z,ochre())
        web("tower",(5.5,43),CROWN,1.40,1.52,z,paint())
        web("backstay",CROWN,(27.2,43.4),.73,.68,z,dark())
        web("forependant",CROWN,lifted(-54,44.45),.73,.68,z,iron())
        web("luffing_chord",lifted(*HINGE[:2]),lifted(TIP,42),1.37,1.2,z,paint())
        web("upper_chord",lifted(HINGE[0],45.75),lifted(TIP,43.55),.84,.82,z,ochre())
        for i in range(4):
            u,v=i/4,(i+1)/4
            a=lifted(HINGE[0]-48*u,42 if i%2==0 else 45.75-2.2*u)
            b=lifted(HINGE[0]-48*v,45.75-2.2*v if i%2==0 else 42)
            web("diagonal",a,b,.82,.69,z,paint())
    box("mast_head",(2.80,1.3,8.10),(-9,69.38,0),dark(),0)
    beacon("light_beacon_apex",-9,70.03,TRACK,small=True)
    beacon("light_beacon_back",28.4,43.59,TRACK,small=True)
    x,y=lifted(TIP,43.62)
    beacon("light_beacon_tip",x,y,TRACK,small=True)
