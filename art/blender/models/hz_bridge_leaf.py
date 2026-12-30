"""Two-lane bascule at rest. Traffic approaches the +z hinge. The asphalt is
deadly road; only the independent pier caps are landings. The 18 m leaf and
drive stand beside the road. Only the moving deck enters the pit.
R1-R4 established the deck, hinge, walkable piers and warning parts, then
refined the original small sector, heel, counterweight and end lights.
R5 rebuilt the A-frame stands, open toothed quadrant and counterweight at
machinery scale. Deepened the road girder and fitted round lamps on its nose.
R6 turned the eye view toward the free edge, opened the approach framing,
strapped the counterweight, plated the piers and simplified the round optics.
R7 exposed the girder stringers and crossbeams below the asphalt, carried the
red warning around both corners and raised the review camera to show the deck.
R8 matched the picture's broadside raised angle, showed a longer run of side
optics and put the asphalt aggregate from the approved deck onto the road.
R9 backed the raised camera away to leave clearance around the counterweight.
R10 stood the four stepped feet on road grade, raised the trunnion bearings and
fitted a fixed-centre pinion meshing with an above-grade sector. The offset
coupling through the A-frame and the high rear ballast follow the deck hinge.
R11 carried the black warning bands over the sloped toe plates facing traffic,
brightened the meshing pinion face and simplified the bearing castings.
R12 fitted inspection covers on the approach faces of the raked legs and
lifted the spoke colour so the rotating web reads against the fixed stand.
Second look R13. The wide casting in the first render buried the striped
shoes and hatch. Cut its inclined face back and split the shoes round it.
The round bearing gained a bolted flange and the ballast got a cheek keeper.
R14. The raised sheet showed a rusty orange block and a flat fascia. Restored
the enamel colour, reduced the reference grain and broke the underside into
tapered webs, diagonal stiffeners and a separate lower flange.
R15. In the night roof view the ballast and warning feet almost vanished.
Gave the enamel a low reflective return, broadened the balance lever into a
clevis palm on the weight and exposed the metal journal inside the flange.
R16. The rest sheet clipped the outside of the enlarged ballast. Backed both
cameras off and added raised returns around the pier inspection lids to
catch light on the face a truck actually approaches.
To reproduce the 20-degree sheet, set TA_BRIDGE_REVIEW_RAISED=1 with make.py
and omit --export. Both the lip and its side repeaters stay on the moving leaf.
"""
import math
import os
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix

import kit
import hazard_a as h
from w1_hazards2 import finish_metal

WIDTH, LENGTH = 7.6, 18.0
X, HINGE = WIDTH/2, LENGTH/2
PIER_X, PIER_W, PIER_TOP = 5.13, 1.88, 4.75
DRIVE_X = PIER_X + 2.04
PIVOT = (0,0,HINGE)
MAX_ANGLE = 20
SECTOR_TEETH, PINION_TEETH = 60, 12
PITCH_MODULE = .10
SECTOR_RADIUS = PITCH_MODULE*SECTOR_TEETH/2
PINION_RADIUS = PITCH_MODULE*PINION_TEETH/2
AXLE_Y = SECTOR_RADIUS+PINION_RADIUS
EYE_YAW, EYE_DISTANCE, EYE_HEIGHT = 85, 1.17, 7.15
EYE_TARGET = (1.2,2.1,2.6)
PLAYER_EYE = (1.8,4.82,29)
PLAYER_LOOK = (0,1.95,5.0)


def side(points):
    """Station and elevation relative to the trunnion."""
    return [(HINGE+q,y) for q,y in points]


def circle(y,z,r,n=20):
    return [(z+r*math.cos(i*math.tau/n),y+r*math.sin(i*math.tau/n)) for i in range(n)]


