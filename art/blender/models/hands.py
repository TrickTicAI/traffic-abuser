"""Runner's gloves. Geometry in mm on the pattern, metres in camera space.

Review rounds: 1 established the silhouette, continuous finger skin and stride.
2 brought the wrists up, lowered the elbows, deepened the sleeve folds and
gave the guards a scalloped carrier. 3 integrated the reflective tape with
the sleeve sections and added saddle seams, palm stitching and a wider thumb.
4 corrected the mirrored detail cameras and added wear across moulded ridges.
After proof review the fingers gained rounded tips, blended flex zones and
flatter pads; the thumb gained length and opposition, the sleeve a reflector.
Motion rounds: blocked all gestures; swung the elbows behind the frame during
reaches; offset arm timing, planted the ledge fingers and opened the slide;
then separated the contact and recovery beats and balanced the case by its handle.
"""
import math
from math import cos, sin, pi
from mathutils import Vector, Quaternion
import bpy

import kit
from rig import Rig, animate
from hands_motion import CLIPS, LOOPS, pose

ANIMATED = True
FINGERS = ("index", "middle", "ring", "pinky")
# Width position, knuckle line, fingertip splay, three phalanx lengths, half width.
DIGITS = [
    (-33, 86, -7, (34, 27, 21), 11.9),
    (-11, 93, -2, (38, 28, 22), 12.4),
    (12, 90, 3, (35, 25, 21), 11.7),
    (33, 80, 7, (28, 20, 17), 10.5),
]


