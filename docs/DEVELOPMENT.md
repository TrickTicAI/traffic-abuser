# Development

Traffic Abuser is a Godot 4.7.2 project written in GDScript, with Jolt physics
at 120 steps a second.

## Layout

| Folder | What it holds |
|---|---|
| `src/` | The game. `player.gd` is the runner, `game.gd` the run. |
| `src/level/` | The level system: builder, traffic plan, hazards, validator and bots. |
| `src/ui/` | Menus, HUD screens and the loading screen. |
| `src/abilities/`, `src/hands/`, `src/look/`, `src/audio/` | Powers, first-person hands, world looks and sound. |
| `src/infinite/` | The Endless and Redline modes. |
| `levels/` | One script per level. `build_levels.txt` lists the ones a build opens. |
| `assets/` | Models, sound, pictures and the font. |
| `art/blender/` | The Blender scripts that build the models. |
| `tests/` | Headless tests. `suite.txt` lists them. |
| `tools/` | Building, recording and level tools. |

Comments that mention "the design notes" or a file under `art/review` or
`art/inputs` point to working documents and pictures that are not published.
The browser version's packaging is not here either, so this repository builds
the Windows and Linux games only.

## Run the tests

```sh
tests/run-headless.sh                       # everything; more than an hour
TA_ONLY="smoke movement_table" tests/run-headless.sh   # only these lines
```

Set `GODOT=/path/to/godot` if `godot` is not on your `PATH`. The bots really
play the levels, so a level that cannot be finished fails its test.

## Start a level directly

Arguments after `--` go to the game:

```sh
godot -- --level=res://levels/w1/01_clock_in.gd
godot -- --level=res://levels/w1/01_clock_in.gd --bot=runner   # watch the bot
```

## Make or change a level

A level is a script that describes roads, traffic and hazards to the builder in
`src/level/level_builder.gd`. Start from a copy of `levels/w1/01_clock_in.gd`.
Then check it:

```sh
godot --headless --script res://tools/level/validate.gd -- res://levels/w1/01_clock_in.gd
tools/level/evidence.sh levels/w1/01_clock_in.gd --no-video
```

The first command checks the fairness rules, for example that every jump is
within reach. The second also has the bot play the level on three seeds and
draws its map.

## Build the downloads

```sh
tools/build.sh
```

This writes the Windows and Linux zips to `build/`. It needs a Git checkout,
Python 3 and `unzip`. The first run downloads Godot's export templates, about
1.3 GB.

## Rebuild a model

The finished models are in `assets/models/`. `art/blender/make.py` builds one
from its script with Blender 5.3:

```sh
BLENDER=/path/to/blender python3 art/blender/make.py van --sheet /tmp/van.jpg
```

Several scripts take colours or textures from reference pictures that are not
published. Those models can be edited as GLB files but not rebuilt here.
