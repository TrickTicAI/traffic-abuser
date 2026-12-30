"""Two-lane precast road closure with armoured ends. The top rail is the
3.2 m landing. Six red beacon lenses rise above it. Front faces +z.
R1. Beside the picture the feet were flat printed drains and the two end
strips resembled red sticks. Opened the drain slots, keyed the joints, and
framed both inset end optics with striped steel jambs.
R2. From the roof the black end shoes and the cyan dot lost their shape.
Carried the stripes onto the shoes and built the recessed ring receiver.
R3. By night the domes clipped flat red, the long lenses had no core and
the stripes disappeared between them. Added ruby lens skirts, warm optical
cores, and reflective yellow faces. Inset the receiver into its jaw.
R4. The daylight sheet still had a deep V at the centre cap joint and
nearly hidden precast keys. Shallowed the rail chamfer, brought the keys
to the panel face, and bolted a replaceable brow above each end strip.
"""
import math

import kit
import hazard_a as h
from w1_props import glow
from models.hz_roadblock import precast, HEIGHT, BODY, FOOT


EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -149, 3.6, 1.02
PLAYER_EYE = (0, 4.82, 30)
PLAYER_LOOK = (0, 2.25, 0)
BEACONS = (-3.27, -2.02, -.68, .68, 2.02, 3.27)


def precast_bay(left, right, cement, rail):
    mid = (left + right) / 2
    width = right - left
    toe = [(-FOOT,.145),(FOOT,.145),(FOOT,.31),(BODY,.91),(-BODY,.91),(-FOOT,.31)]
    h.solid_prism("cast_foot", toe, width-.016, mid, cement, "x", .035)
    for edge in (-1,1):
        shoe_w=(width-.34)/2
        h.solid_box("drain_foot",(shoe_w,.155,2*FOOT),
                    (mid+edge*(width/2-shoe_w/2-.008),.0775,0),cement,0)
    h.solid_box("precast_web",(width-.016,1.99,2*BODY),(mid,1.88,0),cement,.035)
    h.solid_box("strike_cap",(width,.34,.84),(mid,3.03,0),rail,.013)
    span = width/2-.055
    plate = [(-span,1.09),(-span+.09,.99),(span-.07,.99),(span,1.08),
             (span,2.42),(span-.09,2.52),(-span+.07,2.52),(-span,2.44)]
    for sign in (-1,1):
        kit.prism("impact_plate",plate,.083,(mid,0,sign*.353),h.black(),"z",0)
        h.bands(left+.105,right-.105,1.045,2.466,sign*.399,1.01,.71,kit.mat("traffic_yellow","FFBE13",.46,.28,.18))
        for dx in ((-span+.13,span-.13) if sign==1 else (-span+.13,)):
            for y in (1.19,2.33):
                h.bolt(mid+dx,y,sign*.411,.049)
        # The stepped steel tongues bridge each vertical joint, leaving a
        # shadow beneath their shoulders like the reference's keyed blocks.
        if right < 2.95:
            key=[(-.09,1.06),(.05,1.06),(.05,1.65),(.135,1.72),
                 (.135,1.99),(-.09,1.99)]
            kit.prism("precast_key",key,.108,(right,0,sign*.352),cement,"z",0)


def end_cap(sign):
    x = sign*3.27
    # Cast shoulder and shoe land entirely inside the two-lane span.
    foot = [(-.63,0),(.63,0),(.63,.21),(.49,.52),(-.49,.52),(-.63,.21)]
    h.solid_prism("shoe",foot,.66,x,h.iron(),"x",.036)
    h.solid_box("spine",(.57,2.32,.88),(x,1.62,0),h.iron(),.043)
    head = [(-.53,2.68),(.53,2.68),(.53,3.02),(.40,3.20),(-.40,3.20),(-.53,3.02)]
    h.solid_prism("armour_head",head,.65,x,h.yellow(),"x",.032)
    for face in (-1,1):
        brow=[(-.22,2.73),(.22,2.73),(.26,2.81),(.20,2.99),(-.21,2.99),(-.26,2.90)]
        kit.prism("replaceable_brow",brow,.033,(x,0,face*.533),h.yellow(),"z",0)
        for dx in (-.17,.17):
            h.bolt(x+dx,2.85,face*.558,.042)
        # Two yellow diagonals continue up the boot's canted impact face.
        for dx in (-.23,.035):
            band=[(dx,.034),(dx+.12,.034),(dx+.23,.21),(dx+.11,.21)]
            kit.prism("shoe_stripe",band,.01,(x,0,face*.627),h.yellow(),"z",0)
        kit.box("edge_socket",(.29,2.22,.046),(x,1.59,face*.452),h.black(),0)
        if face == 1:
            cross=[(-.092,0),(.092,0),(.092,.022),(.033,.042),(-.033,.042),(-.092,.022)]
            lens=kit.prism("light_edge_l" if sign<0 else "light_edge_r",cross,2.13,
                           (x,1.59,.468),h.signal(),"z",0)
            lens.rotation_euler.x=math.pi/2
            lens.data.materials.append(kit.mat("edge_reflector","FF561A",.30,.05,4.8))
            for polygon in lens.data.polygons:
                if polygon.normal.z > .99:
                    polygon.material_index=1
        else:
            kit.box("rear_insert",(.16,2.13,.04),(x,1.59,-.473),h.yellow(),.017)
        kit.box("cap_clamp",(.40,.14,.09),(x,.52,face*.473),h.rim(),0)
        # Striped yellow corner castings frame the long inset optic.
        for flank in (-1,1):
            rail_x=x+flank*.20
            kit.box("lens_jamb",(.102,2.18,.042),(rail_x,1.59,face*.454),h.yellow(),0)
            for y in (.76,1.29,1.82,2.35):
                mark=[(-.051,y),(.051,y+.085),(.051,y+.24),(-.051,y+.155)]
                kit.prism("jamb_stripe",mark,.008,(rail_x,0,face*.480),h.black(),"z",0)
    outer=x+sign*.299
    kit.prism("calf_guard",[(-.47,.44),(.47,.44),(.47,1.11),(.32,1.38),
                (-.41,1.24)],.053,(outer,0,0),h.yellow(),"x",0)
    kit.prism("upper_guard",[(-.39,1.40),(.35,1.54),(.39,2.77),
                (-.39,2.77)],.054,(outer,0,0),h.yellow(),"x",0)
    for z in (-.28,.28):
        h.bolt(x+sign*.312,1.10,z,.052,"x")
    for y in (1.67,1.81,1.95,2.09):
        kit.box("relief_grille",(.018,.071,.46),(x+sign*.318,y,0),h.black(),0)


