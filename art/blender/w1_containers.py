"""World 1 intermodal equipment, authored in metres in the Godot frame."""
from collections import defaultdict
import math

import bpy
from mathutils import Vector

import kit
from props import fade, mesh, optical_material


WIDTH, HEIGHT = 2.44, 2.60
PAINT = ("AC503B", "46749B", "3A8983")


class Yard:
    """Collect the folded sheet faces by finish, including one mesh per lamp circuit."""

    def __init__(self):
        self.faces = defaultdict(list)
        self.paint = [kit.mat("livery_" + letter, color, .64, .27)
                      for letter, color in zip("abc", PAINT)]
        self.steel = kit.mat("yard_frame", "555457", .61, .55)
        self.iron = kit.mat("yard_cast_steel", "606167", .53, .57)
        self.zinc = kit.mat("yard_zinc", "A8A6A0", .46, .62)
        self.rubber = kit.mat("yard_gasket", "24282A", .86)
        self.amber = kit.mat("yard_amber", "FFAA48", .38, .12, 2.4)
        self.tape = kit.mat("yard_reflector", "FCCF92", .55, .11, .65)
        self.tag = kit.mat("yard_blank_placard", "DDD2B1", .79, .12)
        self.wear = kit.mat("yard_worn_edge", "937E69", .64, .48)
        self.ochre = kit.mat("yard_safety_ochre", "D59C42", .64, .21)

    def finish(self):
        for (material, circuit, _), polygons in self.faces.items():
            # Share vertices inside a pressed panel. Hard normals keep the rolled
            # flanks visible after UV projection and the glTF export.
            indices, verts, faces = {}, [], []
            for polygon in polygons:
                face = []
                for point in polygon:
                    if point not in indices:
                        indices[point] = len(verts)
                        verts.append(kit.g(*point))
                    face.append(indices[point])
                faces.append(face)
            name = circuit or material.name
            mesh = bpy.data.meshes.new(name)
            mesh.from_pydata(verts, [], faces)
            mesh.update()
            kit._obj(name, mesh, material, 0)


