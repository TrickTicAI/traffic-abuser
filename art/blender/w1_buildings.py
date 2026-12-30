"""Night Shift's port authority buildings, in Godot metres."""
import math

import kit
from kit import box, cyl, mat, prism
from hazard_a import bands, bolt, solid_box, solid_prism
from props import chamfered, circuit, fade, frame, mesh, optical_material, plate
from w1_skyline import halo
import w1_toll


def finishes():
    m = w1_toll.materials()
    m.update({
        "concrete": mat("port_warm_concrete", "ACA499", .90),
        "cast": mat("port_formwork", "858584", .88),
        "blue": mat("port_blue_sheet", "414F63", .49, .35),
        "rib": mat("port_blue_fold", "546479", .45, .39),
        "iron": mat("port_blue_iron", "323C4A", .45, .51),
        "rust": mat("port_oxide_primer", "A84D29", .53, .30),
        "ochre": mat("port_safety_enamel", "EDA726", .47, .25),
        "tape": mat("port_reflective_yellow", "FFC435", .36, .14, .80),
        "orange": mat("port_orange_reflector", "F57B22", .48, .15, .40),
        "amber": mat("port_amber_optic", "FF9A29", .30, .03, 4),
        "cyan": mat("port_ice_optic", "39D7EC", .27, .13, 2),
        "glass": mat("port_lit_glass", "E7A45F", .22, .29, 1),
        "darkglass": mat("port_tinted_glass", "916B4E", .24, .36, .65),
        "redlamp": mat("port_ruby", "FF2715", .32, .12, 4),
    })
    return m


def gate_pylon(side, m):
    """Three-metre footing with a battered outer face and a straight road jamb."""
    label = "l" if side < 0 else "r"
    x = side*8.50
    solid_box("foot_"+label,(3.00,.40,5.10),(x,.20,0),m["concrete"],.085)

    def cross_section(name, corners, depth, material, bevel):
        solid_prism(name+"_"+label,[(side*u,y) for u,y in corners],
                    depth,0,material,"z",bevel)

    cross_section("toe",[(7.04,.40),(9.96,.40),(9.73,1.65),(7.04,1.65)],
                  4.75,m["cast"],.06)
    cross_section("concrete_pier",[(7.08,1.65),(9.73,1.65),(8.80,5.52),(7.08,5.52)],
                  3.90,m["concrete"],.065)
    solid_box("shoe_"+label,(1.80,.68,3.94),(side*7.90,5.86,0),m["iron"],.045)

    # Broad front and back faces show the concrete batter under two replaceable
    # yellow shoulder plates. The road-facing edge stays on the 7 m jamb line.
    for f in (-1,1):
        face_z = f*1.976
        def applique(name, corners, material, offset=0):
            return plate(name,[(side*u,y) for u,y in corners],.045,
                         face_z+f*offset,material,.018)
        applique("shoulder",[(7.16,3.49),(9.21,3.49),(8.76,5.45),(7.16,5.45)],
                 m["ochre"])
        applique("access_cover",[(7.56,3.69),(8.68,3.69),(8.43,5.19),(7.56,5.19)],
                 m["iron"],.027)
        for u,y in ((7.28,3.66),(9.05,3.66),(7.28,5.24),(8.66,5.23)):
            bolt(side*u,y,face_z+f*.038,.052)
        box("bumper_back",(2.62,1.02,.08),(side*8.40,1.04,f*2.393),m["seam"],.032)
        low,high=sorted((side*7.13,side*9.67))
        bands(low,high,.56,1.50,f*2.439,.83,side*.65,m["tape"])
        for u in (7.28,9.36):
            bolt(side*u,1.78,f*1.966,.056)
    box("side_armour",(.062,1.97,3.57),(side*7.052,4.47,0),m["ochre"],.028)
    box("side_bumper",(.034,1.02,4.62),(side*7.028,1.04,0),m["seam"],.014)
    bands(-2.21,2.21,.56,1.50,side*7.006,.83,side*.64,m["tape"],"x")
    # Wrap the foot striping and shoulder around the outward-sloping face.
    # Band profiles are authored in (z,y); shear each to the concrete batter.
    def on_batter(objects, reference_y, slope):
        for obj in objects:
            for vertex in obj.data.vertices:
                vertex.co.x -= side*slope*(vertex.co.z-reference_y)
    start = len(kit.parts)
    prism("outboard_bumper",[(-2.30,.52),(2.30,.52),(2.30,1.52),(-2.30,1.52)],
          .042,(side*9.974,0,0),m["seam"],"x",.014)
    bands(-2.24,2.24,.56,1.48,side*10.005,.83,side*.64,m["tape"],"x")
    on_batter(kit.parts[start:],.40,.23/1.25)
    start=len(kit.parts)
    prism("outboard_shoulder",[(-1.82,3.49),(1.82,3.49),(1.82,5.45),(-1.82,5.45)],
          .055,(side*9.749,0,0),m["ochre"],"x",.020)
    prism("shoulder_service_hatch",[(-.99,3.65),(.99,3.65),(.86,5.22),(-.86,5.22)],
          .033,(side*9.790,0,0),m["iron"],"x",.014)
    on_batter(kit.parts[start:],1.65,.93/3.87)
    socket=(side*7.07,4.76,.81)
    box("jamb_lamp_socket",(.138,.48,1.07),socket,m["iron"],.032)
    return box("pier_lens",(.025,.28,.87),(side*7.013,4.76,.81),m["amber"],.019)


