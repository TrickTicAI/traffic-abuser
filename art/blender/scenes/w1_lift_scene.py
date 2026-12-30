"""Last Exit review rig. The hinge is station 1600 (world z=0).
Use make.py for the day and night sheets. For the tower sheet's additional
countdown row run this file with system Python and the argument tower-crops.
"""
import math
import os
from pathlib import Path
import sys

ART = Path(__file__).resolve().parents[2]
MODELS = ART.parent / "assets/models"
PLAYER_VIEW = PLAYER_EYE = (0,4.82,160)
PLAYER_LOOK = (0,9,0)
EYE_TARGET = (0,9,0)
EYE_YAW = 180
EYE_HEIGHT = 25.02
EYE_DISTANCE = 40/261
RAISED = os.environ.get("TA_LIFT_REVIEW") == "raised"
if RAISED:
    EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 110,26,1.64
    EYE_TARGET = (0,12,-14)
    PLAYER_VIEW = PLAYER_EYE = (0,4.82,30)
    PLAYER_LOOK = (0,14,-14)

DEADLINE = os.environ.get("TA_LIFT_REVIEW") == "deadline"
if DEADLINE:
    # Roof eye on the first reroute van. Its nose is 7.5 m from the hinge,
    # so the centre of its 5.1 m body is 4.95 m along the sloping roadway.
    a = math.radians(40)
    PLAYER_VIEW = PLAYER_EYE = (3.6,4.95*math.sin(a)+4.82*math.cos(a),
                                -4.95*math.cos(a)+4.82*math.sin(a))
    PLAYER_LOOK = (0,37,-45)
    EYE_TARGET = (0,25,-45)
    EYE_DISTANCE = (160+45)/261

_templates = {}


def asset(name, at=(0,0,0), yaw=0, pitch=0):
    import bpy
    import kit
    # Keep real placed nodes in the scene, with mesh data shared by instances.
    # This also lets the sheet cameras measure the transformed geometry.
    obj = bpy.data.objects.new(name+"_placement",None)
    bpy.context.collection.objects.link(obj)
    if name not in _templates:
        bpy.ops.import_scene.gltf(filepath=str(MODELS/(name+".glb")))
        nodes = list(bpy.context.selected_objects)
        for node in nodes:
            if node.parent is None:
                node.parent = obj
        _templates[name] = nodes
    else:
        originals = _templates[name]
        copies = {n:n.copy() for n in originals}
        for n,copy in copies.items():
            bpy.context.collection.objects.link(copy)
            copy.parent = copies.get(n.parent,obj)
    obj.location = kit.g(*at)
    obj.rotation_euler = (math.radians(pitch),0,math.radians(yaw))
    return obj


def build():
    import kit
    kit.no_collision("Assembly review only. Individual exported assets own their collision.")
    for side in (-1,1):
        asset("w1_lift_hinge",(6.6*side,0,0),yaw=180 if side<0 else 0)
    if RAISED:
        asset("w1_lift_leaf",pitch=45)
        import bpy
        bpy.context.view_layer.update()
        return
    asphalt = kit.mat("review_wet_asphalt","333943",.30,.09)
    paint = kit.mat("review_paint","D7CFC2",.55,.02,.12)
    water = kit.mat("review_harbour","172D38",.24,.35)
    # The road and water also set the world-space bounds for make.py's cameras.
    kit.box("water",(91,.20,261),(0,-20.10,37.5),water,0)
    for z in list(range(6,169,12))+[-51,-63,-75,-87]:
        kit.box("road",(13.2,.065,12),(0,-.0325,z),asphalt,0)
        asset("w1_span_3",(0,0,z))
        for x in (-1.8,1.8):
            kit.box("stripe",(.14,.005,3),(x,.003,z),paint,0)
        if z>0:
            for side in (-1,1):
                asset("w1_deck_edge",(6.6*side,0,z),yaw=180 if side<0 else 0)
        else:
            asset("w1_lift_span",(0,0,z))
    for side in (-1,1):
        asset("w1_lift_tower",(6.6*side,0,-45),yaw=180 if side<0 else 0)
    for x in (-3.6,0,3.6):
        asset("w1_lift_boom",(x,0,40))
    asset("w1_lift_leaf",pitch=40 if DEADLINE else 20)
    asset("w1_lift_gate",(0,0,-45))
    tilt = math.radians(40 if DEADLINE else 20)
    asset("van",(3.6,23*math.sin(tilt),-23*math.cos(tilt)),pitch=40 if DEADLINE else 20)
    if DEADLINE:
        asset("van",(3.6,4.95*math.sin(tilt),-4.95*math.cos(tilt)),pitch=40)
    for z in (18,132):
        asset("w1_lamp",(6.6,0,z))
    # A plain 3.2 m van sets the scale directly in front of the lane gates.
    kit.box("approach_van",(2.5,3.2,5.1),(-3.6,1.60,54),
            kit.mat("review_van","526274",.44,.40),.06)
    import bpy
    bpy.context.view_layer.update()