class Container:
    def __init__(self, yard, length, origin, color, across=False):
        self.yard = yard
        self.length = length
        self.origin = origin
        self.paint = yard.paint[color]
        self.across = across

    def point(self, x, y, z):
        if self.across:
            x, z = z, -x
        ox, oy, oz = self.origin
        return (ox + x, oy + y, oz + z)

    def face(self, points, normal, material, circuit=""):
        a, b, c = [Vector(p) for p in points[:3]]
        if (b - a).cross(c - a).dot(Vector(normal)) < 0:
            points = points[::-1]
        self.yard.faces[material, circuit, None if circuit else self.origin].append([self.point(*p) for p in points])

    def panel(self, axis, sign, points, material, circuit="", normal=None):
        # Elevation coordinates: horizontal, height, depth from the centreline.
        if axis == "side":
            xyz = [(sign * d, v, u) for u, v, d in points]
            normal = normal or (sign, 0, 0)
        else:
            xyz = [(u, v, sign * d) for u, v, d in points]
            normal = normal or (0, 0, sign)
        self.face(xyz, normal, material, circuit)

    def rect(self, axis, sign, u0, u1, y0, y1, d, material, circuit=""):
        self.panel(axis, sign, [(u0, y0, d), (u1, y0, d),
                                (u1, y1, d), (u0, y1, d)], material, circuit)

    def reflector(self, side, u0, u1, circuit):
        # A backed insert in the sill. Close the six faces so a circuit that
        # runs around turned containers still has a physical surface.
        outer, inner = side * WIDTH / 2, side * (WIDTH / 2 - .009)
        corners = [(.04, u0), (.04, u1), (.124, u1), (.124, u0)]
        for x, n in ((outer, side), (inner, -side)):
            self.face([(x, h, u) for h, u in corners], (n, 0, 0), self.yard.tape, circuit)
        for i, normal in enumerate(((0, -1, 0), (0, 0, 1), (0, 1, 0), (0, 0, -1))):
            y0, z0 = corners[i]
            y1, z1 = corners[(i + 1) % 4]
            self.face([(inner, y0, z0), (outer, y0, z0), (outer, y1, z1), (inner, y1, z1)],
                      normal, self.yard.tape, circuit)

    def flutes(self, axis, sign, half, depth, count):
        """Continuous roll-formed wall; troughs and sloping flanks catch real light."""
        post = .14
        pitch = 2 * (half - post) / count
        section = [(-half + post, depth - .085)]
        for i in range(count):
            start = -half + post + i * pitch
            for t, inset in ((.18, .085), (.34, .029), (.69, .029), (.85, .085)):
                section.append((start + t * pitch, depth - inset))
        section.append((half - post, depth - .085))
        for (u, d), (v, e) in zip(section, section[1:]):
            self.panel(axis, sign, [(u, .16, d), (v, .16, e), (v, HEIGHT - .16, e),
                                    (u, HEIGHT - .16, d)], self.paint)
        # Recessed wall continues behind the rail lips.
        for h in (.16, HEIGHT - .16):
            self.panel(axis, sign, [(-half + post, h, depth - .09), (half - post, h, depth - .09),
                                    (half - post, h, depth), (-half + post, h, depth)], self.yard.iron,
                       normal=(0, 1 if h < 1 else -1, 0))
        for u in (-half + post, half - post):
            inward = 1 if u < 0 else -1
            normal = (0, 0, inward) if axis == "side" else (inward, 0, 0)
            self.panel(axis, sign, [(u, .16, depth - .085), (u, .16, depth),
                                    (u, HEIGHT - .16, depth), (u, HEIGHT - .16, depth - .085)], self.yard.steel,
                       normal=normal)

    def frame(self, axis, sign, half, depth):
        for y in (0, HEIGHT - .16):
            self.rect(axis, sign, -half, half, y, y + .16, depth, self.yard.steel)
        for u in (-half, half - .14):
            self.rect(axis, sign, u, u + .14, .16, HEIGHT - .16, depth, self.yard.steel)

    def roof(self, detailed, landed=False):
        half = self.length / 2
        w = WIDTH / 2
        self.face([(-w, 0, -half), (w, 0, -half), (w, 0, half), (-w, 0, half)], (0, -1, 0), self.yard.steel)

        def sheet(corners, height, material):
            self.face([(x, height, z) for x, z in corners], (0, 1, 0), material)
        outline = [(-w, -half), (w, -half), (w, half), (-w, half)]
        if not detailed:
            deck_y = HEIGHT - .002
            if not landed:
                sheet(outline, deck_y, self.paint)
                return
            # Broad press lines in the exposed stack roofs. Stamping is inset
            # from both top rails so the step edge stays at the landing height.
            edge = w - .17
            for side in (-1, 1):
                x0, x1 = side * w, side * edge
                sheet([(x0, -half), (x1, -half), (x1, half), (x0, half)], deck_y, self.yard.iron)
            count = round(self.length / .88)
            pitch = self.length / count
            for n in range(count):
                z = -half + n * pitch
                profile = [(z, deck_y), (z + pitch * .61, deck_y), (z + pitch * .68, HEIGHT - .026),
                           (z + pitch * .85, HEIGHT - .026), (z + pitch * .94, deck_y), (z + pitch, deck_y)]
                for (a, h0), (b, h1) in zip(profile, profile[1:]):
                    self.face([(-edge, h0, a), (edge, h0, a), (edge, h1, b), (-edge, h1, b)], (0, 1, 0), self.paint)
            return
        # The perimeter is load-bearing at full height. The stampings dip into
        # the deck, like the shallow, closed-ended presses on the drop container.
        inner = [(x * .89, z * (half - .15) / half) for x, z in outline]
        for i in range(4):
            j = (i + 1) % 4
            sheet([outline[i], outline[j], inner[j], inner[i]], HEIGHT - .001, self.yard.iron)
        count = round(self.length / .53)
        pitch = (self.length - .30) / count
        for i in range(count):
            z = -half + .15 + (i + .5) * pitch
            if self.length > 10 and i == count // 2:
                for a, b, mat in ((-.50, -.035, self.paint), (-.035, .035, self.yard.wear), (.035, .50, self.paint)):
                    sheet([(-w * .89, z + a * pitch), (w * .89, z + a * pitch), (w * .89, z + b * pitch), (-w * .89, z + b * pitch)], HEIGHT, mat)
                continue

            def ring(width, depth, clip):
                return [(-width + clip, z - depth), (width - clip, z - depth), (width, z - depth + clip),
                        (width, z + depth - clip), (width - clip, z + depth), (-width + clip, z + depth),
                        (-width, z + depth - clip), (-width, z - depth + clip)]
            # Partition the flat field around the clipped corners of the die.
            w0 = w * .89
            outer = [(-w0, z - pitch / 2), (w0, z - pitch / 2), (w0, z - pitch / 2 + .08),
                     (w0, z + pitch / 2 - .08), (w0, z + pitch / 2), (-w0, z + pitch / 2),
                     (-w0, z + pitch / 2 - .08), (-w0, z - pitch / 2 + .08)]
            rim = ring(w0 - .105, .12, .055)
            trough = ring(w0 - .18, .070, .036)
            for j in range(8):
                k = (j + 1) % 8
                sheet([outer[j], outer[k], rim[k], rim[j]], HEIGHT, self.paint)
                self.face([(rim[j][0], HEIGHT, rim[j][1]), (rim[k][0], HEIGHT, rim[k][1]),
                           (trough[k][0], HEIGHT - .030, trough[k][1]), (trough[j][0], HEIGHT - .030, trough[j][1])],
                          (0, 1, 0), self.paint)
            sheet(trough, HEIGHT - .030, self.paint)

    def doors(self, detailed):
        y = self.yard
        h = self.length / 2
        self.rect("end", 1, -1.09, 1.09, .13, 2.47, h - .103, y.rubber)
        for sill in (.16, HEIGHT - .16):
            self.panel("end", 1, [(-1.08, sill, h - .104), (1.08, sill, h - .104), (1.08, sill, h - .001),
                                (-1.08, sill, h - .001)], y.iron, normal=(0, 1 if sill < 1 else -1, 0))
        for door in (-1, 1):
            edge = door * 1.08
            self.panel("end", 1, [(edge, .16, h - .104), (edge, .16, h - .001), (edge, 2.44, h - .001),
                                (edge, 2.44, h - .104)], y.steel, normal=(-door, 0, 0))
            u = door * .54
            self.rect("end", 1, u - .525, u + .525, .155, 2.445, h - .084, self.paint)
            for v in (.50, 1.30, 2.13):
                self.panel("end", 1, [(u - .47, v - .072, h - .082), (u + .47, v - .072, h - .082),
                                      (u + .43, v - .032, h - .047), (u - .44, v - .032, h - .047)], self.paint)
                self.rect("end", 1, u - .44, u + .43, v - .032, v + .033, h - .047, self.paint)
                self.panel("end", 1, [(u - .44, v + .033, h - .047), (u + .43, v + .033, h - .047),
                                      (u + .47, v + .074, h - .082), (u - .47, v + .074, h - .082)], self.paint)
            for rod in ([u - .21, u + .21] if detailed else [u]):
                # Convex hat profile on the lock tube reflects across its radius.
                for left, right, d0, d1 in [(-.036, -.019, .049, .015), (-.019, .019, .015, .015), (.019, .036, .015, .049)]:
                    self.panel("end", 1, [(rod + left, .17, h - d0), (rod + right, .17, h - d1),
                                          (rod + right, 2.43, h - d1), (rod + left, 2.43, h - d0)], y.zinc)
                for v in (.25, .83, 2.34):
                    self.rect("end", 1, rod - .061, rod + .061, v - .053, v + .053, h - .009, y.iron)
                self.rect("end", 1, rod - .07, rod + .145, .73, .775, h - .005, y.zinc)
            if detailed:
                for v in (.39, 1.33, 2.26):
                    self.rect("end", 1, door * .991 - .083, door * .991 + .083, v - .046, v + .046, h - .027, y.iron)
        if detailed:
            for s in (-1, 1):
                for v in (.31, .77, 1.79, 2.25):
                    u = s * (WIDTH / 2 - .07)
                    self.panel("end", 1, [(u - .063, v - .13, h), (u + .063, v - .04, h),
                                        (u + .063, v + .09, h), (u - .063, v, h)], y.ochre)

    def castings(self):
        y = self.yard
        for side in (-1, 1):
            for end in (-1, 1):
                corner_x = side * (WIDTH / 2 - .119)
                corner_z = end * (self.length / 2 - .125)
                slot = [(-.056, -.037), (.056, -.037), (.077, -.016), (.077, .016),
                        (.056, .037), (-.056, .037), (-.077, .016), (-.077, -.016)]
                self.face([(corner_x + a, HEIGHT, corner_z + b) for a, b in slot], (0, 1, 0), y.rubber)
                for base in (0, HEIGHT - .165):
                    for axis, sign, u, d in [("side", side, end * (self.length / 2 - .11), WIDTH / 2),
                                             ("end", end, side * (WIDTH / 2 - .11), self.length / 2)]:
                        self.rect(axis, sign, u - .109, u + .109, base, base + .164, d - .0005, y.iron)
                        # Dark oblong socket under the forged, clipped lip.
                        window = [(-.044, -.034), (.044, -.034), (.061, -.017), (.061, .019),
                                  (.042, .035), (-.042, .035), (-.061, .019), (-.061, -.017)]
                        self.panel(axis, sign, [(u + a, base + .082 + b, d - .0001) for a, b in window], y.rubber)

    def stack_castings(self, hidden_side):
        # Simplified ISO corner: forged cheek and the dark twistlock opening.
        # A high block shares its inner broadside with the adjacent row.
        half = self.length / 2
        for side in (-1, 1):
            for end in (-1, 1):
                cheeks = [("end", end, side * (WIDTH / 2 - .115), half)]
                if side != hidden_side:
                    cheeks.append(("side", side, end * (half - .115), WIDTH / 2))
                for axis, sign, u, depth in cheeks:
                    for base in (0, HEIGHT - .158):
                        self.rect(axis, sign, u - .113, u + .113, base, base + .157, depth - .0005, self.yard.iron)
                        if not hidden_side or axis == "side":
                            self.panel(axis, sign, [(u - .052, base + .053, depth), (u + .048, base + .053, depth),
                                                  (u + .058, base + .104, depth), (u - .046, base + .104, depth)],
                                       self.yard.rubber)

    def landing_corners(self):
        # Short worn registration marks on the four corners of a landing.
        # They wrap down over the face: the landing lip reads from below too.
        for end in (-1, 1):
            for side in (-1, 1):
                x, z = side * (WIDTH / 2 - .18), end * (self.length / 2 - .18)
                corners = [(0, 0), (-.34, 0), (-.34, -.075), (-.075, -.075), (-.075, -.32), (0, -.32)]
                self.face([(x + side * a, HEIGHT, z + end * b) for a, b in corners],
                          (0, 1, 0), self.yard.ochre)
                self.rect("end", end, side * .88 - .125, side * .88 + .125, 2.446, 2.50,
                          self.length / 2 - .0001, self.yard.ochre)

    def manifest_plate(self, side):
        y = self.yard
        u = self.length / 2 - .70
        d = WIDTH / 2
        # A blank pale placard and two smaller inventory bands in a stamped
        # charcoal holder. The centre of the face is uninterrupted paint.
        self.rect("side", side, u - .27, u + .27, 1.63, 2.14, d - .011, y.steel)
        self.rect("side", side, u - .222, u + .222, 1.805, 2.105, d - .008, y.tag)
        self.rect("side", side, u - .207, u + .08, 1.725, 1.766, d - .007, y.ochre)
        self.rect("side", side, u - .207, u - .012, 1.668, 1.696, d - .007, y.zinc)

    def rail_wear(self, side):
        h = self.length / 2
        for frac, extent in ((-.86, .29), (-.35, .47), (.28, .24), (.73, .38)):
            u = frac * h
            self.panel("side", side, [(u, .125, 1.22), (u + extent, .129, 1.22),
                                    (u + .69 * extent, .146, 1.22), (u + .054, .151, 1.22)], self.yard.wear)

    def shell(self, modest=False, landed=False, hidden_side=0):
        y = self.yard
        half = self.length / 2
        for side in (-1, 1):
            if side == hidden_side:
                self.rect("side", side, -half, half, 0, HEIGHT, WIDTH / 2 - .001, self.paint)
                continue
            self.frame("side", side, half, WIDTH / 2 - .001)
            count = max(4, round(self.length / (1.22 if modest else .62)))
            self.flutes("side", side, half, WIDTH / 2 - .001, count)
            positions = [-.74, .74] if self.length < 8 else [-.82, -.31, .31, .82]
            circuit = "light_strip_" + ("l" if side < 0 else "r")
            if hidden_side:
                positions = [-.77, .77]
            for fraction in positions:
                mid = fraction * half
                self.reflector(side, mid - .39, mid + .19, circuit)
                if not hidden_side:
                    self.reflector(side, mid + .23, mid + .37, circuit)
            if not modest or landed:
                self.manifest_plate(side)
            if not modest:
                self.rail_wear(side)
        for end in (-1, 1):
            self.frame("end", end, WIDTH / 2, half - .001)
        self.flutes("end", -1, WIDTH / 2, half - .001, 4)
        self.doors(not modest)
        self.roof(not modest, landed and not hidden_side)
        if modest:
            self.stack_castings(hidden_side)
        else:
            self.castings()

    def hull(self, name, top_name=None):
        ox, oy, oz = self.origin
        sx, sz = (self.length, WIDTH) if self.across else (WIDTH, self.length)
        kit.hull_box(name, (sx, HEIGHT, sz), (ox, oy + HEIGHT / 2, oz))
        if top_name:
            kit.top(top_name, ox - sx / 2, ox + sx / 2, oz - sz / 2, oz + sz / 2, oy + HEIGHT)