def gate_truss(m):
    """Perimeter lattice stands outside the 16 × 8 m running surface."""
    oxide=mat("port_gate_red_oxide","D15B33",.45,.31,.13)
    dark=mat("port_gate_red_chord","AB482C",.45,.38,.10)
    for axis,half,cross,bays in (("z",8.25,4.24,12),("x",4.12,8.25,6)):
        for f in (-1,1):
            label=axis+("_l" if f<0 else "_r")
            def member(name,outline,depth,material):
                solid_prism(name+"_"+label,outline,depth,f*cross,material,axis,.014)

            for y,name in ((6.28,"lower_chord"),(7.02,"upper_chord")):
                member(name,[(-half,y-.08),(half,y-.08),(half,y+.08),(-half,y+.08)],.24,dark)
            for i in range(bays):
                a,b=[-half+2*half*j/bays for j in (i,i+1)]
                ya,yb=(6.34,6.96) if i%2==0 else (6.96,6.34)
                member("brace_"+str(i),[(a,ya-.072),(b,yb-.072),(b,yb+.072),(a,ya+.072)],
                       .17,oxide)
            for i in range(0,bays+1,2):
                u=-half+2*half*i/bays
                member("gusset_"+str(i),[(u-.10,6.36),(u+.10,6.36),
                                         (u+.10,6.94),(u-.10,6.94)],.20,oxide)


def corner_optics(side, jamb, m):
    """One amber, one red and one halo circuit on each side of the gate."""
    label="l" if side<0 else "r"
    x=side*8.25
    amber,red,glows=[jamb],[],[]
    for end in (-1,1):
        z=end*4.24
        suffix=label+("_near" if end>0 else "_far")
        solid_box("corner_"+suffix,(.53,.91,.52),(x,6.655,z),m["iron"],.053)
        amber.append(box("edge_lens",(.42,.17,.036),(x,6.54,z+end*.265),m["amber"],.016))
        cyl("beacon_socket",.22,.10,(x,7.16,z),m["shoe"],"y",12,.012)
        red.append(cyl("ruby_lens",.18,.31,(x,7.356,z),m["redlamp"],"y",12,.025))
        kit.hull_box("beacon_"+suffix,(.32,.40,.32),(x,7.31,z))
        glows.append(halo("fx_corner_"+suffix,(x,7.37,z),2.0,"FF2F16"))
    circuit("light_edge_"+label,amber)
    circuit("light_beacon_"+label,red)
    circuit("fx_glow_"+label,glows)


def gate_cabin(m):
    x,z = 11.41,.55
    solid_box("cabin_pad",(3.15,.25,4.52),(x,.125,z),m["concrete"],.065)
    solid_box("cabin",(2.82,2.77,3.46),(x,1.635,z),m["shell"],.07)
    solid_box("cabin_coping",(3.04,.24,3.72),(x,3.09,z),m["iron"],.055)
    glazing = []
    for f in (-1,1):
        box("gasket",(2.55,1.14,.055),(x,2.04,z+f*1.74),m["seam"],.030)
        for j in (-1,1):
            glazing.append(box("pane",(1.17,.966,.028),
                               (x+j*.622,2.045,z+f*1.775),m["glass"],.018))
        box("window_sill",(2.70,.10,.14),(x,1.46,z+f*1.78),m["shoe"],.021)
        for j in range(4):
            box("vent_slot",(.66,.05,.015),(x+.51,.75+j*.12,z+f*1.737),m["iron"],0)
    for f in (-1,1):
        box("access_door",(.060,2.48,1.29),(x+f*1.419,1.56,z+.48),m["shoe"],.034)
        glazing.append(box("door_lite",(.03,.91,.87),(x+f*1.458,2.02,z+.48),m["darkglass"],.02))
    # Give the operator a desk line and a narrow sliding sash.
    for f in (-1,1):
        box("sliding_sash",(.057,.97,.035),(x-.19,2.045,z+f*1.805),m["iron"],0)
        box("counter_shadow",(1.14,.11,.040),(x-.62,1.71,z+f*1.805),m["shoe"],.012)
    circuit("light_cabin",glazing)
    # Guarded service landing along the approach face.
    for dx in (-1.34,0,1.34):
        solid_box("rail_upright",(.075,.91,.075),(x+dx,.70,z+2.15),m["ochre"],.012)
    for y in (.66,1.15):
        solid_box("landing_rail",(2.75,.072,.075),(x,y,z+2.15),m["ochre"],.011)
    bands(x-1.40,x+1.40,.04,.215,z+2.264,.44,.14,m["seam"])
    for f in (-1,1):
        for j in (0,1):
            box("glass_header",(.96,.079,.028),(x+f*.61,2.445,z+(1 if j else -1)*1.79),m["down"],.012)


ARM_Z = 4.16
ARM_REST = 5.6
ARM_TRAVEL = 1.2


