"""Render the Rockfall approach from a trailer in lane 1 at 20, 60 and 120 m.

Run under system Python after exporting the net, with BLENDER set as for make.py:
    python3 art/blender/scenes/w2_rock_net_road_scene.py path/to/sheet.jpg
All panels use the same 90 degree horizontal field of view and unit-scale GLB.
"""
import math
import os
from pathlib import Path
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ART = HERE.parents[1]
ASSETS = ART.parent / "assets/models"
STATIONS = (20, 60, 120)


def dawn(scene):
    import bpy
    import kit

    world = bpy.data.worlds.new("Dry Run dawn")
    scene.world = world
    world.use_nodes = True
    nodes, links = world.node_tree.nodes, world.node_tree.links
    # Map the sky plate from the world horizon to the zenith, keeping the
    # distant mesas on the horizon as the roof camera tilts up at the rim.
    coords = nodes.new("ShaderNodeTexCoord")
    xyz = nodes.new("ShaderNodeSeparateXYZ")
    links.new(coords.outputs["Generated"], xyz.inputs[0])
    def math_node(operation, value, second=None):
        node = nodes.new("ShaderNodeMath")
        node.operation = operation
        links.new(value, node.inputs[0])
        if isinstance(second, (float,int)):
            node.inputs[1].default_value = second
        elif second is not None:
            links.new(second, node.inputs[1])
        return node.outputs[0]
    yaw = math_node("ARCTAN2", xyz.outputs["Y"], xyz.outputs["X"])
    u = math_node("ADD", math_node("MULTIPLY", yaw, .49), -.20)
    pitch = math_node("ARCSINE", xyz.outputs["Z"])
    v = math_node("ADD", math_node("MULTIPLY", pitch, .82), .060)
    uv = nodes.new("ShaderNodeCombineXYZ")
    links.new(u, uv.inputs[0])
    links.new(v, uv.inputs[1])
    env = nodes.new("ShaderNodeTexImage")
    env.image = bpy.data.images.load(str(ART / "inputs/w2-sky-b.png"))
    env.extension = "EXTEND"
    links.new(uv.outputs[0], env.inputs["Vector"])
    mix = nodes.new("ShaderNodeMixRGB")
    mix.inputs[1].default_value = (.48, .43, .60, 1)
    links.new(nodes.new("ShaderNodeLightPath").outputs["Is Camera Ray"], mix.inputs[0])
    links.new(env.outputs["Color"], mix.inputs[2])
    links.new(mix.outputs[0], nodes["Background"].inputs["Color"])
    sun = bpy.data.lights.new("dawn sun", "SUN")
    sun.energy, sun.color, sun.angle = 3.2, (1, .71, .45), math.radians(2)
    obj = bpy.data.objects.new("dawn sun", sun)
    scene.collection.objects.link(obj)
    obj.rotation_euler = kit.g(-.48,-.24,.82).to_track_quat("-Z","Y").to_euler()