def pier(x,label):
    cast = kit.mat("trunnion_casting","83818A",.54,.32)
    for sign in (-1,1):
        q = sign*2.04
        leg_id = label + ("_heel" if sign>0 else "_span")
        h.solid_box("anchor_"+leg_id,(2.04,.21,1.56),(x,.105,HINGE+q),h.iron(),.053)
        # Splayed saddles make an open A: the low leaf coupling passes through
        # the middle while the high bearing blocks carry the drive axle.
        leg = [(sign*u,y) for u,y in ((1.40,.20),(2.68,.20),(1.05,3.45),
                                      (.50,3.72),(.16,3.37),(.53,2.24))]
        kit.hull_prism("raked_leg_"+leg_id,side(leg),PIER_W-.22,x,"x")
        boot = [(sign*u,y) for u,y in ((1.35,.21),(2.70,.21),(2.38,1.00),(1.67,1.00))]
        h.solid_prism("toe_"+leg_id,side(boot),PIER_W-.08,x,h.yellow(),"x",.032)
        for sx in (-1,1):
            face_x=x+sx*((PIER_W-.08)/2+.006)
            lo,hi=sorted((HINGE+sign*1.70,HINGE+sign*2.36))
            h.bands(lo,hi,.32,.78,face_x,.40,.24,h.black(),"x")
            h.bolt(face_x+sx*.013,.86,HINGE+sign*2.04,.071,"x")
        # The broad inclined face is the one traffic sees. Carry the bands
        # over the slope in the same plane as its cast yellow shoe.
        for u in (-.64,-.13,.38):
            marks=[(u,.31),(u+.20,.31),(u+.40,.88),(u+.20,.88)]
            stripe=kit.prism("toe_stripe",marks,.008,(x,0,HINGE+sign*2.707),h.black(),"z",0)
            for v in stripe.data.vertices:
                v.co.y += sign*(.32/.79)*(v.co.z-.21)
        slope = (2.68-1.05)/(3.45-.20)
        hatch=kit.prism("leg_access_cover",[(-.45,1.32),(.45,1.32),(.45,2.38),
                        (.29,2.58),(-.29,2.58),(-.45,2.38)],.032,
                        (x,0,HINGE+sign*2.697),h.iron(),"z",0)
        for v in hatch.data.vertices:
            v.co.y += sign*slope*(v.co.z-.20)
        for dx in (-.31,.31):
            h.bolt(x+dx,1.49,HINGE+sign*(2.724-slope*(1.49-.20)),.048)
    bearing = side([(-1.10,2.84),(1.10,2.84),(1.22,3.24),
                    (.86,4.49),(-.86,4.49),(-1.22,3.24)])
    h.solid_prism("bearing_stand_"+label,bearing,PIER_W,x,cast,"x",.045)
    h.solid_box("cap_"+label,(PIER_W+.05,.30,2.05),(x,PIER_TOP-.15,HINGE),h.iron(),.05)
    kit.top("pier_"+label,x-PIER_W/2+.075,x+PIER_W/2-.075,HINGE-.95,HINGE+.24,PIER_TOP)
    for sx in (-1,1):
        face_x=x+sx*(PIER_W/2+.012)
        kit.prism("bearing_cheek",side([(-.89,3.19),(.89,3.19),(.76,4.31),(-.76,4.31)]),
                  .052,(face_x,0,0),h.yellow(),"x",.024)
        for q in (-.62,.62):
            h.bolt(face_x+sx*.041,4.13,HINGE+q,.070,"x")
    z = HINGE+.70
    h.solid_prism("beacon_pedestal_"+label,[(z-.33,PIER_TOP),(z+.33,PIER_TOP),
                  (z+.26,PIER_TOP+.45),(z-.26,PIER_TOP+.45)],.80,x,cast,"x",.035)
    h.dome("light_beacon_"+label,x,PIER_TOP+.45,z,.273,.46)


