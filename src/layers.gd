## Collision layers (named in project.godot, [layer_names]). Use these
## constants everywhere; never write a layer number in a scene or script.
class_name Layers

const PLAYER := 1 << 0
const VEHICLES := 1 << 1            # driven vehicles
const WRECKS := 1 << 2              # wrecks and loose cargo
const STATIC_SAFE := 1 << 3         # props a level marks safe to stand on
const DEADLY := 1 << 4              # road, terrain, anything that ends the attempt on touch
const HAZARDS := 1 << 5             # solid hazard parts (hammers, barrier arms)
const TRIGGERS := 1 << 6            # Area3D volumes: finish, events, kill volumes
const PICKUPS := 1 << 7             # Area3D pickups and coins
## Scenery beside the road (barriers, kerbs, lamp plinths, container stacks):
## set together with STATIC_SAFE, which keeps it solid for everything that
## masks that layer. For the runner its sides are walls (a wall kick, no
## more) and its tops kill like the road: nothing beside the road is a place
## to stand. The player's controller reads this bit from the contact.
const SCENERY := 1 << 8
const RUNNER_ONLY := 1 << 9         # moving dump beds, out of reach of traffic

## Everything a body can stand on or be stopped by.
const SOLID := VEHICLES | WRECKS | STATIC_SAFE | DEADLY | HAZARDS
## What a vehicle or wreck collides with.
const VEHICLE_MASK := PLAYER | SOLID
## What the player's capsule collides with.
const PLAYER_MASK := SOLID | RUNNER_ONLY
## What a wheel ray may rest on: the road and safe statics (bridges, ramps).
const WHEEL_MASK := STATIC_SAFE | DEADLY
## What ends the attempt when the runner comes to stand on it. (The road and
## the rest of DEADLY also kill on any other touch.)
const NO_FOOTING := DEADLY | SCENERY
## Bodies that count as "a vehicle" for the never-inside rule.
const VEHICLE_BODIES := VEHICLES | WRECKS
