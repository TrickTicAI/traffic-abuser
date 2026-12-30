"""One lane of the precast wall. The separate gap posts and further segments
are placed by the level. The solid cap is the landing surface at 3.2 m;
the cap between beacon saddles stays walkable. The scale van is omitted.
R1 blocked in the Jersey foot, steel cap and striped face. R2 divided the face
into bolted panels and inset the optic in an enamel jaw. R3 fitted drain
grates, cap dogs and wider low-profile lenses, and recessed the sensor.
R4 split the precast footing and added aggregate spalls and enamel strike marks.
R5 opened the double slope of the foot, mapped concrete grain from the approved
precast face and fitted deep steel cap brackets and two equally spaced domes.
R6 corrected the aggregate scale, darkened the toe, exposed the black optic
pocket and fastened both sides of each beacon saddle.
"""
from pathlib import Path

import bpy
import numpy as np
import kit
import hazard_a as h

WIDTH, FOOT, BODY, HEIGHT = 3.6, .64, .315, 3.2
EYE_YAW, EYE_DISTANCE = 143, 1.47
PLAYER_VIEW = (1.1, 4.82, 4.8)


def precast():
    # This crop is aggregate from one uninterrupted toe face of the approved
    # wall. Mirror its boundaries so adjacent UV tiles meet at matching grains.
    ref_path = Path(__file__).resolve().parents[2] / "inputs/hz-roadblock.png"
    source = bpy.data.images.load(str(ref_path))
    w,hgt = source.size
    pixels = np.empty(w*hgt*4,dtype=np.float32)
    source.pixels.foreach_get(pixels)
    grain = pixels.reshape(hgt,w,4)[hgt-555:hgt-522,293:466]
    # Remove the warm cast of the reference lighting from the cement itself.
    grain = grain.copy()
    grey = grain[:,:,:3].mean(axis=2,keepdims=True)
    grain[:,:,:3] = grain[:,:,:3]*.45 + grey*.55
    row = np.concatenate((grain,grain[:,::-1]),axis=1)
    tile = np.tile(np.concatenate((row,row[::-1]),axis=0),(4,1,1))
    patch = bpy.data.images.new("approved_cast_concrete",width=tile.shape[1],height=tile.shape[0],alpha=False)
    patch.pixels.foreach_set(tile.ravel())
    patch.pack()
    bpy.data.images.remove(source)
    material = kit.mat("cast_concrete","A69788",.95)
    nodes = material.node_tree.nodes
    texture = nodes.new("ShaderNodeTexImage")
    texture.image = patch
    material.node_tree.links.new(texture.outputs["Color"],nodes["Principled BSDF"].inputs["Base Color"])
    return material


def build():
    cement = precast()
    rail = kit.mat("cap_steel", "4E4D55", .54, .46)
    enamel = kit.mat("traffic_yellow", "FFBE13", .46, .28)
    toe = [(-FOOT,0),(FOOT,0),(FOOT,.31),(BODY,1.00),(-BODY,1.00),(-FOOT,.31)]
    foot = cement.copy()
    foot.name = "road_grimed_concrete"
    texture = foot.node_tree.nodes["Image Texture"]
    texture.image = texture.image.copy()
    pixels = np.empty(len(texture.image.pixels),dtype=np.float32)
    texture.image.pixels.foreach_get(pixels)
    pixels.reshape(-1,4)[:,:3] *= .77
    texture.image.pixels.foreach_set(pixels)
    texture.image.pack()
    for x in (-WIDTH/4, WIDTH/4):
        casting = kit.prism("cast_toe",toe,WIDTH/2-.018,(x,0,0),cement,"x",.034)
        casting.data.materials.append(foot)
        for face in casting.data.polygons:
            if face.center.z < .30:
                face.material_index = 1
    kit.hull_prism("toe",toe,WIDTH,0,"x")
    for x in (-WIDTH/4,WIDTH/4):
        h.solid_box("precast_web",(WIDTH/2-.016,1.92,BODY*2),(x,1.94,0),cement,.031)
    h.solid_box("strike_cap",(WIDTH,.38,.84),(0,HEIGHT-.19,0),rail,.055)
    # A level may repeat these segments at 3.6 m pitch. The horns sit on the
    # quarter marks; both the middle and the landings across seams stay clear.
    for label,left,right in (("wall_l",-WIDTH/2,-1.08),("wall",-.72,.72),
                             ("wall_r",1.08,WIDTH/2)):
        kit.top(label,left,right,-.38,.38,HEIGHT)
    for side in (-1, 1):
        for x in (-.855,.855):
            plate = [(-.79,1.22),(-.70,1.12),(.73,1.12),(.79,1.20),
                     (.79,2.42),(.69,2.50),(-.79,2.50)]
            kit.prism("strike_panel",plate,.092,(x,0,side*(BODY+.023)),h.black(),"z",.023)
            h.bands(x-.74,x+.74,1.16,2.458,side*(BODY+.075),1.10,.81,enamel)
            for dx in (-.66,.66):
                for y in (1.27,2.34):
                    h.bolt(x+dx,y,side*(BODY+.087),.048)
        for x in (-.90,.90):
            saddle = [(-.22,3.19),(-.18,2.73),(.16,2.73),(.22,3.19)]
            kit.prism("cap_dog",saddle,.08,(x,0,side*.42),rail,"z",.018)
            h.bolt(x,2.86,side*.469,.056)
            kit.box("drain_recess",(.42,.12,.014),(x,.09,side*FOOT),h.black(),.016)
            for dx in (-.125,.0,.125):
                kit.box("drain_web",(.024,.096,.02),(x+dx,.09,side*(FOOT+.008)),h.rim(),.003)
        for x in (-1.60,-.13,.13,1.6):
            kit.cyl("form_tie",.038,.009,(x,2.67,side*(BODY+.004)),h.black(),"z",10,0)
        aggregate = kit.mat("exposed_aggregate","666356",.96)
        for x,y,w in ((-1.62,.23,.13),(-.85,.19,.05),(-.27,.2,.09),
                      (.12,.16,.07),(.53,.23,.16),(1.46,.18,.11)):
            kit.prism("toe_spall",[(0,0),(w,.012),(w*.72,.03),(w*.4,.024)],
                      .003,(x,y,side*(FOOT+.002)),aggregate,"z",0)
        for x,y,w in ((-1.48,1.32,.20),(-1.35,1.29,.09),(.58,2.28,.15),(1.27,1.31,.12)):
            kit.prism("enamel_chip",[(0,0),(w,.024),(w*.57,.011),(w*.11,-.006)],
                      .003,(x,y,side*(BODY+.082)),h.rim(),"z",0)
        jaw = [(-.57,2.99),(-.44,2.93),(-.29,2.66),(.29,2.66),
               (.44,2.93),(.57,2.99),(.42,3.13),(-.42,3.13)]
        kit.prism("sensor_guard",jaw,.096,(0,0,side*.423),h.yellow(),"z",.022)
        kit.prism("receiver_pocket",[(-.31,2.98),(-.205,2.73),(.205,2.73),(.31,2.98)],
                  .037,(0,0,side*.482),h.black(),"z",.015)
    for x,label in ((-.90,"l"),(.90,"r")):
        h.dome("light_beacon_"+label,x,HEIGHT,0,.165,.315)
    h.eye(0,2.85,.487,radius=.083)
