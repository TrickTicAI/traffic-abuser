"""Maintenance closure on a three-lane port viaduct, dressed in actual prop meshes.

The van is at z=40, the trailer at z=0. The left lane is closed. The second
approach, at the right-side gore, uses the independent red warning beacon.
"""
from pathlib import Path
import math
import sys

if __name__ == "__main__":
    sys.path.insert(0,str(Path(__file__).resolve().parents[1]))

import bpy
from mathutils import Vector
import kit
import w1_props as props


PLAYER_VIEW = (0, 4.82, 40)
PLAYER_EYE = PLAYER_VIEW
PLAYER_LOOK = (0, 1.75, 0)
EYE_YAW = 148
EYE_HEIGHT = 6.6
EYE_DISTANCE = .25
EYE_TARGET = (0, 1.0, 1.5)


def road():
    asphalt = kit.mat("review_asphalt", "343944", .30, .11)
    kit.box("wet_deck",(13.2,.28,108),(0,-.14,-4),asphalt,0)
    paint = kit.mat("review_ivory","BBBBAD",.46,0,.13)
    edge = kit.mat("review_edge","C38B28",.54,0,.10)
    for x in (-5.40,5.40):
        kit.box("shoulder_stripe",(.12,.012,108),(x,.003,-4),edge,0)
    for z in range(-52,49,12):
        for x in (-1.8,1.8):
            kit.box("lane_line",(.13,.010,3.3),(x,.005,z),paint,0)
    for j in range(6):
        kit.box("gore_rake",(.16,.006,.50+.17*j),(4.96-j*.05,.011,9-j*1.6),
                paint,0,rot=(0,-.68,0))
    van = kit.mat("review_van","616F7E",.42,.22)
    kit.box("van_scale_box",(2.5,3.2,5.1),(0,1.6,40),van,.045)


def build():
    # Reuse the model meshes, including their moving nodes. Only model GLBs
    # carry gameplay hulls. Instance the finished hierarchy for repeat tiles.
    sources = {}

    def place(name,x,z,yaw=0):
        if name not in sources:
            if name == "block_beacon":
                props.block(True)
            else:
                getattr(props,name)()
            root = kit.finish(name)
            if name == "arrow_board":
                for obj in root.children_recursive:
                    if obj.name.startswith(("light_arrow_left","light_bar")):
                        obj.hide_render = True
            group = bpy.data.collections.new("source_"+name)
            for obj in [root,*root.children_recursive]:
                for collection in list(obj.users_collection):
                    collection.objects.unlink(obj)
                group.objects.link(obj)
            sources[name] = group
            kit.moving_parts.clear()
            for key in ("shapes","tops"):
                kit.hull[key].clear()
        obj = bpy.data.objects.new(name+"_placed",None)
        bpy.context.scene.collection.objects.link(obj)
        obj.instance_type = "COLLECTION"
        obj.instance_collection = sources[name]
        obj.location = kit.g(x,0,z)
        obj.rotation_euler.z = math.radians(yaw)

    # Shoulder to lane line, then the cones continue the line past the closure.
    place("cone_taper",-5.40,25)
    for z in (-5,-17,-29,-41):
        place("cone_row",-1.8,z)
    place("arrow_board",-3.65,0)
    place("block_beacon",-3.38,-9)
    place("block", -3.38,-15)
    for z in (12,6,0,-6,-12):
        place("barrel",-5.0,z)
    place("cone",-2.85,12.5)
    place("crash_cushion",4.64,-.8)
    place("beacon_post",4.62,-2)
    for z in (9,14,19):
        place("delineator",5.22,z)
    place("bollard",3.83,-5)
    place("guard_hoop",4.95,-7,65)
    for z in (18,6,-6,-18,-30,-42):
        place("water_barrier",-6.34,z,180)
        place("railing",6.44,z)
    # Instance objects are intentionally unlinked from the active scene when
    # measuring each source. The bounds of the road anchor the group views.
    road()
    kit.no_collision("Review-only placement scene. Individual prop hulls are exported separately.")
    bpy.context.view_layer.update()


