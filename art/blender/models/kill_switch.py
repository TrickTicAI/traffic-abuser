"""Runner's field case. The case measures 0.45 x 0.35 x 0.15 m before fittings.
The clear guard rests open as in the three-quarter reference and can fold over the button.
The shoulder strap is modelled in a fixed carrying loop; one box encloses the case.

R1: armoured box, handle and webbing, wired indicator panel, working guard pivot.
R2: split diagonal safety paint, populated circuit board, clearer guard and hinge brackets.
R3: swing the guard open to match the main view; glazed board bezel, strap buckles and hazard wraps.
R4: moulded handle grip, rear service seam, pilot surround, captive screws and board lands.
R5: cap the fibre at its glands for the workshop solid-mesh pass.
"""

import math
import bpy
import kit
from mathutils import Matrix, Vector

from kit import box, cyl, hull_box, looks_only, mat, moving
from props import chamfered, frame, mesh, optical_material, plate

WIDTH, HEIGHT, DEPTH = 0.45, 0.35, 0.15
BX, BY = -0.069, 0.041
EYE_YAW = 24
EYE_HEIGHT = 0.41
EYE_DISTANCE = 1.34


def strap(material):
    # The webbing turns its broad side toward the viewer as it drops from the lugs.
    path = [(-0.239,0.081,0),(-0.257,0.055,-0.018),(-0.270,-0.048,-0.038),
            (-0.287,-0.168,-0.057),(-0.279,-0.213,-0.067),(-0.254,-0.234,-0.076),
            (-0.192,-0.249,-0.083),(-0.108,-0.256,-0.091),(0.012,-0.258,-0.093),
            (0.117,-0.251,-0.087),(0.207,-0.238,-0.075),(0.255,-0.212,-0.064),
            (0.278,-0.170,-0.05),(0.270,-0.072,-0.03),(0.257,0.038,-0.014),(0.237,0.082,0)]
    pts, faces = [], []
    for i,(x,y,z) in enumerate(path):
        before,after = path[max(0,i-1)],path[min(len(path)-1,i+1)]
        n = Vector((before[1]-after[1],after[0]-before[0])).normalized()
        for w,t in ((-1,-1),(1,-1),(1,1),(-1,1)):
            pts.append((x+w*n.x*0.014,y+w*n.y*0.014,z+t*0.002))
        if i:
            for j in range(4):
                a,b = (i-1)*4+j,(i-1)*4+(j+1)%4
                faces.append((a,b,b+4,a+4))
    faces += [(0,1,2,3),tuple(range(len(pts)-4,len(pts)))]
    mesh("woven_sling",pts,faces,material,0.001)


def cable(material):
    path = [(-0.177,0.012,-0.096),(-0.187,0.009,-0.104),(-0.199,0,-0.107),
            (-0.202,-0.018,-0.107),(-0.199,-0.04,-0.105),(-0.193,-0.060,-0.101),
            (-0.192,-0.079,-0.096)]
    pts, faces = [], []
    for i,point in enumerate(path):
        tangent = Vector(path[min(len(path)-1,i+1)])-Vector(path[max(0,i-1)])
        normal = tangent.cross(Vector((0,0,1))).normalized()
        across = tangent.normalized().cross(normal)
        for j in range(8):
            a = math.tau*j/8
            pts.append(Vector(point)+0.0054*(normal*math.cos(a)+across*math.sin(a)))
            if i:
                u,v = 8*(i-1)+j,8*(i-1)+(j+1)%8
                faces.append((u,v,v+8,u+8))
    faces += [tuple(range(8)),tuple(range(len(pts)-8,len(pts)))]
    mesh("light_cable",pts,faces,material)


def stripe(outline, low, high):
    """Clip the painted diagonal to each adjoining shell and inset cover."""
    for boundary, sign in ((low,1),(high,-1)):
        out = []
        for a,b in zip(outline,outline[1:]+outline[:1]):
            da,db = sign*(sum(a)-boundary),sign*(sum(b)-boundary)
            if da >= 0:
                out.append(a)
            if (da < 0) != (db < 0):
                t = da/(da-db)
                out.append(tuple(p+(q-p)*t for p,q in zip(a,b)))
        outline = out
    return outline


