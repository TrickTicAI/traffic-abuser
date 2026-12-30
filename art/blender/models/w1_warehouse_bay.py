"""Port shed bay, from the top two rows of the provisional warehouse sheet.
R1: 9 m eaves, 11 m ridge, folded blue cladding over precast concrete.
R2: ran folds above the door, added a graded sodium wash down the slats,
and reduced the bright spot at its source.
R3: extended the rear stripe, added proud replaceable rubber bumpers and
checked the six linked bays in the truck-roof panel.
R4: widened the striped portal guards and added the low roof ventilator.
The shutter is closed. The hood and lip stay within the 0.6 m roadside limit.
"""
from w1_buildings import warehouse_bay

PLAYER_VIEW = PLAYER_EYE = (-6.6,4.82,18)
PLAYER_LOOK = (3,4.7,0)
EYE_YAW = -112
EYE_HEIGHT = 4.35
EYE_DISTANCE = 1.28


def build():
    warehouse_bay()


def review_context():
    """Player panel only: the dock midway along a six-bay wall."""
    import bpy
    import kit
    root=bpy.data.objects["w1_warehouse_bay"]
    copies=[]
    for i in (-3,-2,-1,1,2):
        for source in root.children:
            instance=source.copy()
            bpy.context.collection.objects.link(instance)
            instance.location += kit.g(0,0,12*i)
            copies.append(instance)

    def in_player_view(scene):
        for obj in copies:
            obj.hide_render=scene.render.filepath.rsplit("/",1)[-1]!="player.png"
    bpy.app.handlers.render_pre.append(in_player_view)