def review_context():
    if RAISED:
        return
    import bpy
    import kit
    # Context comes from the same game's exported harbour kit. Keep the
    # assembly views clean while the roof views see the water and working quay.
    before = set(bpy.context.scene.objects)
    asset("w1_ship",(-112,-20,-98),yaw=66)
    asset("w1_crane_sts",(-159,-6,-122),yaw=162)
    asset("w1_crane_far_up",(174,-6,-224),yaw=18)
    asset("w1_tank_farm",(113,-6,-70),yaw=-35)
    asset("w1_block_low",(85,-6,22),yaw=8)
    asset("w1_skyline_card",(20,-52,-970)).scale = (.68,.68,.43)
    kit.box("harbour_basin",(850,.18,940),(0,-20.19,-217),
            kit.mat("harbour_open_water","203544",.28,.32),0)
    kit.box("quay",(90,14,220),(119,-13,-56),kit.mat("quay_concrete","575961",.80),.06)
    for z in (24,60,96,132):
        asset("w1_pier_3",(0,0,z))
    context = set(bpy.context.scene.objects)-before

    def camera_context(scene,*_):
        for obj in context:
            obj.hide_render = scene.camera.data.type == "ORTHO"
    bpy.app.handlers.render_pre.append(camera_context)

    def flood(label, at, target, power, colour, spread):
        lamp = bpy.data.lights.new(label,"AREA")
        lamp.energy, lamp.color, lamp.size = power,colour,spread
        obj = bpy.data.objects.new(label,lamp)
        bpy.context.scene.collection.objects.link(obj)
        obj.location = kit.g(*at)
        obj.rotation_euler = (kit.g(*target)-obj.location).to_track_quat("-Z","Y").to_euler()
    for side in (-1,1):
        flood("apron worklight",(14*side,7,5),(6*side,2,-24),4300,(1,.58,.30),5)
        flood("headstock worklight",(10*side,34,-42),(9*side,16,-45),480,(1,.69,.43),3)
    flood("harbour sky",(-27,62,13),(0,5,-19),45000,(.43,.61,1),48)
    for z in (18,132):
        flood("sodium spill",(4.3,10.5,z),(1,0,z-3),2200,(1,.44,.17),2)