def single(length, color=0):
    yard = Yard()
    box = Container(yard, length, (0, 0, 0), color)
    box.shell()
    box.hull("container", "roof")
    yard.finish()


def marker_lamps(box, key):
    """Lenses on the corner castings stay below the landing plane."""
    for s in (-1, 1):
        for e in (-1, 1):
            u = e * (box.length / 2 - .15)
            circuit = "light_marker_" + key
            box.rect("side", s, u - .146, u + .146, 2.439, 2.587, 1.2195, box.yard.iron)
            box.panel("side", s, [(u - .126, 2.482, 1.22), (u - .097, 2.460, 1.22), (u + .072, 2.460, 1.22),
                                (u + .128, 2.501, 1.22), (u + .098, 2.559, 1.22), (u - .098, 2.559, 1.22)],
                      box.yard.amber, circuit)
            v = s * 1.09
            box.rect("end", e, v - .09, v + .09, 2.465, 2.563, box.length / 2, box.yard.amber, circuit)


def load(yard, name, x, z, tier, length, color, top=None, markers=False, across=False, hidden_side=0):
    box = Container(yard, length, (x, tier * HEIGHT, z), color, across)
    box.shell(modest=True, landed=bool(top) or markers, hidden_side=hidden_side)
    box.hull(name, top)
    if markers:
        marker_lamps(box, name)
    return box


