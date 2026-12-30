<p align="center">
  <img src="media/banner.jpg" alt="Traffic Abuser: a runner leaps between truck roofs on a rain-soaked port freeway" width="100%">
</p>

<h1 align="center">Traffic Abuser</h1>

<p align="center">
  <b>Every truck roof is a platform. The road is death.</b><br>
  A free first-person parkour game for Windows and Linux, made with Godot.
</p>

<p align="center">
  <a href="https://github.com/TrickTicAI/traffic-abuser/releases/latest"><img alt="Download" src="https://img.shields.io/badge/Download-Windows%20%7C%20Linux-2563EB?style=for-the-badge"></a>
  <a href="https://traffic-abuser.tricktic.com/"><img alt="Play in the browser" src="https://img.shields.io/badge/Play-in%20the%20browser-FF8A1F?style=for-the-badge"></a>
  <a href="https://www.youtube.com/@TrickTicAI"><img alt="Watch on YouTube" src="https://img.shields.io/badge/YouTube-Watch%20TrickTic-FF0000?style=for-the-badge&logo=youtube&logoColor=white"></a>
</p>

<p align="center">
  <img src="media/gameplay.webp" alt="Gameplay: running up a car carrier's ramp at night, then landing on trucks in a canyon at dawn" width="800"><br>
  <sub>Real gameplay, played by the game's own test bot.</sub>
</p>

Eleven thousand driverless trucks leave the port every night. You run across
their roofs. Sprint, slide, wall-kick and double-jump from one moving truck to
the next while roads split, bridges drop and cranes swing overhead. Chain clean
moves to build Flow and go faster. Touch the road and the attempt ends.

## Install

| | Download | Then |
|---|---|---|
| **Windows** | [traffic-abuser-windows-x86_64.zip](https://github.com/TrickTicAI/traffic-abuser/releases/latest/download/traffic-abuser-windows-x86_64.zip) | Right-click the zip, **Extract All**, open the folder and run `traffic-abuser.exe`. |
| **Linux** | [traffic-abuser-linux-x86_64.zip](https://github.com/TrickTicAI/traffic-abuser/releases/latest/download/traffic-abuser-linux-x86_64.zip) | Unzip it and run `./traffic-abuser.x86_64`. |

- The Windows build is not signed, so Windows may warn about an unknown
  publisher. Choose **More info**, then **Run anyway**.
- Keep the `.pck` file next to the program. It holds the game.
- You need a graphics card with Vulkan support and a current driver. If it runs
  slowly, choose **Low** under Settings, Video.
- To check a download, compare it with `SHA256SUMS.txt` on the
  [release page](https://github.com/TrickTicAI/traffic-abuser/releases/latest).

There is nothing to sign up for. The downloaded game does not connect to the
internet, and your progress stays on your computer.

## What's in it

- **18 levels in two worlds:** eight in the rainy port of Night Shift, eight in
  the canyon of Dry Run, and a harder After Hours remix for each.
- **Four difficulties,** from Sunday Driver with extra checkpoints to Extreme
  with one life and faster traffic.
- **Powers and tools** such as Air Dash and Slow Motion, bought with the coins
  you find.
- **Daily Run:** one level a day, one life, no checkpoints.
- **Endless and Redline:** how far can you get on one life?
- **Air tricks** to chain and land for score.
- **Stars, best times and a ghost** of your best run to race.
- **Movement you can tune:** four presets and a page of sliders for speed,
  gravity and air control.
- **Keyboard and mouse or gamepad,** with every control rebindable.

Worlds 3 to 5 show in the menu but are not built yet.

<table>
  <tr>
    <td width="50%"><img src="media/double-decker.jpg" alt="Running along a trailer roof on the upper road at night"><br><sub>1-4 Double Decker</sub></td>
    <td width="50%"><img src="media/rockfall.jpg" alt="Crossing the canyon in Rockfall"><br><sub>2-3 Rockfall</sub></td>
  </tr>
  <tr>
    <td><img src="media/clock-in.jpg" alt="The port freeway in Clock In"><br><sub>1-1 Clock In</sub></td>
    <td><img src="media/bridge-out.jpg" alt="A checkpoint before the broken bridge in Bridge Out"><br><sub>2-5 Bridge Out</sub></td>
  </tr>
</table>

## Controls

| | Keyboard and mouse | Gamepad |
|---|---|---|
| Move and look | W A S D, mouse | Left stick, right stick |
| Jump, double jump, wall kick | Space | A |
| Slide | Ctrl or C | B |
| Power | Shift | X |
| Tool | Right mouse button | Left trigger |
| Pickup | Q | Y |
| Air tricks | E, F, X, V | D-pad |
| Retry from checkpoint | R | Back |
| Restart level | Backspace | |
| Pause | Esc | Start |

## Run it from source

You need [Godot 4.7.2](https://godotengine.org/download/archive/4.7.2-stable/)
(the standard version, not .NET).

```sh
git clone https://github.com/TrickTicAI/traffic-abuser.git
cd traffic-abuser
godot --import   # once, takes a few minutes
godot            # play
```

[Development](docs/DEVELOPMENT.md) covers the code layout, tests, building the
downloads and making a level.

## Licence

- **Code:** [Apache License 2.0](LICENSE). Use it in anything, including
  commercial projects.
- **Art, sound and story:** [CC BY-NC 4.0](LICENSE-ASSETS). Share and remix
  them with credit, but not commercially.
- The Anton typeface has its own [Open Font License](assets/ui/fonts/Anton-OFL.txt).
  See [NOTICE](NOTICE) for the full list.

The models are built by the Blender scripts in [`art/blender`](art/blender).
The narrator's voice, the menu and loading pictures and the models' reference
pictures are AI-generated.

## Feedback

Found a bug, or a jump that feels unfair?
[Open an issue](https://github.com/TrickTicAI/traffic-abuser/issues) with the
level and roughly where it happened. Pull requests are not accepted for now.

More from TrickTic: [tricktic.com](https://tricktic.com) and
[YouTube](https://www.youtube.com/@TrickTicAI).
