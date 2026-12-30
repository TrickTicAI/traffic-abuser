TRAFFIC ABUSER
==============

Run across the roofs of driverless freight traffic from port to canyon.
Touch the road and the attempt ends.

New versions, the source code and bug reports:
https://github.com/TrickTicAI/traffic-abuser


WHAT IS IN THE DOWNLOAD
-----------------------

The zip holds one folder, traffic-abuser, with:

  traffic-abuser.exe (Windows) or traffic-abuser.x86_64 (Linux)   the game
  traffic-abuser.pck    the game's data: keep it next to the program
  README.txt            this file
  VERSION.txt           the version and the exact source it was built from
  LICENSES.txt          licences of the engine and font the game uses
  LICENSE.txt           the licence of the game's code
  LICENSE-ASSETS.txt    the licence of its art, sound and story
  NOTICE.txt            who made what

The game does not connect to the internet. The narrator's voice is
AI-generated.


HOW TO START
------------

Windows
  1. Right-click the Windows zip and choose "Extract All".
  2. Open the traffic-abuser folder that appears and double-click
     traffic-abuser.exe.
  3. Windows may say the program is from an unknown publisher (the build is
     not signed). Choose "More info", then "Run anyway".

Linux
  1. Unpack the Linux zip.
  2. Open the traffic-abuser folder and double-click traffic-abuser.x86_64,
     or open a terminal in that folder and type:   ./traffic-abuser.x86_64

Keep all the files of the traffic-abuser folder together: the .pck file next
to the program holds the game itself. You need a graphics card with Vulkan
support and an up-to-date driver.

The game starts full screen on the main menu. To play in a window, press
F11 during a level, or choose Settings, then the Video page, then Window
mode.

Starting a level shows a loading screen with the level's name and a moving
line. The first time you start a level on a computer it can take a while,
because the graphics card prepares the game's shaders; after that it is
quicker. As long as the line moves, the game is working.


THE MENUS
---------

  CONTINUE     straight to the next level you have not finished
  LEVELS       the levels of each world, with your best time, stars and coins.
               At the top you choose the difficulty:
                 Sunday Driver   extra checkpoints, a free save, two stars at most
                 Rush Hour       the level as designed (the normal one)
                 Road Rage       no checkpoints, tighter hazards
                 Extreme         one life, faster traffic and runner, extra lasers
  PRACTICE     the First Run practice track. Nothing is saved there.
  SETTINGS     controls, camera, sound, video and tuning
  QUIT

Before a level starts you see its screen: what the level is about, the
times for two and three stars, the difficulty, and your LOADOUT: which
power and which tool you take with you. Coins you collect in the levels buy
more of them in this screen. After a finish the results screen shows your
time, stars, points, coins and checkpoint times; from there you can retry,
go to the next level or back to the level list.

In the menus: arrow keys to choose, Enter to select, Esc to go back.
A mouse or a gamepad works too.


THE LEVELS
----------

World 1, Night Shift (the menu shows which levels this download opens):

  1-1 Clock In        1-2 Fast Lane       1-3 Spill
  1-4 Double Decker   1-5 Toll            1-6 Contraflow
  1-7 Tanker Run      1-8 Last Exit       1-9 Black Tide (After Hours)

World 2, Dry Run (finish six Night Shift levels to unlock it):

  2-1 Dust Off        2-2 Tipper          2-3 Rockfall
  2-4 Narrows         2-5 Bridge Out      2-6 Devil's Draft
  2-7 Terraces        2-8 Dam Run         2-9 Freefall (After Hours)

Finish all eight regular levels in one world on Road Rage to open
Extreme across the game and that world's After Hours remix. Extreme
gives you less time on each truck. Earn a separate badge and best time.

In Black Tide, leap right from the last van on the loading arm. In
Freefall, drop left twice. Aim for the van below the second ledge.

Look for cyan arrows above open lanes. Red bars at a broken edge warn
you to leave that road. Jump to the trucks on the side road before the
road ends. In Terraces, look down to your right for the next roof.

You can also practise on the First Run. Worlds 3 to 5 are locked.

Look for cyan checkpoint posts and a number above the road. The chime and
green banner confirm a save. The clock shows how many saves remain. On
Road Rage and Extreme you always restart at the beginning.

In Clock In, watch the flashing load and leave the truck before the crane
drops it. Jump the sweeping beam. In Double Decker, ride the air column
off the ramp and steer right onto the high tanker.


CONTROLS IN A LEVEL
-------------------

  W or Up arrow       run forward
  S or Down arrow     run back
  A / D               left / right
  Mouse               look around
  Space               jump (again in the air: a double jump;
                      against the side of a truck: a wall kick)
  Ctrl or C           slide
  Shift               use your power (for example Air Dash: a burst
                      of speed in the direction you look)
  Right mouse button  use your tool (for example Slow Motion)
  Q                   use the pickup you are carrying
  R                   retry from the last checkpoint
  Backspace           restart the level from the beginning
  Esc                 pause menu
  F11                 full screen or window

  Gamepad: left stick moves, right stick looks, A jumps, B slides,
  X power, left trigger tool, Y pickup, Back retries, Start pauses.

Every key can be changed in Settings, on the Controls page.

Nothing moves until you do: the clock starts with your first key.


THE TUNING PAGE AND "COPY VALUES"
---------------------------------

During a level press Esc, then choose TUNING. (It is also in Settings from
the main menu, on the last page, TUNING.)

  Preset      four ready-made sets of numbers for how you move:
              First build (the slowest), Faster (what the
              game starts with), Fastest, and Loose for longer jumps and stronger
              air steering.
  Sliders     run speed, extra speed per Flow level, jump speed, gravity
              going up and coming down, control in the air, traffic speed,
              coyote time (how long after leaving a roof a jump still
              counts), field of view and how strong the speed effects are.
              Up / Down chooses a line, Left / Right changes it. A mouse
              can drag the sliders.

A change works at once and is saved. PAGE DEFAULTS goes back to Faster.
You can also switch the preset straight from the pause menu, on the line
FEEL (Left / Right). The spacing and speed of the traffic follow at the next
restart from the beginning (Backspace); a level is then built again, behind
the loading screen.

COPY VALUES: when you have numbers you like, press COPY at the bottom of the
Tuning page. It puts one line with all your numbers on the clipboard, for
example:

  Faster: run 12.5, flow 1, jump 10.5, gravity 28/38, air 48,
  traffic x1.25, coyote 0.12, fov 90, effects 100%

The same line is also saved in a small text file, tuning.txt; the Tuning
page tells you where it is on your computer.


WHAT IS NOT IN IT YET
---------------------

  - Worlds 3 to 5 appear in the level list but are locked.
  - Some narrator lines still need recordings.

Locked powers and tools become available to buy as their worlds open.


FOUND A PROBLEM?
----------------

Open an issue at https://github.com/TrickTicAI/traffic-abuser/issues and say
which level it was and roughly where.
