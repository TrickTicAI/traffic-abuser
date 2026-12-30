"""Flatbed cargo. Each 1.30 m cube comes off the deck as a separate body.

R1 boarded all six faces, wrapped the corners in pressed steel and fitted
the waist and over-the-lid bands from ref-flatbed.
R2 replaced the flat planks with a continuous grooved pine panel, eased
the colour at its edges and added knots, bright rivets and ratchet drums.
R3 lapped the return plates under the adjacent corners to remove the black
seams, varied split lengths and slimmed the frame bevels.
R4 put woven edges on the load strap and separated the folds at the corner
returns. The straps travel with the crates so nothing hangs over an empty deck.
R5 the loaded night view showed the step fading into the cargo. Gave the
webbing a little reflected orange to keep the lip and top band readable.
"""
import math
from random import Random

from mathutils import Matrix

import kit
from props import mesh
from kit import box, cyl, mat, prism

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -36, 1.37, 2.02
# Looking along the row from the next crate roof.
PLAYER_EYE, PLAYER_LOOK = (.34, 2.27, 1.55), (0, .14, 0)
HALF = .65


def panel(index, timber):
    # One folded surface per face. Narrow valleys cast the seams. Colour
    # and the tapered split marks are vertex data, shared by all 13 crates.
    verts, faces, colours = [(-.6125, -.53, .59), (-.6125, .53, .59)], [], [.6, .6]
    rng = Random(44+index)
    for i in range(7):
        x = (i-3)*.175
        tone = (.95, 1, .9, .95, 1, .92, .98)[(i+index*3) % 7]
        for u, z, value in ((-.0875, .603, .46), (-.082, .619, 1), (.082, .619, .96)):
            n = len(verts)
            for sign in (-1, 1):
                verts.append((x+u, sign*.53, z))
                colours.append(tone * value * (1 if sign > 0 else .9))
            faces.append((n-2, n, n+1, n-1))
    m = len(verts)
    verts += [(.6125, -.53, .603), (.6125, .53, .603), (.6125, -.53, .59), (.6125, .53, .59)]
    faces.append((m-2, m, m+1, m-1))
    colours += [.4, .46, .6, .6]
    n = len(verts)
    faces += [(n-4, n-2, n-1, n-3), tuple(reversed(range(0, n, 2))),
              tuple(range(1, n, 2)), (0, 1, n-1, n-2)]
    for i in range(7):
        for sign in (-1, 1):
            x = (i-3)*.175 + rng.uniform(-.049, .049)
            y = sign*rng.uniform(.14, .365)
            width, length = rng.uniform(.003, .007), rng.uniform(.055, .13)
            knot = rng.random() < .25
            if knot:
                width *= 2.6
                length *= .49
            n = len(verts)
            for u, v in ((-width, 0), (.003, -length), (width, .01), (0, length*.8)):
                verts.append((x+u, y+v, .62))
            colours.extend((.59 if knot else .78, .96, .72, .94))
            faces.append((n, n+1, n+2, n+3))
    obj = mesh("pine_boards", verts, faces, timber)
    tint = obj.data.color_attributes.new(name="pine", type="BYTE_COLOR", domain="POINT")
    for entry, shade in zip(tint.data, colours):
        entry.color_srgb = (shade, .806*shade, .56*shade, 1)


def face(index, timber, batten, metal):
    """Build one face pointing aft, then turn the complete assembly into place."""
    start = len(kit.parts)
    panel(index, timber)
    for v in (-1, 1):
        edge = [(.588, .511), (.624, .511), (.63, .52), (.63, .613), (.621, .622), (.588, .622)]
        prism("frame", [(z, v*y) for z, y in edge], 1.246, (0, 0, 0), batten, bevel=0)
        for u in (-1, 1):
            end = .476 if index % 2 else .485
            clip = [(u*x, v*y) for x, y in ((.423, .632), (.423, .54), (.48, .514),
                                            (.52, end), (.632, end), (.632, .632))]
            prism("cap", clip, .042, (0, 0, .618), metal, axis="z", bevel=0)
            cyl("rivet", .031, .012, (u*.565, v*.561, .644), metal, "z", 6, 0,
                smooth=False, radius2=.021)

    if index < 4:
        rotation = Matrix.Rotation(index*math.pi/2, 4, "Z")
    else:
        rotation = Matrix.Rotation((1 if index == 4 else -1)*math.pi/2, 4, "X")
    for obj in kit.parts[start:]:
        obj.location = rotation @ obj.location
        obj.rotation_euler = (rotation @ obj.rotation_euler.to_matrix().to_4x4()).to_euler()


def crate():
    timber = mat("crate_timber", "E2B075", .84)
    tree = timber.node_tree
    colour = tree.nodes.new("ShaderNodeVertexColor")
    colour.layer_name = "pine"
    tree.links.new(colour.outputs["Color"], tree.nodes["Principled BSDF"].inputs["Base Color"])
    batten = mat("crate_batten", "D5A571", .72)
    groove = mat("crate_groove", "5D4028", .79)
    metal = mat("crate_steel", "A09DA0", .39, .55)
    strap = mat("crate_strap", "F3750D", .58, emit=.105)
    box("joints", (1.2, 1.2, 1.2), (0, 0, 0), groove, 0)
    for i in range(6):
        face(i, timber, batten, metal)
    box("waist", (1.258, .105, 1.258), (0, .022, 0), strap, .011)
    box("sling", (1.284, 1.284, .138), (0, 0, 0), strap, .013)
    for s in (-1, 1):
        for z in (-.052, .052):
            box("selvedge", (1.265, .006, .009), (0, s*.643, z), strap, 0)
            box("selvedge", (.006, 1.265, .009), (s*.643, 0, z), strap, 0)
        for x in (-.554, .554):
            cyl("eyelet", .019, .013, (x, .022, s*.63), metal, "z", 6, 0)
        cyl("drum", .048, .16, (s*.602, -.25, 0), metal, "z", 10, 0)
        for z in (-.079, .079):
            box("cheek", (.052, .218, .03), (s*.622, -.25, z), metal, 0)
        for y in (-.33, -.17):
            cyl("pin", .025, .187, (s*.621, y, 0), metal, "z", 8, 0)


def build():
    crate()
    kit.hull_box("crate", (2*HALF,)*3, (0, 0, 0))
    kit.top("lid", -HALF, HALF, -HALF, HALF, HALF)
