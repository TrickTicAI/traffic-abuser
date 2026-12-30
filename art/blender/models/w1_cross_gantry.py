"""The open sign bridge beyond the Night Shift intersection.

Only the steel carrier comes from ref-freeway. LevelCrossRun supplies the
crossing diagram in place of the picture's green and blue guide signs.

R1 fitted the two masts, lattice and short central hangers to the game.
R2 opened up the X bracing, added flanged columns on the tapered bollard
shoes from w1-props-road and clamped the truss into bolted end castings.
R3 narrowed the shoes, separated the two posts from the overhead meshes,
seated the hanger feet against the back of the panel and set a small steady
cyan locator into each mast, like the roadside arrow trailer's edge lights.
R4 picked out the webs and splice collars with a cool reflective finish.
The bracing was disappearing against the dark in the night sheet.
"""
import kit
from hazard_a import bands, black, bolt
from props import chamfered, plate
from w1_lamps import casting, diagonal, enamel, hex_nuts, reflector, zinc

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 161, 3.7, 1.32
PLAYER_EYE = (0, 4.82, 30)
PLAYER_LOOK = (0, 8, 0)

POST = 9
HEIGHT = 15.2
HANGER = 3.53
PANEL_TOP = 14.56
LOWER, UPPER = HEIGHT-.41, HEIGHT+.41


def silver():
    # A little reflected sky in the exposed edges, well below the locators.
    return kit.mat("reflective_zinc", "92A1B4", .36, .55, .065)


def column(side, suffix):
    x = side * POST
    kit.box("anchor_plate", (.67, .17, .67), (x, .085, 0), enamel(), .026)
    hex_nuts(x, 0, .256, .266, .17, .045)
    shoe = [(x+dx, y) for dx, y in ((-.31, .17), (.31, .17), (.31, 1.59),
                                    (.235, 1.86), (-.235, 1.86), (-.31, 1.59))]
    plate("cast_shoe", shoe, .42, 0, casting(), .04)
    for face in (-1, 1):
        kit.box("rubber", (.56, 1.05, .06), (x, .91, face*.232), black(), .02)
        bands(x-.25, x+.25, .43, 1.39, face*.266, .51, side*.72, reflector())
    kit.box("throat", (.58, .15, .6), (x, 1.87, 0), zinc(), .018)
    kit.box("web", (.4, HEIGHT-1.8, .23), (x, (HEIGHT+1.8)/2, 0), enamel(), 0)
    for dx in (-.21, .21):
        kit.box("flange", (.1, HEIGHT-1.8, .51), (x+dx, (HEIGHT+1.8)/2, 0),
                casting(), .014)
    for y in (6, 10, 14):
        kit.box("splice", (.56, .23, .55), (x, y, 0), silver(), .018)
        for dx in (-.18, .18):
            bolt(x+dx, y, .283, .041)
    plate("locator_case", chamfered(x, 13.22, .4, 1.28, .07), .15, .186, enamel())
    plate("light_strip_"+suffix, chamfered(x, 13.22, .14, .92, .045), .032, .264,
          kit.mat("locator_ice", "50D4EA", .29, .12, 1.5))
    kit.box("socket", (.54, 1.1, .53), (x, HEIGHT, 0), enamel(), .024)
    for y in (LOWER, UPPER):
        kit.box("saddle", (.665, .56, .62), (x, y, 0), casting(), .04)
        for dx in (-.21, .21):
            for dy in (-.155, .155):
                bolt(x+dx, y+dy, .317, .053)


def truss():
    for y in (LOWER, UPPER):
        kit.box("chord", (2*POST, .16, .46), (0, y, 0), casting(), .022)
    # The hangers take their load at two truss nodes. Each pair of
    # diagonals crosses in separate planes behind the signal border.
    right = [0, HANGER/2, HANGER, 5.28, 7.03, POST-.22]
    nodes = [-x for x in reversed(right[1:])] + right
    for a, b in zip(nodes, nodes[1:]):
        diagonal("brace", a, LOWER, b, UPPER, .06, .116, .12, silver())
        diagonal("brace", a, UPPER, b, LOWER, -.06, .116, .12, silver())
    for x in nodes[1:-1]:
        kit.box("stile", (.135, UPPER-LOWER, .33), (x, HEIGHT, 0), casting(), 0)
    for x in (-HANGER, HANGER):
        kit.box("hanger", (.22, HEIGHT-PANEL_TOP, .39),
                (x, (HEIGHT+PANEL_TOP)/2, 0), zinc(), .012)
        # Reach the board at z=.24..36, staying behind its lit rim at z=.35.
        kit.box("clamp_foot", (.58, .1, .62), (x, PANEL_TOP+.05, 0), enamel(), .012)
        plate("gusset", chamfered(x, LOWER, .48, .26, .05), .065, .245, zinc())
        for dx in (-.14, .14):
            bolt(x+dx, LOWER, .284)


def build():
    kit.no_collision("Crossing signal only. Posts stand beyond the clear zone "
                     "and the suspended frame is above the runner and traffic.")
    # Zero travel. Keep the static assemblies under separate pivots, or the
    # per-material merge puts a single mesh AABB across all traffic lanes.
    with kit.moving("Beam", (0, HEIGHT, 0), "translate", (1, 0, 0), [0, 0],
                    "Fixed truss and hangers above the signal."):
        truss()
    for side, suffix in ((-1, "left"), (1, "right")):
        with kit.moving("GantryPost_"+suffix, (side*POST, 0, 0), "translate",
                        (1, 0, 0), [0, 0], "Fixed outside the crossing's clear space."):
            column(side, suffix)