class Glove:
    def __init__(self, rig, side, fabrics):
        self.rig, self.side, self.m = rig, side, fabrics
        self.sign = 1 if side == "r" else -1
        self.wrist = Vector((.245, .275, -.245))
        self.forward = Vector((-.50, .73, .47)).normalized()
        width = self.forward.cross(Vector((0, 0, 1))).normalized()
        self.width = Quaternion(self.forward, math.radians(-12)) @ width
        self.back = self.width.cross(self.forward)
        self.bone("arm", (0,-245,0), (0,0,0), "root")
        self.bone("hand", (0,0,0), (0,81,0), "arm")
        self.bone("attach", (-3,79,-21), (-3,94,-21), "hand")

    def direction(self, v):
        x, y, z = v
        vec = self.width*x + self.forward*y + self.back*z
        vec.x *= self.sign
        return vec

    def point(self, v):
        base = self.wrist.copy()
        base.x *= self.sign
        local = self.direction(v)
        if v[1] < 0:
            # The elbow drops toward the runner, with the wrist extended.
            sleeve_axis = Vector((-.49*self.sign,.27,.83)).normalized()
            local += v[1] * (sleeve_axis - self.direction((0,1,0)))
        return base + .001*local

    def named(self, name):
        return name if name == "root" else name + "_" + self.side

    def bone(self, name, head, tail, parent):
        self.rig.bone(self.named(name), self.point(head), self.point(tail), self.named(parent))

    def loft(self, rings, weights, material, smooth=True):
        if isinstance(weights, str):
            weights = [{weights: 1}] * len(rings)
        weights = [{self.named(k): v for k,v in group.items()} for group in weights]
        self.rig.shell([[self.point(p) for p in ring] for ring in rings], weights, self.m[material], smooth)

    def tube(self, profile, group, mat, fold=0, count=20):
        """Tailored elliptical sleeve sections, asymmetric creases wind around the arm."""
        rings = []
        for y, width, thick in profile:
            ring = []
            for i in range(count):
                a = i * 2*pi/count
                r = 1 + fold*(sin(3*a+y*.016)+.55*cos(5*a-y*.035))
                ring.append((width*cos(a)*r, y+fold*80*sin(2*a+y*.025), thick*sin(a)*r))
            rings.append(ring)
        self.loft(rings, group, mat)

    def patch(self, outline, z, rise, group, mat, underside=False, inset=.88):
        """Stepped bevel following an irregular sewn or moulded panel outline."""
        cx = sum(x for x,y in outline)/len(outline)
        cy = sum(y for x,y in outline)/len(outline)
        rings = []
        for scale, h in ((.95,-.5),(1,.25),(1,rise*.48),(inset,rise)):
            ring = []
            for x,y in outline:
                x, y = cx+(x-cx)*scale, cy+(y-cy)*scale
                depth = z(x,y) if callable(z) else z
                ring.append((x,y, depth + (-h if underside else h)))
            rings.append(ring)
        self.loft(rings,group,mat,False)

    def seam(self, outline, surface, group, underside=False):
        """Short lockstitches sit just inside the panel edge."""
        cx = sum(x for x,y in outline)/len(outline)
        cy = sum(y for x,y in outline)/len(outline)
        path = [Vector((cx+.86*(x-cx),cy+.84*(y-cy))) for x,y in outline]
        for a,b in zip(path,path[1:]+path[:1]):
            steps = max(1,round((b-a).length/7))
            along = (b-a).normalized()
            cross = Vector((-along.y,along.x))
            for i in range(steps):
                center = a.lerp(b,(i+.5)/steps)
                corners = [center+along*u+cross*v for u,v in [(-1.5,-.40),(1.5,-.40),(1.5,.40),(-1.5,.40)]]
                rings = [[(p.x,p.y,surface(p.x,p.y)+h) for p in corners] for h in (0, -.42 if underside else .42)]
                self.loft(rings,group,"thread",False)

    def build(self):
        # Shell and facing turn over at the elbow; the jacket bunches against its elasticated cuff.
        outer = [(-243,59,49),(-240,62,52),(-228,63,50),(-209,58,46),(-189,63,50),
                 (-170,57,46),(-152,62,49),(-132,56,44),(-115,57,45),(-109,56,44)]
        inner = [(-94,55,43),(-85,52,42),(-77,50,40),(-71,54,43),(-60,49,38),
                 (-50,53,40),(-40,48,37),(-35,44,34),(-23,41,32)]
        self.tube(outer,"arm","jacket",.080)
        band_start, band_end = (-104,56.8,44.8), (-100,56.6,44.6)
        self.tube([outer[-1],(-108,57,45),band_start],"arm","orange",.080)
        self.tube([band_start,band_end],"arm","reflector",.080)
        self.tube([band_end,(-95,56,44),inner[0]],"arm","orange",.080)
        self.tube(inner,"arm","jacket",.080)
        # Saddle seam on the radial face; pick the same ring phase as the shell.
        for profile in (outer,inner):
            rings = []
            for y,w,h in profile:
                ring = []
                for a,lip in ((2.29,.4),(2.33,1.8),(2.38,1.8),(2.41,.4)):
                    r = 1+.08*(sin(3*a+y*.016)+.55*cos(5*a-y*.035))
                    ring.append(((w*r+lip)*cos(a),y+6.4*sin(2*a+y*.025),(h*r+lip)*sin(a)))
                rings.append(ring)
            self.loft(rings,"arm","leather",False)
        self.tube([(-244,58,48),(-243,61,51),(-240,62,52)],"arm","binding",.080)
        self.tube([(-38,44,36),(-35,47,38),(-29,46,38),(-26,43,34)],"arm","binding")
        self.tube([(-30,40,32),(-24,43,34),(0,43,33),(15,40,27),(42,49,24),
                   (66,51,23),(83,46,19),(92,38,15)],"hand","cloth")
        self.tube([(-28,43,35),(-25,46,37),(0,45,35),(4,42,32)],"hand","binding")
        strap = [(-36,-23),(19,-25),(39,-14),(38,1),(25,10),(-27,5),(-38,-4)]
        dome = lambda x,y: 38-.009*x*x
        self.patch(strap,dome,2.5,"hand","orange")
        self.patch([(x*.94,y*.88) for x,y in strap],lambda x,y:dome(x,y)+2.7,2,"hand","velcro")
        self.seam([(x*.94,y*.88) for x,y in strap],lambda x,y:dome(x,y)+4.85,"hand")
        # Double-thickness leather yoke between the wrist and armour.
        yoke = [(-43,17),(-22,8),(21,10),(43,20),(47,52),(33,60),
                (25,50),(28,30),(12,22),(-23,22),(-34,38),(-37,58),(-48,56)]
        self.patch(yoke,lambda x,y:27-.005*x*x,2.4,"hand","leather")
        self.patch([(-32,21),(-17,18),(14,20),(29,28),(32,49),(23,55),
                    (12,51),(-21,57),(-33,48)],lambda x,y:25-.003*x*x,1.8,"hand","velcro")
        # One scalloped carrier wraps the row of four individually bevelled knuckles.
        guard = [(-47,62),(-40,56),(-23,60),(-7,59),(0,56),(17,57),(22,54),
                 (39,51),(47,58),(46,76),(37,88),(25,87),(17,95),(4,97),
                 (-2,94),(-13,99),(-25,95),(-28,90),(-39,88),(-46,80)]
        dorsal = lambda x,y: 24-.005*x*x
        self.patch(guard,dorsal,4,"hand","orange",inset=.97)
        self.patch([(x*.95,75+(y-75)*.86) for x,y in guard],
                   lambda x,y:dorsal(x,y)+4,3,"hand","binding")
        for finger, (x,y,splay,lengths,r) in zip(FINGERS,DIGITS):
            plate = [(-10,-8),(-7,-16),(2,-18),(10,-12),(10,3),(4,13),(-5,12),(-9,6)]
            self.patch([(x+u,y-8+v) for u,v in plate],lambda u,v:dorsal(u,v)+6,
                       9,"hand","guard",inset=.53)
            # Short polished nicks on the leading facets, broken across the four guards.
            if finger != "pinky":
                u,v = x-2, y-9
                self.patch([(u-1.5,v),(u-.7,v-.6),(u+1.8,v+1.5),(u+.9,v+1.6)],
                           lambda a,b:dorsal(a,b)+15.08,.12,"hand","wear")
            points = [Vector((x,y-5,0))]
            for i, length in enumerate(lengths):
                slope = (.06,-.20,-.43)[i]
                points.append(points[-1]+Vector((splay/sum(lengths),1,slope)).normalized()*length)
            self.digit(finger,points,r)
        thumb = [Vector(p) for p in [(-23,18,-6),(-53,35,-12),(-76,63,-15),(-84,89,-19)]]
        self.digit("thumb",thumb,15.2)
        heel = [(-40,11),(-25,5),(10,6),(35,15),(39,34),(30,40),(9,32),(-13,28),(-36,26)]
        thenar = [(-46,38),(-39,23),(-26,20),(-12,28),(-8,45),(-13,67),(-27,70),(-41,58)]
        self.patch(thenar,lambda x,y:-28+.005*x*x,8,"hand","leather",True,.64)
        for panel in (heel,thenar):
            depth = -34 if panel is thenar else -29
            self.patch(panel,lambda x,y:depth+.006*x*x,3,"hand","grip",True)
            self.seam(panel,lambda x,y:depth-3.18+.006*x*x,"hand",True)

    def digit(self, name, points, radius):
        names = [f"{name}_{i+1}" for i in range(3)]
        for i, bone in enumerate(names):
            self.bone(bone,points[i],points[i+1],names[i-1] if i else "hand")
        rings, weights = [], []
        def section(i, t, scale):
            p = points[i].lerp(points[i+1],t)
            y = (points[i+1]-points[i]).normalized()
            x = y.cross(Vector((0,0,1))).normalized()
            z = x.cross(y)
            r = radius * scale * (1-.19*(i+t)/3)
            return [p + r*(x*cos(a*pi/5)+z*.85*sin(a*pi/5)) for a in range(10)]
        for i, bone in enumerate(names):
            prev = names[i-1] if i else "hand"
            nxt = names[i+1] if i<2 else bone
            # A broad fabric knuckle bridges the rotation pivot. The last two
            # rings turn into the tip, so there is no flat end on a curled digit.
            for t,scale,group in [(0,1.03,{prev:.48,bone:.52}),(.21,1.04,{prev:.12,bone:.88}),
                                  (.62,1,{bone:1}),(.87,.99,{bone:.84,nxt:.16} if i<2 else {bone:1})]:
                rings.append(section(i,t,scale))
                weights.append(group)
            y = (points[i+1]-points[i]).normalized()
            x = y.cross(Vector((0,0,1))).normalized()
            z = x.cross(y)
            length = (points[i+1]-points[i]).length
            center = points[i].lerp(points[i+1],.45)
            # Low, curved oblong pads nest into the rounded finger. The palm
            # carries a smaller inset, leaving the flex creases bare.
            for face, width, mat in ((1,.72,"guard"),(-1,.64,"grip")):
                pad = []
                for height,spread in ((.72,.88),(.86,1),(.98,.72)):
                    ring = []
                    for j in range(8):
                        a = j*pi/4
                        u,v = width*cos(a),.30*sin(a)
                        dome = (height-.28*u*u)*radius*(1-.07*i)
                        ring.append(center + x*u*radius*spread + y*v*length*spread + z*face*dome)
                    pad.append(ring)
                self.loft(pad,bone,mat,True)
            if i==1:
                self.loft([section(i,t,s) for t,s in [(.22,1.02),(.24,1.06),(.34,1.055)]],bone,"orange")
        rings.extend([section(2,.99,.88),section(2,1.12,.60),section(2,1.18,.18)])
        weights.extend([{names[-1]:1}]*3)
        self.loft(rings, weights, "cloth")


def build():
    kit.no_collision("first-person hands: drawn only for the player's own camera")
    colors = {"jacket":("302d2d",.85),"leather":("48403e",.69),"thread":("71655c",.94),"wear":("655c57",.59),"reflector":("A69C89",.42),"binding":("242327",.77),"cloth":("3E3C40",.91),
              "velcro":("424043",.97),"orange":("EA7627",.56),"guard":("464245",.55),
              "grip":("302E33",.72)}
    materials = {name:kit.mat(name,color,rough) for name,(color,rough) in colors.items()}
    pattern = Rig()
    pattern.bone("root",Vector(),Vector((0,.04,0)))
    global gloves, skeleton, actions
    gloves = [Glove(pattern,side,materials) for side in ("l","r")]
    for glove in gloves:
        glove.build()
    skeleton = pattern.bind()
    actions = {}
    for clip, frames in CLIPS.items():
        def sample(t):
            for glove in gloves:
                pose(glove,skeleton,clip,t)
        actions[clip] = animate(skeleton,clip,frames,sample)
    for bone in skeleton.pose.bones:
        bone.location = (0, 0, 0)
        bone.rotation_quaternion.identity()
    bpy.context.view_layer.update()