def cast_ribs(x):
    # The raised trunnion and the low coupling share this A-frame. Keep the
    # moving tube's throat clear. Flared skins and ribs follow each leg.
    cast = kit.mat("trunnion_casting","83818A",.54,.32)
    for direction in (-1,1):
        leg = [(1.32,.22),(2.65,.22),(2.48,.61),(1.02,3.51),
               (.78,3.80),(.15,3.46),(.46,2.20)]
        kit.prism("cast_haunch",side([(direction*z,y) for z,y in leg]),
                  PIER_W-.14,(x,0,0),cast,"x",.075)
        # The ochre toes wrap the raked casting while leaving a broad cast
        # middle and a dark inspection lid visible from the road.
        for flank in (-1,1):
            shoe=[(1.33,.23),(2.74,.23),(2.41,1.03),(1.61,1.03)]
            kit.prism("cast_shoe_corner",side([(direction*z,y) for z,y in shoe]),
                      .36,(x+flank*.756,0,0),h.yellow(),"x",.034)
        # Raised returns on the raked face frame the inspection lid. These
        # four broad ribs are the near side of the casting from a truck roof.
        for flank in (-1,1):
            face_rib=[(.50,.90),(.83,.90),(.83,2.30),(.71,3.25),(.52,3.37)]
            lip=kit.prism("raked_face_return",[(flank*u,y) for u,y in face_rib],.083,
                          (x,0,HINGE+direction*2.717),cast,"z",.030)
            for v in lip.data.vertices:
                v.co.y+=direction*.5*(v.co.z-.20)
        for face in (-1,1):
            rib=[(1.42,.32),(1.87,.32),(.79,3.10),(.53,3.37),(.40,3.23)]
            kit.prism("cast_web_rib",side([(direction*z,y) for z,y in rib]),.095,
                      (x+face*.925,0,0),cast,"x",0)
    # Split bearing shoulders rise into the walkable trunnion cap.
    for end in (-1,1):
        cheek=[(-.87,3.49),(-.67,3.37),(.71,3.37),(.87,3.50),
               (.83,4.27),(.66,4.44),(-.68,4.44),(-.83,4.27)]
        kit.prism("bearing_apron",cheek,.10,(x,0,HINGE+end*.95),h.yellow(),"z",.020)
    for face in (-1,1):
        boss=x+face*(PIER_W/2+.065)
        kit.cyl("trunnion_flange",.739,.12,(boss,AXLE_Y,HINGE),h.iron(),"x",14,0)
        kit.cyl("split_bearing",.535,.09,(boss+face*.060,AXLE_Y,HINGE),
                h.rim(),"x",14,0)
        for i in range(6):
            a=(i+.5)*math.tau/6
            h.bolt(boss+face*.066,AXLE_Y+.619*math.sin(a),
                   HINGE+.619*math.cos(a),.079,"x")


def gear_profile(pitch, count, first, teeth):
    """Stub involute teeth with the same pitch, pressure angle and backlash.
    Angles are in the side plane, from +z toward +y. The first tooth is
    centred half a pitch after the first root valley.
    """
    step = math.tau/count
    pressure = math.radians(25)
    base = pitch*math.cos(pressure)
    root,tip = pitch-.084,pitch+.065
    pitch_involute = math.tan(pressure)-pressure

    def half_angle(r):
        a = math.acos(min(1,base/r))
        return math.pi/(2*count)-.010/pitch + pitch_involute-(math.tan(a)-a)

    # Intermediate flank points preserve the undercut and tip clearance on
    # the small pinion. Close the gear polygon through the final root valley.
    profile = [(first,root)]
    for i in range(teeth):
        centre = first+(i+.5)*step
        radii = [root,max((root+pitch)/2,base),pitch,tip]
        profile.extend((centre-half_angle(r),r) for r in radii)
        profile.extend((centre+half_angle(r),r) for r in reversed(radii))
    if teeth < count:
        profile.append((first+teeth*step,root))
    return profile


def polar(angle,radius,y=0):
    return HINGE+radius*math.cos(angle), y+radius*math.sin(angle)


