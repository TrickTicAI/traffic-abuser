"""One lit end post for the modular wall. Place a pair outside the gap.
The 3.6 m opening is measured between posts. The adjoining wall and scale
van are omitted. Two lenses let the same part frame either side of the gap.
R1 fitted the straight lamp in a dark column. R2 striped the side inserts,
separated head from shaft and captured the lens at each end. R3 surrounded
the luminous core with a red lens and metal retainers, then fitted the crown
beacon and mounting bolts. R4 flared the bumper into the shaft, added lens
retaining clips and reduced the beacon height for the collision clearance.
R5 fitted the wall's full-height red dome and changed both column diffusers
to the same deep-red emitter with a dark ruby surround.
R6 crowned each long lens with a narrow brighter core and fluted shoulders
to give the two-sided warning depth at roof height."""
import math

import kit
import hazard_a as h

BASE, NECK, HEIGHT = .76, .54, 3.2
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 148, 1.75, 5.05
PLAYER_VIEW = (1.2, 4.82, 3.4)


def build():
    h.solid_box("shoe",(BASE,.29,.92),(0,.145,0),h.iron(),.055)
    h.solid_prism("bumper", [(-.355,.25),(.355,.25),(.278,.56),(-.278,.56)],
                  .81,0,h.iron(),bevel=.03)
    h.solid_box("stanchion",(NECK,HEIGHT-.29-.32,.72),(0,(HEIGHT+.29-.32)/2,0),h.iron(),.053)
    h.solid_box("head",(.68,.38,.85),(0,HEIGHT-.19,0),h.iron(),.066)
    for side,label in ((1,"light_gap"),(-1,"light_gap_reverse")):
        kit.box("lamp_well",(.34,2.47,.082),(0,1.57,side*.365),h.black(),.036)
        kit.box("red_prism",(.285,2.41,.060),(0,1.57,side*.413),
                kit.mat("lens_red","971C1A",.26,.25),.019)
        profile = [(-.091,0),(.091,0),(.091,.026),(.031,.055),(-.031,.055),(-.091,.026)]
        lens = kit.prism(label,[(x,side*d) for x,d in profile],2.35,
                         (0,1.57,side*.423),h.signal(),"z",.006)
        lens.rotation_euler.x = math.pi/2
        lens.data.materials.append(kit.mat("fluted_lens_core","FF2913",.30,.03,5.4))
        for face in lens.data.polygons:
            if face.normal.z*side > .99:
                face.material_index = 1
        for y in (.49,2.64):
            kit.box("retaining_clip",(.293,.023,.035),(0,y,side*.452),h.iron(),.005)
        for x in (-.18,.18):
            kit.box("keeper",(.047,2.50,.09),(x,1.59,side*.385),h.rim(),.012)
    for side in (-1,1):
        # Short enamel panels change pitch at the casing joints.
        for y in (.39,1.19,1.99):
            kit.box("side_insert",(.035,.78,.66),(side*.276,y+.39,0),h.black(),.018)
            h.bands(-.30,.30,y+.028,y+.75,side*.296,.53,.61,axis="x")
        for y in (.33,2.80):
            kit.box("lens_cage",(.32,.10,.10),(0,y,side*.393),h.rim(),.018)
    h.dome("light_beacon",0,HEIGHT,0,.165,.315)
    for sign in (-1,1):
        for x in (-.255,.255):
            h.bolt(x,.147,sign*.459,.053)
        hood = [(-.29,.0),(-.15,-.13),(.15,-.13),(.29,0),(.25,.055),(-.25,.055)]
        kit.prism("optic_hood",hood,.032,(0,3.12,sign*.432),h.iron(),"z",.012)
    h.eye(0,2.99,.423,radius=.071)