def render_views(directory):
    import bpy
    sys.path[:0] = [str(HERE.parent), str(HERE)]
    import kit
    import w2_rock as rock
    from w2_rock_scene import Models, pavement

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 12
    scene.cycles.use_denoising = True
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720
    scene.render.resolution_percentage = 100
    dawn(scene)

    canyon = Models()
    # Sink a 36 m sandstone wall by 4 m to put its top bed at y=32.
    # The lower bank toward the approaching trailer exposes the overhang.
    for i in range(-8, 8):
        elevation = {-1:-7, 1:-11, 2:-15, 3:-22}.get(i, -4)
        wall = "wall_low" if i > 3 else ("wall_b" if i%2 else "wall_a")
        canyon.place(wall, (8.3,elevation,24*i))
        canyon.place("wall_low", (-26-abs(i),-3,24*i), yaw=180)
    canyon.place("spire", (-44,-5,-100), yaw=38)
    canyon.place("spire", (-31,-11,-134), yaw=-20)
    kit.box("rock_shelf", (3,.65,4.8), (15.1,31.675,0), rock.mat("rock_red"), .10)
    pavement(0,190,-330,3)
    asphalt = bpy.data.materials["review_pavement"]
    nodes, links = asphalt.node_tree.nodes, asphalt.node_tree.links
    road_texture = nodes.new("ShaderNodeTexImage")
    road_texture.image = bpy.data.images.load(str(ART / "inputs/w2-tex-road.png"))
    tile = nodes.new("ShaderNodeVectorMath")
    tile.operation = "SCALE"
    tile.inputs["Scale"].default_value = .17
    links.new(nodes.new("ShaderNodeNewGeometry").outputs["Position"], tile.inputs[0])
    links.new(tile.outputs[0], road_texture.inputs["Vector"])
    links.new(road_texture.outputs["Color"], nodes["Principled BSDF"].inputs["Base Color"])
    kit.box("canyon_floor", (300,.3,600), (0,-.36,-60), rock.mat("sand"), .02)

    def load_glb(name, at):
        bpy.ops.import_scene.gltf(filepath=str(ASSETS / (name+".glb")))
        root = next(o for o in bpy.context.selected_objects if o.parent is None)
        root.location = kit.g(*at)
        return root

    net = load_glb("w2_rock_net", (13.6,32,0))
    # glTF carries the RGBA falloff. Match DressKit's additive halo shader
    # (COLOR.rgb * COLOR.a * HALO_ENERGY) for this road-distance review.
    glow = next(o for o in net.children if o.name == "fx_glow")
    material = glow.data.materials[0]
    nodes, links = material.node_tree.nodes, material.node_tree.links
    colour = nodes.new("ShaderNodeVertexColor")
    colour.layer_name = glow.data.color_attributes.active_color.name
    energy = nodes.new("ShaderNodeMath")
    energy.operation = "MULTIPLY"
    energy.inputs[1].default_value = .5
    links.new(colour.outputs["Alpha"], energy.inputs[0])
    emission = nodes.new("ShaderNodeEmission")
    links.new(colour.outputs["Color"], emission.inputs["Color"])
    links.new(energy.outputs[0], emission.inputs["Strength"])
    add = nodes.new("ShaderNodeAddShader")
    links.new(emission.outputs[0], add.inputs[0])
    links.new(nodes.new("ShaderNodeBsdfTransparent").outputs[0], add.inputs[1])
    links.new(add.outputs[0], nodes["Material Output"].inputs["Surface"])
    load_glb("van", (3.6,0,-41))
    trailer = load_glb("double", (0,0,0))
    camera = bpy.data.objects.new("trailer eye", bpy.data.cameras.new("road camera"))
    scene.collection.objects.link(camera)
    scene.camera = camera
    camera.data.lens, camera.data.sensor_width, camera.data.clip_end = 18, 36, 500
    for distance in STATIONS:
        # Stand on the front trailer, looking up from a point 4.8 m above asphalt.
        trailer.location = kit.g(-3.6,0,distance+4.8)
        camera.location = kit.g(-2.90,4.8,distance)
        # The runner glances up as the machine rises above the road.
        aim = kit.g(4,17.5,0)
        camera.rotation_euler = (aim-camera.location).to_track_quat("-Z","Y").to_euler()
        scene.render.filepath = str(directory / f"{distance}.png")
        bpy.ops.render.render(write_still=True)


def sheet(destination):
    from PIL import Image, ImageDraw, ImageFont
    with tempfile.TemporaryDirectory() as tmp:
        frames = Path(tmp)
        subprocess.run([os.environ.get("BLENDER", "blender"), "-b", "-t", "8",
                        "--python-exit-code", "1", "-P", __file__, "--", tmp], check=True)
        result = Image.new("RGB", (1280, len(STATIONS)*(720+42)), "#282c32")
        font = ImageFont.load_default(size=20)
        draw = ImageDraw.Draw(result)
        for row, distance in enumerate(STATIONS):
            y = row*(720+42)
            draw.text((18,y+8), f"{distance} m before release", font=font, fill="#fbf4e8")
            draw.text((1258,y+8), "Trailer roof   /   eye 4.8 m   /   90° horizontal",
                      anchor="ra", font=font, fill="#ddd4c5")
            with Image.open(frames / f"{distance}.png") as frame:
                result.paste(frame, (0,y+42))
        result.save(destination, quality=94, subsampling=0)


if __name__ == "__main__":
    if "--" in sys.argv:
        render_views(Path(sys.argv[-1]))
    else:
        sheet(Path(sys.argv[1]))