def gate_arm(lane, x, m):
    """Two polished lift flats slide into the sign casing above the roof edge."""
    z,y = ARM_Z, ARM_REST
    suffix = str(lane)
    with kit.moving("arm_"+suffix,(x,y,z),"translate",(0,1,0),(-ARM_TRAVEL,0),
                    "Park at zero. Lower by 1.2 m to put the beam underside at 4.4 m."):
        solid_box("blade_"+suffix,(3.20,.50,.34),(x,y+.25,z),m["seam"],.045)
        for f in (-1,1):
            bands(x-1.55,x+1.25,y+.035,y+.463,z+f*.173,.87,.39,m["tape"])
        for dx in (-.25,.25):
            solid_box("lift_flat_"+suffix+("_l" if dx<0 else "_r"),
                      (.12,1.52,.11),(x+dx,y+1.16,z),m["cap"],.012)
        box("lamp_bumper",(.39,.46,.37),(x+1.39,y+.25,z),m["ochre"],.03)
        cyl("light_arm_"+suffix,.185,.39,(x+1.39,y+.25,z),m["amber"],"z",12,.006)
        halo("fx_glow_arm_"+suffix,(x+1.39,y+.25,z+.205),1.45,"FF6917")


def port_gate():
    m = finishes()
    for f in (-1,1):
        jamb = gate_pylon(f,m)
        corner_optics(f,jamb,m)
    gate_truss(m)
    gate_cabin(m)
    kit.hull_box("roof_slab",(16,.4,8),(0,6.4,0))
    box("roof_slab",(16,.36,8),(0,6.42,0),m["soffit"],.026)
    # Leave three 1.76 × 0.92 m openings in the underside liner. The lamps
    # and the liner finish exactly at the 6.2 m clearance plane.
    for z0,z1 in ((-4,2.24),(3.16,4)):
        box("soffit_liner",(16,.04,z1-z0),(0,6.22,(z0+z1)/2),m["soffit"],0)
    for x0,x1 in ((-8,-4.48),(-2.72,-.88),(.88,2.72),(4.48,8)):
        box("soffit_liner",(x1-x0,.04,.92),((x0+x1)/2,6.22,2.7),m["soffit"],0)
    kit.top("roof",-8,8,-4,4,6.60)
    for i in range(8):
        for j in (-1,1):
            box("zinc_pan",(1.986,.024,3.982),((i-3.5)*2,6.597,j*2),m["roof"],0)
    for f in (-1,1):
        box("rolled_fascia",(.065,.36,7.96),(f*7.976,6.40,0),m["face"],.022)
        box("fascia_tube",(.015,.082,7.88),(f*8.011,6.286,0),m["green"],0)
        for z in (-2.65,-.75,1.15,3.05):
            box("coping_joint",(.068,.28,.024),(f*7.979,6.45,z),m["shoe"],0)
    for x in (-5.95,5.95):
        box("rear_edge_marker",(.88,.16,.04),(x,6.38,-4.012),m["amber"],.020)
    # A raised blank fascia doubles as the lift-rod magazine. It is cantilevered
    # forward of the usable membrane: the flat running surface is 16 x 8 m.
    solid_box("sign_case",(13.6,1.36,.54),(0,6.88,4.20),m["iron"],.11)
    outer = chamfered(0,6.89,13.32,1.14,.17)
    inner = chamfered(0,6.89,13.16,.97,.13)
    sign_face = plate("opal_sign",inner,.035,4.48,mat("port_smoked_sign","80553B",.38,.32,.34),.012)
    trim = frame("sign_trim",outer,inner,.045,4.50,mat("port_ember_tube","FF721B",.29,.12,2.5),.009)
    circuit("light_band",[sign_face,trim])
    for x in (-6.59,6.59):
        for y in (6.43,7.36):
            bolt(x,y,4.48,.048)
    for lane,x in enumerate((-3.6,0,3.6),1):
        if lane < 3:
            solid_box("cassette_"+str(lane),(.95,.21,.5),(x,6.105,ARM_Z),m["shoe"],.045)
            box("bronze_gland",(.82,.195,.050),(x,6.11,ARM_Z+.263),m["ochre"],.022)
            gate_arm(lane,x,m)
        else:
            box("closed_socket",(.95,.045,.49),(x,6.2225,ARM_Z),m["shoe"],.018)
        # A flush lane-width worklight with a shallow reveal in the soffit.
        box("downlight_rebate",(1.76,.040,.92),(x,6.233,2.70),m["iron"],.019)
        white=mat("port_gate_white_diffuser","FFF3DE",.25,.06,4.2)
        box(f"light_down_{lane}",(1.54,.024,.72),(x,6.212,2.70),white,.011)


def warehouse_section():
    return [(0,0),(14,0),(14,9),(7,11),(0,9)]


def shed_shell(depth, z, m):
    outline = warehouse_section()
    solid_prism("shell",outline,depth,z,m["blue"],"z",0)
    for side in (0,14):
        box("footing",(.07,1.05,depth),(side,.525,z),m["concrete"],0)
        box("sill",(.10,.11,depth),(side,1.09,z),m["shoe"],0)
        box("eaves",(.12,.27,depth),(side,8.90,z),m["iron"],0)
    # Standing seam roof skin ends square to the 12 m station, like the wall.
    for x in (3.5,10.5):
        slope = 1 if x < 7 else -1
        box("roof_pan",(math.sqrt(53),.038,depth),(x,10,z),m["iron"],0,
            rot=(0,0,slope*math.atan2(2,7)))