def countdown_frames(folder):
    import bpy
    sys.path.insert(0,str(ART/"blender"))
    import kit
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for side in (-1,1):
        asset("w1_lift_tower",(6.6*side,0,-45),yaw=180 if side<0 else 0)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 32
    scene.world = bpy.data.worlds.new("Harbour night")
    scene.world.use_nodes = True
    sky = scene.world.node_tree.nodes["Background"]
    sky.inputs["Color"].default_value = (.009,.014,.026,1)
    sky.inputs["Strength"].default_value = .70
    scene.view_settings.view_transform = "Standard"
    camera = bpy.data.objects.new("Roof eye",bpy.data.cameras.new("Roof eye"))
    scene.collection.objects.link(camera)
    scene.camera = camera
    camera.data.lens = 18
    camera.data.clip_end = 400
    camera.location = kit.g(0,4.82,160)
    camera.rotation_euler = (kit.g(0,20,-45)-camera.location).to_track_quat("-Z","Y").to_euler()
    scene.render.resolution_x, scene.render.resolution_y = 1920,1080
    scene.render.resolution_percentage = 100
    scene.render.use_border = scene.render.use_crop_to_border = True
    scene.render.border_min_x,scene.render.border_max_x = .445,.555
    scene.render.border_min_y,scene.render.border_max_y = .375,.625
    for distance,count in [(d,c) for d in (160,205) for c in (5,4,3,2,1)]:
        camera.location = kit.g(0,4.82,distance-45)
        camera.rotation_euler = (kit.g(0,20,-45)-camera.location).to_track_quat("-Z","Y").to_euler()
        for obj in bpy.context.scene.objects:
            label = obj.name.split(".")[0]
            if label.startswith(("light_count_","fx_count_")):
                obj.hide_render = int(label[-1]) < 5-count
        scene.render.filepath = str(folder/f"count-{distance}-{count}.png")
        bpy.ops.render.render(write_still=True)