def low(yard):
    for i, (z, color) in enumerate(((-6.2, 0), (6.2, 2))):
        name = "lower_" + str(i + 1)
        box = load(yard, name, -.30, z, 0, 12.2, color)
        x, y, cz = box.origin
        # A pair of short amber returns picks out the exposed 60 cm ledge.
        for sign in (-1, 1):
            z0 = sign * (box.length / 2 - .34)
            box.face([(-1.13, HEIGHT, z0 - .055), (-.74, HEIGHT, z0 - .055),
                      (-.74, HEIGHT, z0 + .055), (-1.13, HEIGHT, z0 + .055)], (0, 1, 0), yard.ochre)
        kit.top("ledge_" + str(i + 1), x - WIDTH / 2, x - WIDTH / 2 + .6, cz - 6.1, cz + 6.1, y + HEIGHT)
    for i, (z, length, color) in enumerate(((-6.2, 12.2, 2), (3.1, 6.1, 0), (9.3, 6.1, 1))):
        name = "upper_" + str(i + 1)
        load(yard, name, .30, z, 1, length, color, name, True)


def steps(yard):
    for bay, tiers in enumerate((1, 2, 3)):
        for tier in range(tiers):
            name = f"bay_{bay + 1}_tier_{tier + 1}"
            top = "step_" + str(tiers) if tier + 1 == tiers else None
            box = load(yard, name, 0, (1 - bay) * 6.2, tier, 6.1, (bay + tier) % 3, top, top is not None)
            if top:
                box.landing_corners()