def warehouse_bay():
    m = finishes()
    shed_shell(12,0,m)
    for i in range(40):
        z = -5.85+i*.3
        for x in (0,14):
            if x == 0 and abs(z)<2.5:
                box("header_fold",(.06,3.10,.062),(x,7.21,z),m["rib"],0)
                continue
            box("standing_fold",(.060,7.57,.062),(x,4.96,z),m["rib"],0)
    for x in (0,14):
        for z in (-4.34,4.34):
            box("painted_frieze",(.055,.30,3.32),(x+(.047 if x else -.047),3.03,z),
                m["orange"],0)
    for i in range(6):
        z = -5.5+2*i
        for x,sign in ((3.5,1),(10.5,-1)):
            box("roof_fold",(math.sqrt(53),.066,.056),(x,10.035,z),m["rib"],0,
                rot=(0,0,sign*math.atan2(2,7)))
    slope = math.atan2(2,7)
    for i in range(4):
        z=(i-1.5)*1.24
        box("roof_glazing_frame",(1.62,.06,1.23),(3.1,9+3.1*2/7+.06,z),m["shoe"],0,rot=(0,0,slope))
        box("roof_glass",(1.44,.036,1.13),(3.09,9+3.1*2/7+.11,z),m["darkglass"],0,rot=(0,0,slope))
    # The low ridge ventilator fits under the 11 m roof silhouette.
    solid_box("ridge_vent",(1.05,.37,2.49),(5.13,10.56,0),m["seam"],.035)
    for j in range(3):
        box("vent_slat",(.048,.035,2.33),(4.59,10.46+j*.095,0),m["shoe"],0)
    box("vent_coping",(1.18,.09,2.64),(5.13,10.774,0),m["rib"],.02)
    # A single rain leader and structural column per bay: no doubled end posts.
    for x in (0,14):
        for y,h,material in ((.55,1.1,m["concrete"]),(4.96,7.72,m["shoe"])):
            box("portal_column",(.17,h,.29),(x,y,-5.57),material,.022)
    cyl("downpipe",.098,8.6,(-.125,4.43,-5.84),m["shoe"],"y",8,.006)
    kit.hull_box("downpipe",(.17,8.60,.17),(-.125,4.43,-5.84))
    for y in (.68,4.3,8.29):
        box("pipe_clamp",(.234,.074,.242),(-.128,y,-5.84),m["iron"],.006)
    box("rear_frieze",(.055,.30,5.36),(14.047,3.03,0),m["orange"],0)
    # Roll-up shutter, its raised dock sill and striped dry dock bumpers.
    box("door_shadow",(.085,4.82,4.43),(-.060,3.02,0),m["seam"],.03)
    box("shutter",(.06,4.50,4.00),(-.113,2.98,0),m["shoe"],.012)
    for i in range(21):
        box("roller_slat",(.026,.042,3.98),(-.154,.85+i*.215,0),m["iron"],0)
    # Sodium light falls off across pressed slats below the hood.
    dock_wash()
    for side in (-1,1):
        z=side*2.20
        solid_box("guide_rail_"+str(side),(.26,4.68,.25),(-.13,3.04,z),m["iron"],.032)
        box("jamb_guard",(.29,1.32,.30),(-.148,1.38,z),m["ochre"],.038)
        bands(z-.13,z+.13,.79,1.99,-.299,.40,.48,m["seam"],"x")
        solid_box("dock_bumper_"+str(side),(.5,.69,.50),(-.25,.645,side*1.80),m["seam"],.056)
    solid_box("leveller",(.51,.76,4.84),(-.255,.38,0),m["cast"],.062)
    for side in (-1,1):
        box("bumper_rubber",(.12,.60,.47),(-.44,.97,side*2.10),m["seam"],.046)
        kit.hull_box("rubber_"+str(side),(.12,.60,.47),(-.44,.97,side*2.10))
        box("bumper_face",(.057,.47,.29),(-.512,.98,side*2.10),m["ochre"],.021)
    box("leveller_lip",(.56,.15,3.22),(-.28,.72,0),m["seam"],.017)
    bands(-1.53,1.53,.658,.780,-.567,.48,.11,m["tape"],"x")
    for sign in (-1,1):
        z=sign*2.30
        solid_box("portal_guard_"+str(sign),(.26,2.16,.43),(-.14,1.76,z),m["seam"],.035)
        bands(z-.19,z+.19,.77,2.76,-.278,.68,.82,m["tape"],"x")
    solid_box("dock_hood",(.58,.25,5.42),(-.29,5.61,0),m["iron"],.030)
    box("hood_nosing",(.05,.13,5.43),(-.575,5.64,0),m["cap"],.013)
    solid_box("lamp_socket",(.25,.33,1.16),(-.124,5.32,0),m["iron"],.03)
    box("light_door",(.17,.18,.92),(-.244,5.305,0),m["down"],.030)
    halo("fx_glow",(-.34,5.28,0),1.55,"FF7A20")
    solid_box("number_plate",(.14,.81,.60),(-.07,2.01,3.05),m["seam"],.05)
    box("light_plate",(.045,.56,.40),(-.148,2.02,3.05),m["cyan"],.019)


