"""A 120 m approach from the roof of a van on a three-lane freeway."""

import kit
import w1_marks as marks

# 1.62 m above the roof, toward the rear of the van.
PLAYER_EYE = (0, 4.82, 50.8)
PLAYER_LOOK = (0, 0.05, 24)
EYE_YAW = -168
EYE_HEIGHT = 11
EYE_DISTANCE = 0.34
EYE_TARGET = (0, 0, -22)


def road():
    # Median sRGB sample of tex-asphalt.png. Local aggregate only perturbs the
    # studio reflection; the scene and release assets carry no asphalt image.
    bitumen = kit.mat("wet_asphalt", "272726", rough=0.38)
    nodes = bitumen.node_tree.nodes
    links = bitumen.node_tree.links
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 24
    coords = nodes.new("ShaderNodeTexCoord")
    links.new(coords.outputs["Object"], noise.inputs["Vector"])
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.16
    bump.inputs["Distance"].default_value = 0.004
    links.new(noise.outputs["Fac"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], nodes["Principled BSDF"].inputs["Normal"])
    kit.box("asphalt", (13.2, 0.18, 120), (0, -0.09, 0), bitumen, 0)
    paint = kit.mat("game_white_lines", "D7D7CB", rough=0.55)
    for x in (-5.4, 5.4):
        kit.box("edge_line", (0.16, 0.002, 120), (x, 0.011, 0), paint, 0)
    for z in range(-54, 60, 12):
        for x in (-1.8, 1.8):
            kit.box("lane_dash", (0.16, 0.002, 4), (x, 0.011, z), paint, 0)


def place(draw, x, z, *args):
    first = len(kit.parts)
    draw(*args)
    for obj in kit.parts[first:]:
        obj.location += kit.g(x, 0, z)


def build():
    kit.no_collision("placement study")
    road()
    for z in range(-54, 60, 12):
        for side in (-1, 1):
            place(marks.edge, side*5.66, z)
            place(marks.studs, side*2.05, z)
    place(marks.arrow, 0, 34, "ahead")
    for side in (-1, 1):
        place(marks.arrow, side*3.6, 29, "turn", side)
        place(marks.arrow, side*3.6, 17, "merge", -side)
    place(marks.gore, 3.6, -12)
    for z in (4, -8, -20, -32):
        place(marks.hatch, -3.6, z)
        place(marks.chevrons, 0, z)
    place(marks.closed_lane, -3.6, -41)
    for x in (-3.6, 0, 3.6):
        place(marks.bars, x, -50)
        place(marks.stop, x, -58)

    van = kit.mat("van_scale_box", "4C5862")
    kit.box("van", (2.5, 3.2, 5.1), (0, 1.6, 49), van, 0.05)