def lamp_halo(name, centre, side_facing, colour):
    """Two-metre optical halo. Vertex alpha fades to zero without a texture."""
    x, y, z = centre
    points, faces, opacity = [], [], []
    sides = 16
    for band, (radius, alpha) in enumerate(((.02, .39), (.30, .21), (.61, .052), (1.0, 0))):
        for i in range(sides):
            angle = math.tau * i / sides
            u = 1.12 * radius * math.cos(angle)
            v = .48 * radius * math.sin(angle)
            points.append((x, y + v, z + u) if side_facing else (x + u, y + v, z))
            opacity.append(alpha)
            if band:
                a = (band - 1) * sides + i
                b = (band - 1) * sides + (i + 1) % sides
                faces.append((a, b, b + sides, a + sides))
    material = optical_material("yard_" + colour + "_scatter", colour, 1, 2.0)
    material.node_tree.nodes["Principled BSDF"].inputs["IOR"].default_value = 1
    fade(mesh(name, points, faces, material), opacity)

def high(yard):
    # Each tuple is (z, length, near-side paint slot). The third course bonds
    # across the two tall centre bays, leaving a 3/4/4/2 silhouette.
    levels = [[(-6.2, 12.2, 0), (6.2, 12.2, 1)], [(-6.2, 12.2, 1), (6.2, 12.2, 2)],
              [(-9.3, 6.1, 2), (0, 12.2, 0)], [(0, 12.2, 1)]]
    for row, x in enumerate((-1.22, 1.22)):
        for tier, bays in enumerate(levels):
            for n, (z, length, color) in enumerate(bays):
                key = f"{'near' if row == 0 else 'far'}_{tier + 1}_{n + 1}"
                exposed = tier == 3 or (tier == 2 and n == 0)
                mast_bay = row == 0 and tier == 3
                box = load(yard, key, x, z, tier, length, (color + row) % 3, key if exposed and not mast_bay else None,
                           exposed, hidden_side=1 if row == 0 else -1)
                if mast_bay:
                    ox, oy, oz = box.origin
                    kit.top(key, ox - WIDTH / 2, ox + WIDTH / 2, oz - length / 2, oz + 5.16, oy + HEIGHT)
                    kit.top(key + "_return", ox - .75, ox + WIDTH / 2, oz + 5.16, oz + length / 2, oy + HEIGHT)
                if tier == 1 and n == 1:
                    ox, oy, oz = box.origin
                    kit.top("low_" + key, ox - WIDTH / 2, ox + WIDTH / 2, oz + .04, oz + length / 2, oy + HEIGHT)
                    marker_lamps(box, key)
    # Work lamp at the outside rear corner, reached only from the highest roof.
    mast_x, mast_z = -2.25, 5.70
    kit.box("mast", (.21, 1.55, .21), (mast_x, 11.175, mast_z), yard.iron, .015)
    kit.hull_box("mast", (.21, 1.55, .21), (mast_x, 11.175, mast_z))
    kit.box("hood", (.32, .54, 1.08), (mast_x - .02, 11.78, mast_z), yard.steel, .028)
    kit.hull_box("hood", (.32, .54, 1.08), (mast_x - .02, 11.78, mast_z))
    kit.box("light_flood", (.025, .38, .89), (mast_x - .19, 11.76, mast_z),
            kit.mat("yard_work_lamp", "FFF3CF", .35, .14, 4.0), .009)
    # A mast collar, yoke and two visor bars break up the flood's white face.
    kit.box("mast_foot", (.38, .12, .38), (mast_x, 10.46, mast_z), yard.steel, .012)
    kit.box("lamp_yoke", (.17, .15, .54), (mast_x, 11.48, mast_z), yard.iron, .013)
    for dz in (-.15, .15):
        kit.box("flood_guard", (.016, .39, .026), (mast_x - .207, 11.76, mast_z + dz), yard.iron, 0)

    lamp_halo("fx_glow_flood", (mast_x - .23, 11.76, mast_z), True, "FFE1AC")