def warehouse_end():
    m = finishes()
    depth=.48
    shed_shell(depth,depth/2,m)
    for i in range(46):
        x=.175+i*.30
        h=7.74+min(x,14-x)*2/7
        box("gable_fold",(.066,h,.082),(x,1.07+h/2,.48),m["rib"],0)
    box("precast_grade_beam",(14,1.1,.10),(7,.55,.49),m["concrete"],.014)
    for x,width in ((1.04,2.08),(9.00,10.0)):
        box("safety_frieze",(width,.30,.048),(x,3.03,.545),m["orange"],0)
    for x in (.12,13.88):
        box("corner_flashing",(.24,8.91,.128),(x,4.455,.49),m["cap"],.018)
    for x,side in ((3.5,1),(10.5,-1)):
        box("barge_flashing",(math.sqrt(53),.23,.17),(x,9.97,.49),m["cap"],.015,
            rot=(0,0,side*math.atan2(2,7)))
    for x in (.59,4.62,8.59,12.62):
        box("form_joint",(.030,1.02,.020),(x,.53,.547),m["cast"],0)
        for offset in (-.17,.17):
            bolt(x+offset,.78,.553,.036)
    for x in (.15,13.85):
        box("concrete_corner",(.34,1.35,.14),(x,.685,.52),m["cast"],.022)
    # A shadowed louvre with projecting rolled blades in the triangular gable.
    solid_box("vent_well",(3.43,1.21,.07),(7,9.36,.55),m["seam"],.054)
    for j in range(6):
        box("vent_blade",(3.25,.077,.15),(7,8.88+j*.187,.592),m["shoe"],.008,rot=(-.22,0,0))
    x=3.05
    solid_box("threshold",(1.85,.13,.30),(x,.065,.63),m["concrete"],.023)
    solid_box("door_frame",(1.51,2.68,.105),(x,1.34,.54),m["iron"],.030)
    box("personnel_door",(1.28,2.48,.084),(x,1.25,.60),m["shoe"],.020)
    box("kickplate",(1.13,.40,.012),(x,.31,.65),m["cap"],.007)
    box("vision_lite",(.68,.53,.018),(x,1.83,.65),m["darkglass"],.012)
    box("crash_bar",(.85,.072,.092),(x,1.08,.674),m["iron"],.015)
    solid_box("lamp_back",(.85,.42,.15),(x,2.99,.58),m["iron"],.046)
    box("light_door",(.71,.28,.10),(x,2.99,.692),m["down"],.044)
    solid_box("eyebrow",(1.63,.15,.31),(x,3.32,.635),m["iron"],.026)
    for xj in (x-.84,x+.84):
        box("door_jamb",(.10,2.95,.11),(xj,1.50,.55),m["rib"],.018)
    # Folded drip tray above the recessed louvre follows the gable angle.
    box("vent_lintel",(3.58,.14,.14),(7,10.02,.585),m["shoe"],.02)
    for f in (-1,1):
        for xj in (.17,13.83):
            bolt(xj,8.62+f*.11,.563,.050)
    halo("fx_glow",(x,2.99,.78),1.40,"FF851F")
    for dx in (-.27,-.09,.09,.27):
        box("lens_guard",(.034,.31,.072),(x+dx,2.99,.753),m["shoe"],.008)


def dock_wash():
    # Fade the projected wash on the shutter towards the jambs and sill. The
    # metallic ribs remain visible behind the tint in both review and game.
    points, weights, faces = [], [], []
    for row,(y,strength) in enumerate(((.76,0),(1.7,.045),(3.4,.15),(4.5,.32),(5.21,.50))):
        for col,(z,taper) in enumerate(((-1.99,0),(-1.22,.34),(0,1),(1.22,.34),(1.99,0))):
            points.append((-.175,y,z))
            weights.append(strength*taper)
            i=len(points)-1
            if row and col:
                faces.append((i-6,i-5,i,i-1))
    material=optical_material("port_shutter_wash","FF9D42",1,1.4)
    material.node_tree.nodes["Principled BSDF"].inputs["IOR"].default_value=1
    fade(mesh("fx_door_wash",points,faces,material),weights)


def spar(name, a, b, width, depth, material, bevel=0):
    """Rectangular member with its long axis between two Godot points."""
    delta = kit.g(*b)-kit.g(*a)
    center = tuple((u+v)*.5 for u,v in zip(a,b))
    obj = box(name,(width,delta.length,depth),center,material,bevel)
    obj.rotation_euler = delta.to_track_quat("Z","Y").to_euler()
    return obj


def oct_ring(name, levels, m):
    """A faceted tower drum, specified in metres across the flats."""
    rings = []
    for y,width in levels:
        radius = width*.5/math.cos(math.pi/8)
        rings.append([(radius*math.cos(a),y,radius*math.sin(a))
                      for j in range(8) for a in [(j+.5)*math.tau/8]])
    points = [point for ring in rings for point in ring]
    faces = [tuple(range(7,-1,-1)),tuple(range(len(points)-8,len(points)))]
    for i in range(len(rings)-1):
        for j in range(8):
            k=(j+1)%8
            faces.append((i*8+j,i*8+k,(i+1)*8+k,(i+1)*8+j))
    return mesh(name,points,faces,m)


