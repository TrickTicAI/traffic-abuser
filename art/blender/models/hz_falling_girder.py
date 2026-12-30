"""Broad-flanged structural steel, with a rolled I-section and hazard-painted tips."""
import hazard_b as h
import kit
from kit import box, cyl, mat

EYE_YAW = 142
EYE_HEIGHT = 2.95
EYE_DISTANCE = 1.20
LENGTH=7.2


def build():
    red = mat("red_oxide_primer","A44D38",.69,.29)
    wear = mat("scuffed_steel","849099",.51,.48)
    box("web",(LENGTH,.84,.16),(0,0,0),red,.024)
    for y in (-.45,.45):
        box("flange",(LENGTH,.14,.87),(0,y,0),red,.022)
        for z in (-.424,.424):
            box("exposed_edge",(LENGTH-.14,.042,.032),(0,y,z),wear,.004)
    for x in [-3.27,-1.44,1.44,3.27]:
        box("stiffening_plate",(.085,.82,.65),(x,0,0),h.iron(),.011)
    for sign,label in [(-1,"l"),(1,"r")]:
        x=sign*(LENGTH/2-.65)
        for z in (-.092,.092):
            box("warning_plate",(1.04,.62,.038),(x,0,z),h.recess(),.025)
            h.stripes(.98,.55,(x,0,z*1.24),.40)
        # Small self-powered warning cartridge is clipped to the exposed end.
        box("end_lamp_housing",(.27,.19,.37),(x,.61,0),h.recess(),.022)
        cyl("light_end_"+label,.095,.23,(x,.71,0),h.red(),axis="y",verts=10,radius2=.076)
    kit.volume("girder_impact","kill",(LENGTH,1.04,.88),(0,0,0))
