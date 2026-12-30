"""Loose port cargo. Drum axis is X and the model origin is its roll centre."""
import math

import hazard_b as h
import kit
from kit import box, cyl, lathe, mat, prism

RADIUS = .88
LENGTH = 2.22


def stamped_label(angle, points, offset, material, name):
    # Clip the ink to each of the sixteen flats so there is no floating card
    # and the centre of the diamond never sinks into the curved steel.
    def clip(poly, u, sign):
        out = []
        for (x1,y1),(x2,y2) in zip(poly,poly[1:]+poly[:1]):
            a, b = sign*(y1-u), sign*(y2-u)
            if a >= 0:
                out.append((x1,y1))
            if a*b < 0:
                out.append((x1 + (x2-x1)*(u-y1)/(y2-y1),u))
        return out

    facets = 16
    step = math.tau/facets
    for i in range(-2,facets+2):
        lo, hi = (i*step-angle)*RADIUS, ((i+1)*step-angle)*RADIUS
        clipped = clip(clip(points,lo,1),hi,-1)
        if len(clipped) < 3:
            continue
        vertices=[]
        for x,u in clipped:
            t=(u-lo)/(hi-lo)
            y=(1-t)*math.sin(i*step) + t*math.sin((i+1)*step)
            z=(1-t)*math.cos(i*step) + t*math.cos((i+1)*step)
            vertices.append((x,y*(RADIUS+offset),z*(RADIUS+offset)))
        h.mesh(name,vertices,[tuple(range(len(clipped)))],material)


def drum(explosive=False):
    shell = mat("red_oxide_drum", "AF332E", .53, .26) if explosive else mat("marine_petrol","285952",.53,.25)
    end = mat("dark_chime", "333F46", .57, .40)
    steel = mat("galvanized_band","96A6AB",.47,.50)
    placard = mat("warning_ivory","F5DCA5",.59,.06)
    equator = [(-1.105,.78),(-1.065,.84),(-.98,.85),(-.89,.88),
               (.89,.88),(.98,.85),(1.065,.84),(1.105,.78)]
    shell_obj = lathe("cold_rolled_shell",equator,(0,0,0),shell,axis="x",verts=16)
    for p in shell_obj.data.polygons:
        p.use_smooth=False
    for side in (-1,1):
        for x,r,w,m in [(.66,.917,.12,steel),(1.066,.891,.095,end),(.79,.886,.054,placard)]:
            cyl("rolling_hoop",r,w,(side*x,0,0),m,axis="x",verts=16,bevel=.013,smooth=False)
        cyl("dished_end",.764,.029,(side*1.113,0,0),shell,axis="x",verts=16,bevel=.018)
        cyl("end_groove",.635,.021,(side*1.131,0,0),end,axis="x",verts=16)
        cyl("pressed_end",.601,.022,(side*1.143,0,0),shell,axis="x",verts=16)
        for z,y,r in [(-.32,.26,.125),(.38,-.23,.077)]:
            cyl("bung_collar",r,.044,(side*1.165,y,z),steel,axis="x",verts=10)
            cyl("bung_screw",r*.69,.043,(side*1.185,y,z),end,axis="x",verts=6)
    diamond=[(-.53,0),(0,-.53),(.53,0),(0,.53)]
    oil=[(-.23,-.10),(-.19,-.22),(-.07,-.29),(.08,-.29),(.20,-.19),
         (.23,-.06),(.18,.055),(.03,.31),(.00,.37),(-.16,.10)]
    flame=[(-.24,-.05),(-.17,-.22),(-.04,-.29),(.11,-.26),(.25,-.09),
           (.22,.13),(.14,.04),(.13,.19),(-.02,.37),(-.01,.20),(-.12,.07),
           (-.18,.17),(-.18,.08)]
    # Four placards around the shell give a warning from every roll angle.
    for i in range(4):
        a = (i+.125)*math.pi/2
        stamped_label(a,diamond,.006,end,"placard_border")
        stamped_label(a,[(x*.91,u*.91) for x,u in diamond],.010,
                      h.yellow() if explosive else placard,"placard_field")
        stamped_label(a,flame if explosive else oil,.014,end,"cargo_symbol")
    lamp_mat = h.red() if explosive else mat("drum_amber", "FB831E", .32, .0, 2.4)
    # The arc of the warning rim is visible from the end as well as the side.
    for side, suffix in [(-1,"l"),(1,"r")]:
        lathe("light_rim_"+suffix,[(-.029,.891),(-.018,.904),(.018,.904),(.029,.891)],
              (side*.93,0,0),lamp_mat,axis="x",verts=16,caps=False)
    kit.volume("drum_strike","kill" if explosive else "throw",(2.42,1.84,1.84),(0,0,0))


def crate():
    timber=mat("crate_plywood", "B88A52",.83,.03)
    board=mat("wood_battens","D4AD72",.75,.04)
    fitting=mat("cargo_fittings","566572",.48,.42)
    box("ply_case",(1.80,1.45,1.57),(0,0,0),timber,.045)
    for z in (-.80,.80):
        for x in (-.77,.77):
            box("end_batten",(.17,1.45,.078),(x,0,z),board,.012)
        for y in (-.60,.60):
            box("edge_batten",(1.83,.16,.080),(0,y,z),board,.012)
        box("diagonal_brace",(1.80,.16,.072),(0,0,z),board,.016,rot=(0,0,.60))
    for x in (-.58,.58):
        for z in (-.852,.852):
            box("strap",(.14,1.50,.034),(x,0,z),fitting,.009)
        for y in (-.744,.744):
            box("strap",(.14,.048,1.73),(x,y,0),fitting,.009)
    for x in (-.925,.925):
        side=1 if x>0 else -1
        box("painted_panel",(.035,.77,1.04),(x,0,0),h.recess(),.014)
        for z in (-.22,.22):
            prism("this_way_up",[(z-.065,-.26),(z+.065,-.26),(z+.065,.08),
                  (z+.16,.08),(z,.28),(z-.16,.08),(z-.065,.08)],
                  .018,(x+side*.025,0,0),board,bevel=0)
    for side,suffix in [(-1,"l"),(1,"r")]:
        box("light_corner_"+suffix,(.20,.13,.095),(side*.78,.58,.853),
            mat("corner_marker","FF8C31",.3,0,2.7),.02)
    kit.volume("crate_strike","throw",(1.90,1.54,1.74),(0,0,0))
