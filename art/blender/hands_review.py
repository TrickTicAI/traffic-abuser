"""Export the untouched skin and actions, then photograph the hands from the eye."""
import json
import math
from pathlib import Path
import bpy
from mathutils import Matrix, Vector


def export_glb(model, path):
    """The skin and every action as one GLB, the actions as named animations."""
    rig = model.skeleton
    # NLA track names survive as the glTF animation names. Muting tracks
    # prevents the overlapping strips from contributing to another action.
    data = rig.animation_data
    for name, action in model.actions.items():
        track = data.nla_tracks.new()
        track.name = name
        track.strips.new(name,0,action)
        track.mute = True
    bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB",export_yup=True,
                              export_animation_mode="NLA_TRACKS",export_apply=False,
                              export_anim_slide_to_zero=True,export_optimize_animation_size=True)
    for track in list(data.nla_tracks):
        data.nla_tracks.remove(track)


def render_animated(model, args):
    rig, scene = model.skeleton, bpy.context.scene
    mesh = rig.children[0].data
    scene.frame_start = 0
    scene.frame_end = max(model.CLIPS.values())
    (args.frames/"animations.json").write_text(json.dumps(model.CLIPS))
    (args.frames/"loops.json").write_text(json.dumps(model.LOOPS))
    coords = [v.co for v in mesh.vertices]
    dims = [round(max(v[i] for v in coords)-min(v[i] for v in coords),3) for i in (0,2,1)]
    (args.frames/"dimensions.json").write_text(json.dumps(dims))
    tris = sum(len(p.vertices)-2 for p in mesh.polygons)
    assert tris <= 14000, tris
    (args.frames/"triangles").write_text(str(tris))
    if args.glb:
        export_glb(model, args.glb)
    if args.skip_sheet:
        return
    scene.render.engine = "CYCLES"
    scene.render.use_persistent_data = True
    scene.cycles.samples = 4 if args.size <= 320 else 9
    scene.cycles.use_denoising = True
    scene.render.film_transparent = True
    scene.world = bpy.data.worlds.new("Softbox surround")
    scene.world.color = (.43,.44,.46)
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.exposure = -.30
    for label,xyz,power,size in [("Window",(-.65,-.1,.65),12,.65),("Bounce",(.7,-.4,.15),6,.55),
                                ("Rim",(.1,.9,.2),12,.4),("Under",(0,.25,-1.3),10,.6)]:
        light = bpy.data.lights.new(label,"AREA")
        light.energy, light.shape, light.size = power,"DISK",size
        obj = bpy.data.objects.new(label,light)
        scene.collection.objects.link(obj)
        obj.location = xyz
        obj.rotation_euler = (Vector((0,.3,-.3))-obj.location).to_track_quat("-Z","Y").to_euler()
    cam = bpy.data.objects.new("PlayerEye",bpy.data.cameras.new("Eye"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.clip_start, cam.data.clip_end = .05, 10
    def frame(label):
        scene.render.filepath = str(args.frames / (label+".png"))
        bpy.ops.render.render(write_still=True)
    rig.animation_data.action = None
    for bone in rig.pose.bones:
        bone.matrix_basis = Matrix.Identity(4)
    scene.render.resolution_percentage = 100
    scene.render.resolution_x = scene.render.resolution_y = args.size
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = .46
    for glove in model.gloves:
        other = rig.pose.bones["arm_l" if glove.side == "r" else "arm_r"]
        other.location = other.bone.matrix_local.to_quaternion().inverted() @ Vector((glove.sign*-4,0,0))
        center = glove.point((0,-34,0))
        for label, direction in [("back",(0,-.18,1)),("palm",(0,-.12,-1)),
                                 ("radial",(-1,-.12,.3)),("ulnar",(1,-.12,.3))]:
            out = glove.direction(direction).normalized()
            right = glove.direction((0,1,0)).cross(out).normalized()
            up = out.cross(right)
            cam.matrix_world = Matrix.Translation(center+out*.8) @ Matrix((right,up,out)).transposed().to_4x4()
            frame(f"{label}-{glove.side}")
        other.matrix_basis = Matrix.Identity(4)
    cam.data.type = "PERSP"
    cam.data.sensor_fit = "VERTICAL"
    cam.location = (0,0,0)
    cam.rotation_euler = (math.pi/2,0,0)
    scene.render.resolution_x = args.size
    scene.render.resolution_y = round(args.size*9/16)
    # Review-only prop, loaded after export. The case handle is 22.3 cm
    # above its origin. Keep its control face toward the eye.
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(Path(__file__).resolve().parents[2]/"assets/models/kill_switch.glb"))
    case_nodes = set(bpy.data.objects)-before
    case = next(o for o in case_nodes if o.parent not in case_nodes)
    case_base = None
    for obj in case_nodes:
        obj.hide_render = True
    for clip, length in model.CLIPS.items():
        rig.animation_data.action = model.actions[clip]
        holding = clip == "kill_switch_hold"
        if holding:
            for obj in case_nodes:
                obj.hide_render = False
            scene.frame_set(0)
            grip = rig.pose.bones["attach_r"].matrix
            # Matrix in armature space; the case is a separate prop for the game.
            facing = Matrix.Rotation(math.radians(12),4,"Y") @ Matrix.Rotation(math.radians(-10),4,"X") @ Matrix.Rotation(math.pi,4,"Z")
            world = Matrix.Translation(grip.translation) @ facing @ Matrix.Translation((.044,0,-.223))
            case_base = grip.inverted() @ world
        for fov in (70,90,110):
            tangent = math.tan(math.radians(fov/2))
            cam.data.lens = cam.data.sensor_height/(2*tangent)
            # A camera-local vertical mount offset keeps the road silhouette free.
            rig.location.z = -.20*(tangent-1)
            for i in range(6):
                sample = i*length/(6 if clip in model.LOOPS else 5)
                scene.frame_set(int(sample),subframe=sample%1)
                if holding:
                    case.matrix_world = rig.matrix_world @ rig.pose.bones["attach_r"].matrix @ case_base
                frame(f"{clip}-{fov}-{i}")
        rig.location.z = 0
        bpy.context.view_layer.update()
        if holding:
            scene.frame_set(0)
            grip = rig.pose.bones["attach_r"].matrix
            case.matrix_world = rig.matrix_world @ grip @ case_base
            cam.data.type = "ORTHO"
            cam.data.ortho_scale = .30
            target = grip.translation + Vector((0,0,-.012))
            cam.location = target + Vector((-.46,.17,.17))
            cam.rotation_euler = (target-cam.location).to_track_quat("-Z","Y").to_euler()
            frame("case-grip")