def stairs(m):
    """Five flights alternate between two landing stacks on the quay face."""
    for i in range(6):
        y=7.6+i*4.17
        sign=(-1)**i
        z=sign*1.96
        x=-3.68
        box("landing",(1.38,.22,1.43),(x,y-.11,z),m["iron"],.025)
        if y <= 12:
            kit.hull_box("landing_"+str(i),(1.38,.22,1.43),(x,y-.11,z))
        for dz in (-.61,.61):
            with kit.looks_only():
                box("stanchion",(.075,1.1,.075),(x-.64,y+.54,z+dz),m["ochre"],0)
        with kit.looks_only():
            for h in (.50,1.04):
                box("landing_rail",(.070,.065,1.28),(x-.64,y+h,z),m["ochre"],0)
        if i == 5:
            break
        lo,hi=z-sign*.53,-z+sign*.53
        profile=[(lo,y-.20),(hi,y+4.17-.20),(hi,y+4.17),(lo,y)]
        prism("stringer",profile,1.02,(x,0,0),m["iron"],"x",.012)
        if y < 12:
            # Clip the sloped deck at the reach ceiling, including the thickness.
            reach=min(4.17,12-y)
            cut_top=lo+(hi-lo)*reach/4.17
            cut_bottom=lo+(hi-lo)*min(4.17,12-y+.20)/4.17
            lower=[(lo,y-.20),(cut_bottom,min(12,y+3.97)),(cut_top,y+reach),(lo,y)]
            kit.hull_prism("flight_"+str(i),lower,1.02,x,"x")
        for j in range(12):
            t=(j+.5)/12
            at=(x,y+t*4.17,lo+(hi-lo)*t)
            box("grip_tread",(1.04,.072,abs(hi-lo)/12),at,m["shoe"],0)
        with kit.looks_only():
            for h in (.5,1.04):
                spar("stair_rail",(x-.50,y+h,lo),(x-.50,y+4.17+h,hi),.09,.09,m["ochre"])
            for t in (0,.50,1):
                box("stair_stanchion",(.07,1.04,.07),
                    (x-.50,y+t*4.17+.52,lo+(hi-lo)*t),m["ochre"],0)


def tower_base(m):
    solid_box("foundation",(14,.46,10),(0,.23,0),m["cast"],.08)
    solid_box("service_block",(13.55,6.75,9.56),(0,3.80,0),m["concrete"],.095)
    solid_box("service_roof",(14,.40,10),(0,7.38,0),m["iron"],.065)
    for f in (-1,1):
        z=f*4.80
        box("belt_course",(13.45,.23,.12),(0,3.18,z),m["cast"],.02)
        for x in (-5.86,5.86):
            box("corner_armour",(.89,2.70,.10),(x,1.73,z),m["iron"],.048)
            bands(x-.38,x+.38,.47,2.95,z+f*.059,1.02,.98,m["tape"])
        for x in (-4.26,-1.41,1.41,4.26):
            box("frame",(2.51,1.54,.105),(x,5.25,z),m["iron"],.045)
            box("wired_glass",(2.33,1.31,.054),(x,5.25,z+f*.07),m["darkglass"],.021)
            for offset in (-.75,0,.75):
                box("mullion",(.06,1.33,.033),(x+offset,5.25,z+f*.108),m["iron"],0)
        for side in (-1,1):
            x=side*2.23
            box("service_shutter",(3.72,2.47,.088),(x,1.69,z),m["shoe"],.038)
            for j in range(7):
                box("steel_slat",(3.55,.045,.032),(x,.66+j*.33,z+f*.05),m["iron"],0)
    for side in (-1,1):
        for z in (-2.46,0,2.46):
            box("air_intake",(.12,2.42,1.82),(side*6.78,2.04,z),m["seam"],.045)
            for j in range(6):
                box("louvre",(.062,.17,1.70),(side*6.847,1.15+j*.36,z),m["shoe"],0)


