"""12 m pier-to-pier truss tile. The level supplies the road.
R1 carried the tapered leaf's Warren family into a constant-depth portal span.
R2 enlarged the diagonals and brought the amber chord lamps outside their cases.
R3 inset the diagonals and ran the unbevelled chords to the end planes,
clamped the portal joints, plated the panel points and seated the lenses.
R4 slimmed the fishplates and pulled the fasteners inside the design width.
"""
import w1_lift

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 142,3.60,1.38
PLAYER_VIEW = PLAYER_EYE = (0,4.82,30)
PLAYER_LOOK = (0,4,0)


def build():
    w1_lift.fixed_span()


def review_context():
    """Let the roof panel inspect three joins. Keep the other views on one tile."""
    import bpy
    import kit
    span = bpy.data.objects["w1_lift_span"]
    context = []
    for i in range(1,4):
        for part in span.children:
            tile = part.copy()
            bpy.context.collection.objects.link(tile)
            tile.location += kit.g(0,0,-12*i)
            context.append(tile)
    road = kit.mat("review_span_asphalt","373C42",.52)
    paint = kit.mat("review_span_marking","E1DBCC",.6)
    for i in range(6):
        z = 24-i*12
        context.append(kit.box("review_road",(13.2,.05,12),(0,-.025,z),road,0))
        for x in (-1.8,1.8):
            context.append(kit.box("lane_dash",(.14,.004,3),(x,.002,z),paint,0))

    def roof_only(scene,*_):
        roof = scene.camera.data.type == "PERSP" and scene.camera.data.lens == 18
        for obj in context:
            obj.hide_render = not roof
    bpy.app.handlers.render_pre.append(roof_only)