def quadrant():
    first,teeth = math.radians(48),16
    pitch = math.tau/SECTOR_TEETH
    inner = 2.49
    outer = gear_profile(SECTOR_RADIUS,SECTOR_TEETH,first,teeth)
    outline = [polar(a,r) for a,r in outer]
    outline.extend(polar(first+i*pitch,inner) for i in range(teeth,-1,-1))
    kit.prism("toothed_quadrant",outline,.40,(DRIVE_X,0,0),h.yellow(),"x",0)
    for i in range(0,teeth,2):
        a,b=first+i*pitch,first+(i+2)*pitch
        kit.hull_prism("quadrant_rim_"+str(i//2),
                       [polar(a,inner),polar(a,SECTOR_RADIUS),
                        polar(b,SECTOR_RADIUS),polar(b,inner)],.40,DRIVE_X,"x")
    web_steel=kit.mat("sector_web_cast","79767A",.59,.40)
    for i,index in enumerate((.5,8,15.5)):
        a=first+index*pitch
        spoke=[polar(a-.13,.74),polar(a-.057,2.56),polar(a+.057,2.56),polar(a+.13,.74)]
        h.solid_prism("quadrant_spoke_"+str(i),spoke,.31,DRIVE_X,web_steel,"x",.018)
    hub=side([(-.83,.39),(-.59,.25),(.36,.33),(.77,.66),(.59,.95),(-.71,.95)])
    h.solid_prism("sector_yoke",hub,.52,DRIVE_X,h.iron(),"x",.028)


def coupling():
    # The torque tube passes through the open centre of the fixed stand. Its
    # eccentric mounting on the deck keeps all outboard metal above grade.
    q,y = -.50,.59
    crank=side([(-1.12,0),(-.23,0),(-.22,.73),(-.61,.88),(-.94,.65)])
    h.solid_prism("deck_crank",crank,.30,X+.085,h.iron(),"x",.018)
    h.solid_prism("torque_tube",circle(y,HINGE+q,.24),DRIVE_X-X,(DRIVE_X+X)/2,h.rim(),"x",0)
    h.solid_prism("torque_flange",circle(y,HINGE+q,.285),.12,DRIVE_X+.27,h.iron(),"x",0)
    kit.cyl("coupling_pin",.17,.048,(DRIVE_X+.35,y,HINGE+q),h.rim(),"x",12,0)


def counterweight():
    lever = side([(-.59,.48),(-.12,.38),(3.79,3.25),(3.77,3.93),
                  (3.30,4.10),(-.59,.88)])
    kit.hull_prism("balance_lever",lever,.57,DRIVE_X,"x")
    lever_steel = kit.mat("lever_steel","797985",.49,.47)
    kit.prism("balance_lever",lever,.78,(DRIVE_X,0,0),lever_steel,"x",.049)
    # The rear bottom corner has the smallest clearance at maximum tilt.
    # At z=13.1 m it starts at y=2.36 m and still clears grade by 0.81 m.
    weight = side([(2.40,2.36),(4.10,2.36),(4.43,2.71),(4.73,5.30),
                   (4.40,5.65),(2.86,5.65),(2.53,5.30),(2.14,2.73)])
    kit.hull_prism("counterweight",weight,1.52,DRIVE_X,"x")
    # The ballast is a stack captured between steel keepers. The outer two
    # cast slabs follow the wider corners of the original collision casting.
    broad = side([(2.34,2.30),(4.14,2.30),(4.50,2.70),(4.80,5.31),
                  (4.44,5.71),(2.82,5.71),(2.47,5.33),(2.07,2.72)])
    ballast=kit.prism("ballast_core",broad,1.68,(DRIVE_X,0,0),h.yellow(),"x",.065)
    ballast.data.materials.append(kit.mat("ballast_end_enamel","F7B933",.51,.25,.14))
    for face in ballast.data.polygons:
        if abs(face.normal.x)>.9:
            face.material_index=1
    belt=side([(2.17,3.55),(4.64,3.55),(4.69,4.00),(2.23,4.00)])
    kit.prism("weight_belt",belt,1.74,(DRIVE_X,0,0),h.iron(),"x",.024)
    for sx in (-1,1):
        # Narrow dark webs buckle over the top and continue round the heel.
        strap=kit.prism("keeper",broad,.21,(DRIVE_X+sx*.47,0,0),h.iron(),"x",.022)
        for v in strap.data.vertices:
            v.co.z = 3.95+(v.co.z-3.95)*1.02
            v.co.y = -(HINGE+3.45)+(v.co.y+HINGE+3.45)*1.028
        # A wide, raked cinch anchors the lever pin on each broad cheek.
        cinch=side([(2.66,2.31),(3.06,2.31),(3.78,5.69),(3.37,5.69)])
        kit.prism("ballast_cheek_keeper",cinch,.041,(DRIVE_X+sx*.849,0,0),h.black(),"x",0)
        # At the weight the clevis turns out across the slab to meet the
        # visible through-pin. Its long angled edge exposes the load path.
        palm=side([(2.16,2.80),(2.25,3.34),(3.34,4.04),(3.60,3.96),
                   (3.75,3.74),(3.60,3.45),(3.34,3.39)])
        kit.prism("clevis_palm",palm,.061,(DRIVE_X+sx*.84,0,0),lever_steel,"x",.018)
        pin_x=DRIVE_X+sx*.84
        kit.cyl("ballast_boss",.39,.075,(pin_x,3.75,HINGE+3.40),h.iron(),"x",14,0)
        kit.cyl("weight_pin",.24,.05,(pin_x+sx*.036,3.75,HINGE+3.40),h.rim(),"x",12,0)


def bearings():
    for sx in (-1,1):
        x=sx*PIER_X
        for face in (-1,1):
            boss_x=x+face*(PIER_W/2+.065)
            kit.hull_prism("shaft_bearing",circle(AXLE_Y,HINGE,.46,12),.15,boss_x,"x")
            kit.cyl("journal_cover",.31,.040,(boss_x+face*.109,AXLE_Y,HINGE),h.rim(),"x",12,0)
    low,high=PIER_X+PIER_W/2,DRIVE_X+.235
    h.solid_prism("raised_drive_shaft",circle(AXLE_Y,HINGE,.223),high-low,(high+low)/2,h.rim(),"x",0)


def pinion():
    centre = (DRIVE_X,AXLE_Y,HINGE)
    # The core carries the collision on the stand. Only the toothed wheel
    # turns, independently of the gameplay hinge; both axes stay in place.
    h.solid_prism("pinion_core",circle(AXLE_Y,HINGE,.509,24),.235,DRIVE_X,h.iron(),"x",0)
    ratio = SECTOR_TEETH/PINION_TEETH
    with kit.moving("pinion",centre,"rotate",(1,0,0),[-ratio*MAX_ANGLE,0],
                    "Visual only: turns -5x the leaf angle. The game may drive it or leave it still."):
        with kit.looks_only():
            first = -math.pi/2-math.pi/PINION_TEETH
            teeth = gear_profile(PINION_RADIUS,PINION_TEETH,first,PINION_TEETH)
            outline = [polar(a,r,AXLE_Y) for a,r in teeth]
            steel = kit.mat("pinion_steel","A79D88",.52,.38)
            kit.prism("pinion_teeth",outline,.224,(DRIVE_X,0,0),steel,"x",0)
            for sign in (-1,1):
                kit.cyl("pinion_cheek",.403,.014,(DRIVE_X+sign*.121,AXLE_Y,HINGE),
                        steel,"x",16,0)
                for i in range(3):
                    a=i*math.tau/3
                    kit.cyl("retainer",.064,.023,(DRIVE_X+sign*.128,
                            AXLE_Y+.36*math.sin(a),HINGE+.36*math.cos(a)),h.yellow(),"x",6,0)


def road_surface():
    # Bare asphalt immediately below the centre dash in the hero view.
    reference = Path(__file__).resolve().parents[2] / "inputs/hz-bridge-leaf.png"
    source = bpy.data.images.load(str(reference))
    width,height = source.size
    pixels = np.empty(width*height*4,dtype=np.float32)
    source.pixels.foreach_get(pixels)
    sample = pixels.reshape(height,width,4)[height-281:height-257,897:953]
    row = np.concatenate((sample,sample[:,::-1]),axis=1)
    tile = np.concatenate((row,row[::-1]),axis=0)
    patch = bpy.data.images.new("approved_road_aggregate",width=tile.shape[1],height=tile.shape[0],alpha=False)
    patch.pixels.foreach_set(tile.ravel())
    patch.pack()
    bpy.data.images.remove(source)
    surface = kit.mat("wearing_course","393A3D",.98)
    texture = surface.node_tree.nodes.new("ShaderNodeTexImage")
    texture.image = patch
    surface.node_tree.links.new(texture.outputs["Color"],surface.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    return surface


def deck():
    asphalt = road_surface()
    paint = kit.mat("road_paint","C8C7BE",.88)
    panel = kit.mat("girder_steel","53535B",.57,.50)
    h.solid_box("deck_plate",(WIDTH,.52,LENGTH),(0,-.36,0),h.iron(),.022)
    girder = [(-HINGE,-.88),(-HINGE+.26,-1.14),(HINGE,-1.14),(HINGE,-.58),(-HINGE,-.58)]
    for x,w in ((-X+.14,.28),(-1.29,.18),(1.29,.18),(X-.14,.28)):
        kit.hull_prism("longitudinal_girder",girder,w,x,"x")
        web = [(-HINGE,-.78),(-HINGE+.26,-1.015),(HINGE,-1.265),
               (HINGE,-.58),(-HINGE,-.58)]
        kit.prism("haunched_girder",web,w,(x,0,0),h.iron(),"x",.022)
        flange = [(z,y) for z,y in web[:3]] + [(HINGE,-1.16),(-HINGE+.26,-.92),(-HINGE,-.69)]
        kit.prism("lower_flange",flange,w+.042,(x,0,0),panel,"x",0)
        if abs(x) > 3:
            # The exposed web changes depth continuously; its diagonal
            # stiffeners sit under the fascia, with the bottom flange visible.
            for i in range(5):
                q=-7.1+i*3.42
                depth=-1.02-(q+9)*.014
                brace=[(q,depth+.06),(q+.16,depth+.06),
                       (q+.55,-.56),(q+.36,-.56)]
                kit.prism("web_stiffener",brace,.045,
                          (x+math.copysign(w/2,x),0,0),panel,"x",0)
    for z in (-8.82,-5.52,-1.84,1.84,5.52,8.86):
        h.solid_box("diaphragm",(WIDTH-.24,.40,.26),(0,-.81,z),panel,0)
    h.solid_box("nose_beam",(WIDTH,.31,.32),(0,-.72,-HINGE+.16),h.iron(),.023)
    h.solid_box("wearing_course",(WIDTH,.10,LENGTH),(0,-.05,0),asphalt,.009)
    for z in (-7,-3.5,0,3.5,7):
        kit.box("lane_dash",(.13,.003,1.68),(0,.001,z),paint,0)
    for sx in (-1,1):
        kit.box("edge_line",(.095,.003,LENGTH-.48),(sx*(X-.25),.001,0),paint,0)
        for i in range(6):
            z = -7.44+i*2.98
            bottom = -.59-i*.087
            plaque = [(z-1.41,-.21),(z+1.40,-.21),(z+1.14,bottom-.04),(z-1.41,bottom)]
            kit.prism("riveted_panel",plaque,.066,(sx*(X+.004),0,0),
                      h.yellow() if i in (3,5) else panel,"x",0)
            for q in (-1.21,1.05) if i in (1,3,5) else (1.05,):
                h.bolt(sx*(X+.047),-.47,z+q,.083,"x")
        h.bands(-8.80,-6.34,-.86,-.41,sx*(X+.045),.62,.31,axis="x")
        # The round end lenses disappear edge-on from a neighbouring lane.
        # Continue the same circuit around each corner above the warning band.
        window = kit.box("light_edge_return_"+("r" if sx>0 else "l"),(.024,.165,.365),
                         (sx*(X+.043),-.29,-8.57),h.signal(),0)
        cells = window.modifiers.new("six_side_optics","ARRAY")
        cells.count = 6
        cells.use_relative_offset = False
        cells.use_constant_offset = True
        cells.constant_offset_displace = (0,-.414,0)
    kit.box("heel_strip",(WIDTH-.01,.016,.43),(0,-.005,HINGE-.22),h.black(),.004)
    for i in range(15):
        stripe=kit.prism("heel_chevron",[(-.208,-.205),(.01,-.205),(.205,.205),(-.013,.205)],
                         .004,((i-7)*.485,.005,HINGE-.22),h.yellow(),"z",0)
        stripe.rotation_euler.x = math.pi/2

    # The free edge faces away from the approach. Low sight windows on its
    # upper lip repeat the circular signal for traffic behind the hinge.
    h.bands(-X+.022,X-.022,-.848,-.118,-HINGE-.009,.80,.42)
    for i in range(8):
        x = (i-3.5)*.918
        kit.cyl("lamp_ferrule",.239,.069,(x,-.385,-HINGE-.023),h.black(),"z",12,0)
        lamp = kit.lathe("light_edge_"+str(i),[(-.080,.083),(-.060,.158),(-.030,.182),(0,.171)],(x,-.385,-HINGE-.029),h.signal(),"z",16)
        lamp.data.materials.append(kit.mat("edge_reflector","FF2012",.32,.06,6.0))
        for face in lamp.data.polygons:
            if face.index < 16 or face.index == 48:
                face.material_index = 1
        kit.box("light_edge_repeater_"+str(i),(.35,.009,.11),(x,.001,-HINGE+.114),h.signal(),0)


def raised_review():
    # Pose the collision shapes and their meshes together for make.py's
    # sheet. The exported model always uses the canonical level-road pose.
    global EYE_HEIGHT, EYE_YAW, EYE_DISTANCE
    EYE_HEIGHT, EYE_YAW, EYE_DISTANCE = 8.3, 87, 1.20
    turn = Matrix.Rotation(math.radians(MAX_ANGLE),4,"X")
    pivot = kit.g(*PIVOT)
    matrix = Matrix.Translation(pivot) @ turn @ Matrix.Translation(-pivot)
    pin = kit.g(DRIVE_X,AXLE_Y,HINGE)
    turn_pin = Matrix.Rotation(-math.radians(MAX_ANGLE*SECTOR_TEETH/PINION_TEETH),4,"X")
    pinion_matrix = Matrix.Translation(pin) @ turn_pin @ Matrix.Translation(-pin)
    bpy.context.view_layer.update()
    for obj in kit.parts:
        if obj.get("ta_part") == "leaf":
            obj.matrix_world = matrix @ obj.matrix_world
        elif obj.get("ta_part") == "pinion":
            obj.matrix_world = pinion_matrix @ obj.matrix_world

    def yz(y,z):
        point = matrix @ kit.g(0,y,z)
        return point.z,-point.y

    for shape in kit.hull["shapes"]:
        if shape.get("part") != "leaf":
            continue
        if shape["type"] == "prism":
            assert shape["axis"] == "x"
            shape["outline"] = [list(reversed(yz(y,z))) for z,y in shape["outline"]]
        else:
            x,y,z = shape["center"]
            shape["center"] = [x,*yz(y,z)]
            shape["rot_x_deg"] += MAX_ANGLE


def build():
    pier(-PIER_X,"l")
    pier(PIER_X,"r")
    yellow=h.yellow()
    bsdf=yellow.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Emission Color"].default_value=bsdf.inputs["Base Color"].default_value
    bsdf.inputs["Emission Strength"].default_value=.14
    cast_ribs(-PIER_X)
    cast_ribs(PIER_X)
    bearings()
    pinion()
    h.eye(PIER_X,4.54,HINGE+1.005,radius=.13)
    with kit.moving("leaf",PIVOT,"rotate",(1,0,0),[0,MAX_ANGLE],"Raise the free edge from level."):
        deck()
        coupling()
        quadrant()
        counterweight()
    finish_metal(kit.mat("trunnion_casting","83818A",.54,.32),"hz-bridge-leaf.png",
                 (241,487,264,512),.065)
    if os.environ.get("TA_BRIDGE_REVIEW_RAISED") == "1" and "--glb" not in sys.argv:
        raised_review()