def add_countdown_row():
    import subprocess
    import tempfile
    from PIL import Image, ImageDraw, ImageFont
    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)
        subprocess.run([os.environ.get("BLENDER","blender"),"-b","-t","8","--python-exit-code","1",
                        "-P",__file__,"--","countdown",tmp],check=True,stdout=subprocess.DEVNULL)
        dest = ART/"review/final/w1_lift_tower.jpg"
        sheet = Image.open(dest).convert("RGB")
        w,h = sheet.size
        thumb = Image.open(folder/"count-205-5.png")
        # Enlarge only the captured crop. The position, projection and frustum
        # of the 1920 px screenshot stay identical across all five states.
        scale = min(2,(w//5-16)/thumb.width)
        size = tuple(round(v*scale) for v in thumb.size)
        canvas = Image.new("RGB",(w,h+2*(size[1]+92)),"#121920")
        canvas.paste(sheet,(0,0))
        draw = ImageDraw.Draw(canvas)
        for j,distance in enumerate((205,160)):
            row = h+j*(size[1]+92)
            label = f"Night countdown  /  {distance-45} m before hinge  /  {distance} m to towers  /  90° horizontal FOV  /  centre crops"
            draw.text((18,row+10),label,fill="#EFF1EF",font=ImageFont.load_default(size=23))
            for count in (5,4,3,2,1):
                x = (5-count)*w//5+(w//5-size[0])//2
                frame = Image.open(folder/f"count-{distance}-{count}.png").convert("RGB")
                canvas.paste(frame.resize(size,Image.Resampling.LANCZOS),(x,row+48))
                draw.text((x,row+53+size[1]),str(count)+" lit on each tower",fill="#E2DFDC",
                          font=ImageFont.load_default(size=18))
        canvas.save(dest,quality=92)


def measure_sightlines():
    """Measure foreground occlusion at the sign and along the rail centre lines."""
    import bpy
    sys.path.insert(0,str(ART/"blender"))
    import kit
    bpy.ops.wm.read_factory_settings(use_empty=True)
    leaf = asset("w1_lift_leaf")
    vans = [(d,asset("van")) for d in (4.95,23)]
    for side in (-1,1):
        yaw = 180 if side<0 else 0
        asset("w1_lift_hinge",(side*6.6,0,0),yaw=yaw)
        asset("w1_lift_tower",(side*6.6,0,-45),yaw=yaw)
    scene = bpy.context.scene
    for obj in scene.objects:
        if obj.name.startswith(("fx_","beam_")):
            obj.hide_viewport = True
    for angle in (0,10,20,30,40):
        a = math.radians(angle)
        leaf.rotation_euler.x = a
        for distance,obj in vans:
            obj.rotation_euler.x = a
            obj.location = kit.g(3.6,distance*math.sin(a),-distance*math.cos(a))
        bpy.context.view_layer.update()
        deps = bpy.context.evaluated_depsgraph_get()
        foot = kit.g(3.6,4.95*math.sin(a)+4.82*math.cos(a),
                     -4.95*math.cos(a)+4.82*math.sin(a))
        for label,eye in (("160m",kit.g(0,4.82,160)),("40m",kit.g(0,4.82,40)),("foot",foot)):
            def clear(x,y,z=-44.48):
                ray = kit.g(x,y,z)-eye
                return not scene.ray_cast(deps,eye,ray.normalized(),distance=ray.length-.01)[0]
            board = sum(clear(x,y) for x in (-7.8,-3.9,0,3.9,7.8)
                        for y in (36.1,37.05,38,38.95,39.9))
            rails = [[y+.5 for y in range(41) if clear(x,y+.5)] for x in (-8,8)]
            arrows = [clear(side*7.33,40.95,-43.03) for side in (-1,1)]
            print(f"{angle}° / {label} / board {board}/25 / rails {[len(r) for r in rails]}/41 / upper arrows {arrows}")
            if angle == 40 and label == "foot":
                assert board >= 20 and all(rails) and all(arrows), "Deadline sightline obstructed"


def scene_detail_row(path):
    """Append labelled centre crops of the two existing perspective renders."""
    from PIL import Image, ImageDraw, ImageFont
    sheet = Image.open(path).convert("RGB")
    w,h = sheet.size
    s = round((h-90)/3.33)
    top = round(s*1.33)
    ref = Image.open(ART/"inputs/w1-lift-bridge.png")
    ex = round(ref.width*top/ref.height)+12
    px = ex+2*s+12
    pw = round(2*s*top/round(s*1.125))
    deadline = "deadline" in path.stem
    labels = (["160 m before hinge  /  40° leaf","On the first van at the hinge  /  40° leaf"]
              if deadline else ["40 m before hinge  /  20° leaf","160 m before hinge  /  20° leaf"])
    canvas = Image.new("RGB",(w,h+round(1.28*s)+78),"#10151D")
    canvas.paste(sheet)
    draw = ImageDraw.Draw(canvas)
    for i,(x,width,label) in enumerate(((ex,2*s,labels[0]),(px,pw,labels[1]))):
        # Include enough sky to retain the crossbeam on the 40 m approach.
        frac = .42 if i==0 and not deadline else .32
        cx,cy = x+width/2,30+top*(.405 if i==0 and not deadline else .50)
        half_w,half_h = width*frac/2,top*(.76 if i==0 and not deadline else .37)/2
        crop = sheet.crop((round(cx-half_w),round(cy-half_h),round(cx+half_w),round(cy+half_h)))
        crop.thumbnail((w//2-52,round(1.28*s)),Image.Resampling.LANCZOS)
        scale = min((w//2-52)/crop.width,1.28*s/crop.height)
        crop = crop.resize((round(crop.width*scale),round(crop.height*scale)),Image.Resampling.LANCZOS)
        dx = w*i//2+(w//2-crop.width)//2
        canvas.paste(crop,(dx,h+55))
        draw.text((dx,h+10),label+"  /  centre crop",fill="#E3E6E8",
                  font=ImageFont.load_default(size=25))
    canvas.save(path,quality=92)


if __name__ == "__main__":
    if sys.argv[-1] == "tower-crops":
        add_countdown_row()
    elif sys.argv[-1] == "sightlines":
        measure_sightlines()
    elif "scene-crops" in sys.argv:
        scene_detail_row(Path(sys.argv[-1]))
    elif "countdown" in sys.argv:
        countdown_frames(Path(sys.argv[-1]))
