"""2-6 crosswind: four moving sand layers over 24 x 30 m of road, y 0..8 m.
The invisible gust trigger is 24 x 12 x 30. The runner looks down the road
from 120 m before the centre; the near camera shows the streamers at roof height.
R1 staggered four heights of translucent sand streaks on the wind axis, +x.
R2 curled the streaks into the wind, carried the road under the 300 m viewpoint and spanned the full envelope.
R3 widened the low sand jets, thinned the airborne wisps and shaded their edges with pale airborne fines.
R4 separated coarse sand from sunlit fines to preserve vertex opacity after Godot import.
R5 braided skimming sheets across the road and concentrated the airborne
opacity and width at the downwind ends, under the approved dawn panorama.
R6 staggered the breaking heads across lanes and split their cross section
into a shadowed underside and a sun-catching crest. Both tips fade out.
R7 lifted some ground eddies above their shadows and paled the surface sand
after comparing the band from 120 and 40 m against both rock and dawn sky.
R8 tilted the streamer faces upward. Sunlight now catches the ground ribbons
across the asphalt even at a grazing roof angle.
"""
import w2_burst as burst

PLAYER_EYE, PLAYER_LOOK = (0,4.8,120), (0,3.2,0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 158, 4.82, .86


def build():
    burst.gust()


def review_context():
    burst.gust_context()