def range_crops(destination, exported):
    """Render central 320 x 180 native pixels of a 1920 x 1080, 90° roof view.

    Blender -b -P w1_props_scene.py -- --range-crops <directory> [--from-glbs].
    +z is the approach. Use the closed lane's real three states at 120 m.
    """
    destination.mkdir(parents=True,exist_ok=True)
    names = ("cone","cone_row","cone_taper","delineator","barrel","bollard","guard_hoop",
             "block","block_beacon","water_barrier","crash_cushion","arrow_board","beacon_post","railing")
    for name in names:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        kit.parts.clear()
        kit._mats.clear()
        kit.moving_parts.clear()
        for key in ("shapes","tops"):
            kit.hull[key].clear()
        if exported:
            assets = Path(__file__).resolve().parents[3]/"assets"/"models"
            bpy.ops.import_scene.gltf(filepath=str(assets/("w1_"+name+".glb")))
        else:
            if name == "block_beacon":
                props.block(True)
            else:
                getattr(props,name)()
            kit.finish("w1_"+name)
        scene = bpy.context.scene
        world = bpy.data.worlds.new("Port night")
        world.color = (.012,.016,.03)
        world.use_nodes = True
        sky = world.node_tree.nodes["Background"]
        sky.inputs["Color"].default_value = (.012,.016,.030,1)
        # The group scene composites its transparent sky on #05060A.
        path = world.node_tree.nodes.new("ShaderNodeLightPath")
        switch = world.node_tree.nodes.new("ShaderNodeMixRGB")
        switch.inputs[1].default_value = (.012,.016,.030,1)
        switch.inputs[2].default_value = (.002,.0025,.005,1)
        world.node_tree.links.new(path.outputs["Is Camera Ray"],switch.inputs[0])
        world.node_tree.links.new(switch.outputs[0],sky.inputs["Color"])
        scene.world = world
        scene.render.engine = "CYCLES"
        scene.cycles.samples = 48
        scene.cycles.use_denoising = False
        scene.view_settings.view_transform = "Standard"
        scene.view_settings.look = "Medium High Contrast"
        scene.render.resolution_x,scene.render.resolution_y = 1920,1080
        scene.render.resolution_percentage = 100
        scene.render.use_border = scene.render.use_crop_to_border = True
        scene.render.border_min_x = scene.render.border_min_y = 5/12
        scene.render.border_max_x = scene.render.border_max_y = 7/12
        # Same night studio illumination as the group sheet, with a separate
        # asphalt road below each piece so silhouettes keep their contact cue.
        road_mat = kit.mat("range_asphalt","343944",.30,.11)
        kit.box("deck",(140,.20,210),(0,-.10,30),road_mat,0)
        for x in (-5.4,5.4):
            kit.box("edge_line",(.12,.005,205),(x,.0025,30),kit.mat("range_edge","BD934B",.54,0,.10),0)
        for label,xyz,power in (("key",(-2,3,4),380),("fill",(3,1,2),180),
                                ("rim",(1,-3,3),260),("back",(2,-3,1.5),160)):
            lamp = bpy.data.lights.new(label,"AREA")
            lamp.energy = power*6**2*.25*.05
            lamp.size = 7.2
            obj = bpy.data.objects.new(label,lamp)
            scene.collection.objects.link(obj)
            obj.location = Vector(xyz)*6
            obj.rotation_euler = (-obj.location).to_track_quat("-Z","Y").to_euler()
        camera = bpy.data.objects.new("Roof",bpy.data.cameras.new("Roof"))
        scene.collection.objects.link(camera)
        camera.data.clip_end = 400
        camera.data.sensor_fit = "HORIZONTAL"
        camera.data.sensor_width = 36
        camera.data.lens = 18
        scene.camera = camera
        modes = ["left","right","bar"] if name=="arrow_board" else [None]
        for distance in ((40,120) if name in ("arrow_board","beacon_post") else (40,)):
            camera.location = kit.g(-6.6 if name in ("delineator","railing","water_barrier") else 0,4.82,distance)
            target = kit.g(0,3.6 if name=="arrow_board" else 2.79 if name=="beacon_post" else .60,0)
            camera.rotation_euler = (target-camera.location).to_track_quat("-Z","Y").to_euler()
            for mode in modes:
                if mode:
                    for state,node in (("left","light_arrow_left"),("right","light_arrow_right"),("bar","light_bar")):
                        bpy.data.objects[node].hide_render = state != mode
                label = f"{name}-{distance}" + ("-"+mode if mode else "")
                scene.render.filepath = str(destination/(label+".png"))
                bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    arguments = sys.argv[sys.argv.index("--")+1:]
    if arguments[0] != "--range-crops":
        raise SystemExit("Expected --range-crops <destination> [--from-glbs]")
    range_crops(Path(arguments[1]).resolve(),"--from-glbs" in arguments)