def beacon(index, x, rail):
    # Angular red Fresnel dome on a flared saddle. Reserve the rail between
    # domes for feet. A twelve-sided turning retains the silhouette at speed.
    for sign in (-1,1):
        kit.prism("saddle",[(-.19,3.20),(-.14,2.82),(.14,2.82),(.19,3.20)],
                  .063,(x,0,sign*.42),rail,"z",0)
    kit.hull_box("beacon_socket_"+str(index),(.31,.34,.31),(x,3.37,0))
    kit.lathe("socket",[(0,.201),(.081,.178)],(x,HEIGHT,0),h.black(),"y",12)
    lamp=kit.lathe("light_beacon_"+str(index),[(.077,.166),(.098,.184),(.147,.184),
                   (.159,.169),(.232,.167),(.246,.174),(.277,.157),(.322,.122),(.345,.065)],
                   (x,HEIGHT,0),h.signal(),"y",12)
    glow("fx_glow_"+str(index),(x,HEIGHT+.215,.184),.64 if abs(x)>3 else 1.15,
         .51,"FF280F",1.15,spokes=8)
    lamp.data.materials.append(kit.mat("fluted_lens_core","FF591C",.28,.05,5.2))
    lamp.data.materials.append(kit.mat("ruby_glass","B32619",.28,.12,1.35))
    for face in lamp.data.polygons:
        tier, spoke=divmod(face.index,12)
        if tier in (0,2,4,7):
            face.material_index=2
        elif tier in (1,3,5,6) and spoke%6<3:
            face.material_index=1


def build():
    rail=kit.mat("cap_steel","4E4D55",.54,.46)
    cement=precast()
    patch=cement.node_tree.nodes["Image Texture"].image
    patch.scale(256,196)
    patch.pack()
    for left,right in ((-2.95,-1.80),(-1.80,0),(0,1.80),(1.80,2.95)):
        precast_bay(left,right,cement,rail)
    for sign in (-1,1):
        end_cap(sign)
    guard=[(-.63,3.18),(-.51,3.13),(-.32,2.80),(.32,2.80),(.51,3.13),
           (.63,3.18),(.76,2.89),(.47,2.89),(.34,2.68),(-.37,2.68),(-.48,2.89),(-.76,2.89)]
    kit.prism("sensor_jaw",guard,.086,(0,0,.412),h.yellow(),"z",.018)
    kit.prism("optic_well",[(-.34,3.15),(.34,3.15),(.21,2.81),(-.21,2.81)],
              .072,(0,0,.443),h.black(),"z",.016)
    kit.cyl("optic_ring",.181,.048,(0,2.986,.464),h.rim(),"z",14,0)
    kit.cyl("optic_gasket",.146,.034,(0,2.986,.49),h.black(),"z",14,0)
    lens=kit.lathe("light_sensor",[(0,.105),(.025,.101),(.044,.072),(.052,.029)],
                   (0,2.986,.509),kit.mat("sensor_ice","32EDFF",.22,.18,3.4),"z",14)
    lens.data.materials.append(kit.mat("receiver_blue","086895",.25,.24,.84))
    for face in lens.data.polygons:
        if face.index//14 in (1,2) or face.index>=42:
            face.material_index=1
    for index,x in enumerate(BEACONS,1):
        beacon(index,x,rail)
    for index,(a,b) in enumerate(zip(BEACONS,BEACONS[1:]),1):
        kit.top("wall_"+str(index),a+.21,b-.21,-.36,.36,HEIGHT)