def build():
    graphite = mat("case_graphite","636469",0.58,0.32)
    rubber = mat("overmould","34353A",0.73,0.11)
    steel = mat("worn_gunmetal","939298",0.39,0.59)
    orange = mat("rescue_enamel","E87528",0.44,0.21)
    copper = mat("board_copper","553324",0.45,0.36)
    ember = mat("board_amber","FF981C",0.34,0.18,1.2)
    cyan = mat("fibre","24E1EB",0.31,0.12,1.45)
    red = mat("button_red","EA3225",0.34,0.20,0.41)
    outline = chamfered(0,0,WIDTH,HEIGHT,0.031)
    plate("shell",outline,DEPTH,0,graphite,0.006)
    hull_box("case",(WIDTH,HEIGHT,DEPTH),(0,0,0))
    for sx in (-1,1):
        for sy in (-1,1):
            profile = [(sx*x,sy*y) for x,y in [(0.143,0.169),(0.148,0.141),(0.192,0.105),
                       (0.221,0.108),(0.225,0.138),(0.189,0.175),(0.154,0.175)]]
            plate("corner_boot",profile,0.162,0,rubber,0.004)
        lug = chamfered(sx*0.227,0.102,0.036,0.052,0.006)
        hole = chamfered(sx*0.227,0.102,0.020,0.033,0.004)
        frame("strap_lug",lug,hole,0.019,0,steel,0.002)
    handle = [(-0.113,0.164),(-0.109,0.209),(-0.086,0.235),(0.084,0.235),
              (0.108,0.211),(0.115,0.164),(0.090,0.164),(0.084,0.201),
              (0.073,0.211),(-0.073,0.211),(-0.087,0.195),(-0.089,0.164)]
    plate("carry_handle",handle,0.047,0,rubber,0.004)
    for side in (-1,1):
        box("handle_foot",(0.044,0.011,0.059),(side*0.101,0.177,0),steel,0.002)
    for j in range(5):
        box("grip_rib",(0.014,0.007,0.043),((j-2)*0.030,0.211,0),graphite,0.002)
    with looks_only():
        strap(mat("webbing","373738",0.91,0.02))
        plate("shoulder_pad",chamfered(0,-0.255,0.175,0.041,0.011),0.014,-0.092,rubber,0.003)
        for sx in (-1,1):
            cx,cy,cz = sx*0.265,-0.035,-0.038
            buckle = chamfered(cx,cy,0.038,0.042,0.006)
            hole = chamfered(cx,cy,0.027,0.027,0.003)
            frame("webbing_buckle",buckle,hole,0.009,cz-0.002,steel,0.001)
            box("strap_keeper",(0.032,0.018,0.008),(cx+sx*0.005,cy-0.041,cz-0.002),orange,0.002)
        pad = chamfered(0,-0.255,0.163,0.033,0.008)
        plate("reinforced_webbing",pad,0.003,-0.101,graphite,0.001)
        plate("pad_colour",[(0.034,-0.268),(0.055,-0.268),(0.071,-0.242),(0.049,-0.242)],
              0.001,-0.103,orange)
    # The case faces -z: positive x is on the viewer's left.
    cover = chamfered(0,0,0.389,0.291,0.025)
    for s in (-1,1):
        plate("service_cover",cover,0.009,s*0.077,graphite,0.003)
        for low,high in ((0.251,0.296),(-0.286,-0.252)):
            for panel, z in ((outline,0.0755),(cover,0.082)):
                patch = stripe(panel,low,high)
                plate("paint_slash",patch,0.001,s*z,orange)
        for sx in (-1,1):
            for sy in (-1,1):
                cyl("cover_bolt",0.006,0.005,(sx*0.174,sy*0.115,s*0.084),steel,axis="z",verts=8,bevel=0.001)
    rear_outline = chamfered(0,0,0.333,0.243,0.019)
    frame("rear_seam",rear_outline,chamfered(0,0,0.326,0.236,0.017),0.002,0.083,
          rubber,0.0005)
    for x in (-0.152,0.152):
        for y in (-0.108,0.108):
            cyl("rear_captive_screw",0.004,0.004,(x,y,0.084),steel,axis="z",verts=8,bevel=0)
    # Continue each painted diagonal around the shell return.
    for low,high in ((0.251,0.296),(-0.286,-0.252)):
        sign = 1 if low>0 else -1
        x,y = sign*(WIDTH/2+0.0005),sign*(HEIGHT/2+0.0005)
        y0,y1 = low-x,high-x
        x0,x1 = low-y,high-y
        box("edge_paint",(0.001,y1-y0,DEPTH),(x,(y1+y0)/2,0),orange,0)
        box("edge_paint",(x1-x0,0.001,DEPTH),((x1+x0)/2,y,0),orange,0)
    window = chamfered(0.093,0.012,0.126,0.151,0.017)
    plate("circuit_bay",window,0.02,-0.09,steel,0.003)
    plate("pcb",chamfered(0.093,0.012,0.107,0.131,0.012),0.006,-0.102,copper,0.001)
    # IC packages, solder lands and right-angle traces behind a smoked lens.
    for x,y,w,h in [(0.091,-0.002,0.028,0.033),(0.117,0.049,0.019,0.018),
                    (0.060,0.052,0.012,0.023),(0.123,-0.029,0.012,0.012)]:
        box("package",(w,h,0.005),(x,y,-0.107),rubber,0.0012)
        for side in (-1,1):
            for j in range(4):
                box("land",(0.004,0.002,0.002),(x+side*(w/2+0.001),(j-1.5)*h/4+y,-0.106),steel,0)
    for x,y,length in [(0.050,-0.044,0.041),(0.058,-0.03,0.020),(0.101,0.024,0.044),
                       (0.109,0.014,0.025),(0.121,-0.011,0.028),(0.079,-0.044,0.017)]:
        box("trace",(0.0025,length,0.002),(x,y+length/2,-0.106),ember,0)
        box("trace",(0.012,0.0025,0.002),(x+0.005,y+length,-0.106),ember,0)
    for x,y in [(0.053,0.019),(0.063,-0.025),(0.136,0.038),(0.128,-0.011)]:
        box("capacitor",(0.005,0.013,0.004),(x,y,-0.108),ember,0.0007)
    for x,y in [(0.091,-0.028),(0.081,0.024),(0.116,0.033)]:
        for i in range(3):
            cyl("test_pad",0.0018,0.001,(x+i*0.0045,y,-0.106),steel,
                axis="z",verts=6,bevel=0)
    lens = optical_material("amber_lens","E8AE78",0.045,0.14)
    plate("circuit_glass",chamfered(0.093,0.012,0.109,0.134,0.012),0.002,-0.112,lens)
    frame("window_seal",window,chamfered(0.093,0.012,0.108,0.132,0.013),0.006,-0.114,graphite,0.001)
    for x,y in ((0.144,0.059),(0.141,-0.042),(0.045,-0.042),(0.045,0.060)):
        cyl("window_screw",0.0035,0.003,(x,y,-0.117),steel,axis="z",verts=6,bevel=0)
    mount = chamfered(BX,BY,0.133,0.135,0.014)
    plate("switch_mount",mount,0.023,-0.09,rubber,0.004)
    cyl("switch_bezel",0.050,0.019,(BX,BY,-0.108),steel,axis="z",verts=32,bevel=0.003)
    cyl("light_button",0.041,0.021,(BX,BY,-0.122),red,axis="z",verts=32,bevel=0.005)
    pivot = (BX,0.115,-0.137)
    for side in (-1,1):
        box("hinge_bracket",(0.017,0.021,0.065),(BX+side*0.056,0.109,-0.112),
            graphite,0.004)
    cyl("pivot_pin",0.006,0.125,pivot,steel,axis="x",verts=12,bevel=0.001)
    with looks_only(), moving("guard",pivot,"rotate",(1,0,0),[-128,0],"Close over the button by rotating -128 degrees about the hinge."):
        # Build in a flat local plane then rotate the whole assembly around its hinge.
        start = len(kit.parts)
        lid = chamfered(BX,0.054,0.132,0.122,0.014)
        glass = optical_material("safety_glass","C5E3F1",0.115,0.06)
        plate("clear_guard",lid,0.005,pivot[2],glass,0.002)
        opening = chamfered(BX,0.054,0.123,0.111,0.011)
        frame("guard_edge",lid,opening,0.006,pivot[2],steel,0.001)
        for side in (-1,1):
            cyl("hinge_knuckle",0.008,0.029,(BX+side*0.042,pivot[1],pivot[2]),steel,axis="x",verts=12,bevel=0.001)
        bpy.context.view_layer.update()
        p = kit.g(*pivot)
        xf = Matrix.Translation(p) @ Matrix.Rotation(math.radians(128),4,"X") @ Matrix.Translation(-p)
        for obj in kit.parts[start:]:
            obj.matrix_world = xf @ obj.matrix_world
    for sx in (-1,1):
        for sy in (-1,1):
            cyl("switch_mount_screw",0.0045,0.004,(BX+sx*0.055,BY+sy*0.052,-0.103),
                steel,axis="z",verts=6,bevel=0.0006)
    for x in (0.068,0.082,0.096):
        box("vent",(0.005,0.036,0.002),(x,-0.102,-0.083),rubber,0.0008,rot=(0,0,-0.54))
    plate("indicator_tray",chamfered(BX,-0.071,0.147,0.037,0.009),0.012,-0.091,rubber,0.002)
    frame("indicator_face",chamfered(BX,-0.071,0.14,0.032,0.008),
          chamfered(BX,-0.071,0.127,0.022,0.006),0.003,-0.099,steel,0.0008)
    for j in range(4):
        box(f"light_led_{j}",(0.016,0.010,0.005),(BX+0.046-j*0.03,-0.071,-0.099),
            ember if j<3 else cyan,0.002)
    for x,y in ((-0.177,0.012),(-0.192,-0.079)):
        cyl("cable_gland",0.014,0.024,(x,y,-0.090),steel,axis="z",verts=8,bevel=0.002)
    cyl("strain_relief",0.0095,0.021,(-0.201,-0.030,-0.106),rubber,axis="y",verts=8,bevel=0.002)
    cable(cyan)