def roadblock(yard):
    wall = load(yard, "base", 0, 0, 0, 12.2, 0, across=True)
    x, y, z = wall.origin
    kit.top("wall", x - 6.1, x, z - WIDTH / 2, z + WIDTH / 2, y + HEIGHT)
    # Armoured, striped bump plates wrap the road-facing bottom corners of
    # the transverse box. In local coordinates its -x face looks up-road.
    for side in (-1, 1):
        mid = side * 5.57
        wall.rect("side", -1, mid - .37, mid + .37, .29, 1.58, 1.214, yard.rubber)
        for base in (.41, .84, 1.27):
            wall.panel("side", -1, [(mid - .36, base - .12, 1.217), (mid + .36, base + .10, 1.217),
                                  (mid + .36, base + .27, 1.217), (mid - .36, base + .05, 1.217)], yard.ochre)
    for s, p in ((-1, 1), (1, 2)):
        key = "l" if s < 0 else "r"
        box = load(yard, "shoulder_" + key, s * (6.1 + WIDTH / 2), 0, 0, 6.1, p, "shoulder_" + key)
        for door in (-1, 1):
            u = door * .89
            box.rect("end", 1, u - .18, u + .18, .20, 2.4, 3.049, yard.rubber)
            for h in (.35, .77, 1.19, 1.61, 2.03):
                box.panel("end", 1, [(u - .18, h - .13, 3.05), (u + .18, h + .05, 3.05),
                                   (u + .18, h + .22, 3.05), (u - .18, h + .04, 3.05)], yard.ochre)
        box.rect("end", 1, -.53, .53, 2.063, 2.38, 3.044, yard.rubber)
        red = kit.mat("yard_stop_red", "FF252C", .38, .15, 3.2)
        for lamp_x in (-.25, .25):
            lens = [(-.155, -.091), (.155, -.091), (.192, -.047), (.192, .047),
                    (.155, .091), (-.155, .091), (-.192, .047), (-.192, -.047)]
            box.panel("end", 1, [(lamp_x + a, 2.22 + b, 3.05) for a, b in lens], red, "light_beacon_" + key)
        lamp_halo("fx_glow_beacon_" + key, box.point(0, 2.22, 3.066), False, "FF221B")
    load(yard, "upper", 3.05, 0, 1, 6.1, 1, "upper", True, True)
