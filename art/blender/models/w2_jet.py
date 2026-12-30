"""2.4 m transverse seam with a 14 m water burst and 2.4 x 14 x 2.4 throw box.
The 1.2 m column is air and water. A runner on the adjacent lane sees it burst.
R1 braided five narrow water sheets over a jagged, backlit fissure.
R2 broke the pointed top into droplets and brought it to 1.2 x 14 x 1.2 m.
R3 broke up the lower column with foamy streaks and a low disturbed-water ring.
R4 set a second, warning-only seam beside the active jet in the scale view.
"""
import w2_dam as dam

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 145, 7, 8
PLAYER_EYE, PLAYER_LOOK = (2,4.82,9.6), (0,2.6,.5)
build = dam.jet


def review_context():
    dam.box("crest_road",(9,.18,19),(0,-.09,0),dam.mat("asphalt_old"))
    import kit
    start = len(kit.parts)
    dam.jet_seam()
    for part in kit.parts[start:]:
        part.location += kit.g(1.8,.001,3.7)
    dam.van(-2.2,-4)