def control_tower():
    m=finishes()
    kit.out_of_reach("The quay base and the first 12 m are reachable. The watch cab and radio deck are overhead.",12)
    tower_base(m)
    solid_box("lower_shaft",(6,12,6),(0,6,0),m["concrete"],.075)
    box("upper_shaft",(6,18,6),(0,21,0),m["concrete"],.075)
    # Split the riser at the same reach cutoff as the shaft.
    for y in (9,12.5,16,19.5,23,26.5):
        for side in (-1,1):
            box("formwork_joint",(5.83,.045,.032),(0,y,side*3.005),m["cast"],0)
            for x in (-2.68,-.55,2.61):
                box("form_tie",(.088,.088,.026),(x,y+.23,side*3.02),m["cast"],0)
    stairs(m)
    # Clerestory on the stair side keeps the scale of the two service floors.
    for z in (-2.46,0,2.46):
        box("side_lite_seal",(.10,1.21,2.02),(-6.79,5.12,z),m["iron"],.02)
        box("side_lite_glass",(.048,1.03,1.86),(-6.85,5.12,z),m["darkglass"],0)
        box("side_lite_mullion",(.033,1.04,.075),(-6.89,5.12,z),m["iron"],0)
    # Stepped landing lamps let the stair read as a diagonal at night.
    lights=[]
    for i in range(6):
        y=7.6+i*4.17
        z=(-1)**i*1.99
        box("sconce",(.18,.39,.83),(-3.035,y+1.61,z),m["iron"],.025)
        lights.append(box("sodium_slit",(.033,.22,.69),(-3.13,y+1.61,z),m["down"],0))
    circuit("light_stair",lights)
    for f in (-1,1):
        for z in (-2.29,2.29):
            profile=[(z-.38,27.05),(z+.38,27.05),(z+.81,30.24),(z-.81,30.24)]
            prism("cab_knee",profile,.71,(3.15*f,0,0),m["cast"],"x",.045)
    for side in (-1,1):
        x=side*1.83
        for j,(bottom,top) in enumerate(((7.6,12),(12,22),(22,29.6))):
            cyl("riser",.17,top-bottom,(x,(top+bottom)/2,-3.21),m["rust"],"y",12,.014)
            if j==0:
                kit.hull_box("riser_"+str(side),(.29,top-bottom,.29),(x,(top+bottom)/2,-3.21))
            cyl("flange",.22,.13,(x,top,-3.21),m["shoe"],"y",12,.012)
    # Central observation drum: opaque, warm interior behind slanting glazing.
    oct_ring("underside",[(29.35,6.2),(30.15,8.79),(30.40,9.22)],m["iron"])
    oct_ring("perimeter_cove",[(30.40,9.22),(30.58,9.33)],m["seam"])
    oct_ring("light_strip",[(30.46,9.30),(30.56,9.35)],m["cyan"])
    oct_ring("cab_sill",[(30.58,9.33),(31.1,9.40),(31.26,9.23)],m["rib"])
    glass = optical_material("port_observation_glazing","9C927E",.21,.06)
    oct_ring("angled_glazing",[(31.23,9.15),(33.98,9.95)],glass)
    cab_lights=[oct_ring("interior",[(31.2,7.29),(33.93,7.29)],m["glass"])]
    oct_ring("ceiling",[(33.97,10),(34.86,10),(35.08,9.69)],m["iron"])
    oct_ring("coping",[(34.78,10.02),(34.96,10.02)],m["shoe"])
    for j in range(8):
        a=(j+.5)*math.tau/8
        ux,uz=math.cos(a),math.sin(a)
        p=1/math.cos(math.pi/8)
        spar("corner_mullion",(ux*4.59*p,31.22,uz*4.59*p),(ux*4.99*p,34.02,uz*4.99*p),
             .16,.18,m["iron"],.012)
        mid=j*math.tau/8
        dx,dz=math.cos(mid),math.sin(mid)
        spar("centre_mullion",(dx*4.59,31.22,dz*4.59),(dx*4.99,34.02,dz*4.99),
             .09,.11,m["iron"],.006)
        cab_lights.append(box("ceiling_lamp",(1.48,.09,.16),(dx*4.65,33.70,dz*4.65),
                              m["down"],0,rot=(0,math.pi/2-mid,0)))
        # Dark consoles under the glass interrupt the otherwise uniform warm stripe.
        at=(dx*3.92,31.72,dz*3.92)
        box("console",(1.25,.69,.36),at,m["blue"],.07,rot=(0,math.pi/2-mid,0))
    circuit("light_cab",cab_lights)
    for x,z,h in ((-2.15,-.75,4.78),(-1.36,-1.67,3.04),(2.60,-1.41,3.73)):
        cyl("antenna_socket",.22,.64,(x,35.38,z),m["shoe"],"y",10,.02)
        cyl("whip",.072,h,(x,35.52+h/2,z),m["iron"],"y",8,0,False,radius2=.034)
    for x in (-.63,.63):
        for z in (-.63,.63):
            spar("beacon_trestle",(x-1.78,35.04,z+.93),
                 (x*.36-1.78,40.84,z*.36+.93),.12,.12,m["rust"])
    for y,r in ((36.4,1.05),(38.5,.77),(40.78,.59)):
        box("trestle_belt",(r,.16,r),(-1.78,y,.93),m["iron"],.022)
    cyl("beacon_socket",.31,.31,(-1.78,40.99,.93),m["seam"],"y",12,.023)
    cyl("light_beacon",.235,.54,(-1.78,41.38,.93),m["redlamp"],"y",12,.042)
    halo("fx_glow",(-1.78,41.38,.93),3.3,"FF3018")
    rx,rz=1.62,.65
    cyl("radar_gearbox",.65,.57,(rx,35.35,rz),m["shoe"],"y",12,.035)
    cyl("radar_spindle",.34,2.86,(rx,36.95,rz),m["iron"],"y",12,.028)
    with kit.moving("radar",(rx,38.39,rz),"rotate",(0,1,0),(0,360),
                    "Continuous azimuth scan around the vertical bearing."):
        box("scanner",(5.45,.59,.54),(rx,38.63,rz),m["shell"],.085)
        radio=mat("port_radar_slot","B3D4D0",.45,.23,.8)
        for f in (-1,1):
            box("rf_window",(5.18,.33,.039),(rx,38.65,rz+f*.271),m["blue"],.025)
            box("radar_slot",(4.87,.10,.020),(rx,38.69,rz+f*.294),radio,.009)
        for sign in (-1,1):
            box("end_reflector",(.15,.46,.56),(rx+sign*2.61,38.64,rz),m["cyan"],.027)


def mast_leg(bottom,top,width0,width1,material):
    """Folded eight-faced pole with broad flats; widths are across its faces."""
    radius0,radius1=width0/2,width1/2
    points=[]
    for y,r in ((bottom,radius0),(top,radius1)):
        for j in range(8):
            a=(j+.5)*math.tau/8
            points.append((r*math.cos(a)/math.cos(math.pi/8),y,r*math.sin(a)/math.cos(math.pi/8)))
    mesh("folded_mast",points,[(7,6,5,4,3,2,1,0),tuple(range(8,16))]
         +[(j,(j+1)%8,(j+1)%8+8,j+8) for j in range(8)],material)
    if bottom >= 12:
        return
    # Five slices approximate the octagon. The end of each slice follows
    # the tapered section. Their largest corner error stays under 0.10 m.
    for j in range(-2,3):
        dz=2*radius1/5
        z=j*dz
        def cut(r):
            return min(r,r*math.sqrt(2)-abs(z))
        a,b=cut(radius0),cut(radius1)
        kit.hull_prism(f"mast_{bottom:g}_{j}",[(-a,bottom),(a,bottom),(b,top),(-b,top)],dz,z,"z")


def flood_cone():
    material=optical_material("port_flood_haze","E2DCC8",1,.60)
    shader=material.node_tree.nodes["Principled BSDF"]
    shader.inputs["IOR"].default_value=1
    faces,points,weights=[],[],[]
    count=16
    for k,(y,radius,alpha) in enumerate(((30.2,3.30,0),(28.4,3.58,.059),
                                         (22,4.38,.040),(10,7.20,.013),(.05,9.55,0))):
        for j in range(count):
            a=math.tau*j/count
            points.append((radius*math.cos(a),y,radius*math.sin(a)))
            weights.append(alpha)
            if k:
                i=k*count+j
                n=k*count+(j+1)%count
                faces.append((i-count,n-count,n,i))
    fade(mesh("beam_cone",points,faces,material),weights)


def floodlight_mast():
    m=finishes()
    kit.out_of_reach("The reachable yard footing and lower 12 m of the mast carry collision.",12)
    solid_box("foundation",(2.78,.39,2.78),(0,.195,0),m["concrete"],.11)
    solid_box("shoe",(2.25,.26,2.25),(0,.51,0),m["shoe"],.085)
    # Tall bolted shoe, with chevrons on each face of the socket.
    mast_leg(.64,4.6,1.70,1.43,m["ochre"])
    # Two diagonal turns around the eight tapered facets of the socket.
    for j in range(8):
        a,b=[(j+k+.5)*math.tau/8 for k in (0,1)]
        for band in range(-2,4):
            y0=.64+band*2.18+(j%2)*1.09
            quad=[(0,y0),(1,y0+1.09),(1,y0+1.77),(0,y0+.68)]
            for level,direction in ((.65,1),(4.58,-1)):
                clipped=[]
                for (u,y),(v,h) in zip(quad,quad[1:]+quad[:1]):
                    inside=direction*(y-level)>=0
                    if inside:
                        clipped.append((u,y))
                    if inside != (direction*(h-level)>=0):
                        clipped.append((u+(v-u)*(level-y)/(h-y),level))
                quad=clipped
            if len(quad)>=3:
                points=[]
                for u,y in quad:
                    r=(.856-.135*(y-.64)/3.96)/math.cos(math.pi/8)
                    points.append((r*((1-u)*math.cos(a)+u*math.cos(b)),y,
                                   r*((1-u)*math.sin(a)+u*math.sin(b))))
                mesh("socket_stripe",points,[tuple(range(len(points)))],m["seam"])
    for side in (-1,1):
        for dx in (-.84,.84):
            # Socket gusset transfers bending load to each corner anchor.
            profile=[(.55,.65),(1.00,.65),(.70,1.36)]
            prism("base_gusset",[(side*z,y) for z,y in profile],.13,
                  (dx*.81,0,0),m["iron"],"x",0)
            cyl("anchor_nut",.11,.135,(dx,.70,side*.84),m["iron"],"y",6,.009,False)
    mast_leg(4.6,12,1.43,1.18,m["blue"])
    mast_leg(12,21.2,1.18,.91,m["blue"])
    mast_leg(21.2,28.7,.91,.72,m["blue"])
    for y,w in ((4.59,1.46),(11.95,1.23),(21.2,.98),(28.46,.85)):
        oct_ring("spigot",[(y-.105,w),(y+.105,w)],m["iron"])
    for y,w,material in ((6.04,1.413,m["orange"]),(6.36,1.409,m["shell"])):
        oct_ring("mast_marker",[(y,w),(y+.22,w-.009)],material)
    # Eight perimeter yokes sit on a bolted octagonal ring carriage. Square
    # flood optics look out and down, so their large apertures read from below.
    from props import arc
    arc("service_ring",1.86,3.15,0,math.tau,.23,(0,29.14,0),m["rust"],"y",16)
    lenses=[]
    lamp=mat("port_worklight","FFF2D8",.25,.10,3.7)
    for j in range(8):
        a=j*math.tau/8
        dx,dz=math.sin(a),math.cos(a)
        box("handrail_post",(.078,1.02,.078),(dx*3.00,29.74,dz*3.00),m["ochre"],0)
        spar("radial_knee",(dx*.29,27.33,dz*.29),(dx*2.76,29.12,dz*2.76),
             .16,.23,m["rust"])
        spar("yoke",(dx*2.75,29.2,dz*2.75),(dx*3.55,30.36,dz*3.55),
             .16,.19,m["shoe"])
        center=kit.g(dx*3.55,30.52,dz*3.55)
        normal=kit.g(dx,-.52,dz).normalized()
        rotation=normal.to_track_quat("-Y","Z").to_euler()
        def head(label,size,offset,material,bevel):
            obj=box(label,size,(0,0,0),material,bevel)
            obj.location=center+offset*normal
            obj.rotation_euler=rotation
            return obj
        head("flood_housing",(1.43,1.12,.54),0,m["iron"],.065)
        lenses.append(head("lamp_optic",(1.20,.93,.035),.28,lamp,0))
        box("carriage_locator",(.45,.10,.15),(dx*3.10,29.08,dz*3.10),
            m["cyan"],0,rot=(0,a,0))
    for h in (29.73,30.20):
        arc("guardrail",2.96,3.04,0,math.tau,.073,(0,h,0),m["ochre"],"y",16)
    circuit("light_flood",lenses)
    cyl("obstruction_post",.14,3.01,(0,30.19,0),m["iron"],"y",8,0)
    cyl("light_beacon",.22,.48,(0,31.93,0),m["redlamp"],"y",10,.029)
    halo("fx_glow_beacon",(0,31.93,0),1.55,"FF2410")
    halo("fx_glow",(0,30.35,0),8,"FFF0D8")
    flood_cone()
