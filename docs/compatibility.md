---
title: Compatibility
---


What was actually tried, on one machine (i9-14900F, RTX 4080 SUPER, iOS 27.0.1, 8 guest CPUs,
version 0.3.0, with later results marked). Every app here is an open-source project's own unencrypted `.ipa`. Each was
installed and opened with [`tools/try-app.py`](https://github.com/atomsprout/vphone-windows/blob/main/tools/try-app.py); crashes were read with
[`tools/crash-summary.py`](https://github.com/atomsprout/vphone-windows/blob/main/tools/crash-summary.py).

"Draws" means the app put its own picture on the screen. osu!'s tutorial was finished;
DevilutionX's character was walked through the town and ClassiCube's generated world was
opened. Most apps need game files that are not part of the app; testing usually stopped at
the first screen.

The 0.5.32 results below were checked on 2026-12-12 with the emulator build in 0.5.32:
Intel Core i9-14900F, NVIDIA RTX 4080 SUPER, 32 GB, Windows 11; a throw-away iPhone 16,
iOS 27.0.1, with the renderer key added. Each app was watched for 30 seconds to a few
minutes. No AMD or Intel GPU, iPad, iPhone Duo or other iOS version was tried in this pass.

| App | Version | Graphics it uses | Installs | Starts | Draws | What happens |
|---|---|---|---|---|---|---|
| [osu!](https://github.com/ppy/osu) | 2026.1204.0 | Metal | yes | yes | yes | Setup screens and main menu at 56–58 frames/s; touch works. Uses 2.2 guest CPUs and 365 MB. In 0.5.2 the 2:05 tutorial level was finished in landscape; see [below](#osu-in-play). |
| [RetroArch](https://github.com/libretro/RetroArch) | 1.21.0 | Vulkan through MoltenVK, so Metal | yes | yes | yes | Menu at 40–100 frames/s. In 0.3.0 taps on the menu did not register; in 0.5.2 they do. No core was run. |
| [Dolphin](https://github.com/OatmealDome/dolphin-ios) | 5.0.0b6 | UIKit for menus | yes | yes | yes | First-run screens appear. No game was run (it needs game files, and it needs JIT). |
| [Mini vMac](https://github.com/zydeco/minivmac4ios) | 2.6 | UIKit | yes | yes | yes | Asks for a Mac ROM file, as expected. |
| [iSH](https://github.com/ish-app/ish) | 1.3.3 | UIKit | yes | yes | yes | The Linux shell works. Not a game; kept as the baseline. |
| [iDOS](https://github.com/litchie/dospad) | 2.1 | OpenGL ES 1 | yes | yes | yes, from 0.5.32 | Before 0.5.32 the gamepad appeared but the DOS screen stayed empty. From 0.5.32 the `C:\>` prompt and cursor draw above the on-screen gamepad and bar; `dir` typed on its keyboard lists the directory. No DOS program was run. |
| [DevilutionX](https://github.com/diasurgical/DevilutionX) | 1.5.5 | SDL2 on Metal | yes | yes | yes, from 0.5.23 | From 0.5.23 it draws: without a data file its "Data File Error" box, with the shareware `spawn.mpq` in its Documents folder the main menu. Later the same day, with the installed 0.5.23 on the test PC's iPhone 16: taps sent through the control service went through the menus (Single Player, class, name, difficulty) into a new game; the town, the character and the touch controls are drawn, and the host counted 55 to 64 frames a second in the town over 25 s, with one second at 39. Holding the on-screen stick for 3 s walked the character across the town. Nothing further was played: no fight, no sound check. Up to 0.5.22 the screen stayed black: the host refused SDL2's own shader, see below. |
| [VCMI](https://github.com/vcmi/vcmi) | 1.7.5 | Qt on OpenGL ES for its launcher, SDL2 for the game | yes | yes | yes, from 0.5.32 | In 0.5.31: black; its log said `makeCurrent() failed` (also seen on 2026-12-11 with 0.5.23). From 0.5.32 the Qt launcher draws its language page correctly. Nothing beyond this first screen was tried; the game needs data files. |
| [PPSSPP](https://github.com/hrydgard/ppsspp) | 1.20.4 | OpenGL ES by default; Vulkan through MoltenVK also offered | yes | yes, from 0.5.32 | its menu only | Through 0.5.31 the first OpenGL ES start aborted; the menu worked after switching to Vulkan. In the 0.5.23 check starts alternated between abort and menu until Graphics > Backend > Vulkan was chosen; three starts then showed the menu. From 0.5.32 it starts on OpenGL ES without any setting and draws its full main menu correctly. No game was run. |
| [Delta](https://github.com/rileytestut/Delta) | 1.6 | OpenGL ES | yes | yes, from 0.5.32 | yes, from 0.5.32 | Before 0.5.32 it trapped in `GameView.init`. From 0.5.32 it stays open and shows Games / No Games. No game was run. |

## Seven more games on 0.5.31

2026-12-12, installed version 0.5.31, the iPhone 16 on iOS 27.0.1, eight guest CPUs, same PC.
Later 0.5.32 results in the table use the conditions stated above.
Each `.ipa` is the project's own unencrypted release. Each was installed and opened with
`tools/try-app.py` and left for 60 seconds without a touch; pictures were taken 10 and 30
seconds after the start (the picture at the end showed a dark screen for most, because the
phone had dimmed). No game was played, nothing was downloaded inside an app, and no game
data was added. Which graphics interface each uses was not looked at in that pass; later checks identified
OpenGL ES in ClassiCube and Phira. No crash line was
logged for any of them.

| App | Version | Made for | Installs | Starts | Draws | What happens |
|---|---|---|---|---|---|---|
| [OpenTTDPad](https://github.com/chrissotraidis/OpenTTDPad) | 0.2.1 | iPad only | yes, 5 s | yes | yes | Its title screen with the moving map behind it and its first question, in landscape, at 55 frames/s, using 1.8 guest CPUs. The free graphics come with the app. |
| [ETPad](https://github.com/chrissotraidis/etpad) | 0.1.1 | iPhone and iPad | yes, 21 s | yes | yes | Its start screen, in landscape, at about 100 frames/s. It offers to download the free game data; not done. |
| [ClassiCube](https://www.classicube.net/) | 1.3.9 | iPhone and iPad | yes, 2 s | yes | yes | In 0.5.31: a question about downloading 19.57 MB of resources, then Choose mode; taps did nothing, also on a patched phone with the old build. From 0.5.32 its launcher draws the title, Username/Password fields, Sign in, Direct connect, Singleplayer and Options. Singleplayer opens a generated world with terrain, sky, clouds, flowers and on-screen controls; its counter and the host both show 115 to 120 frames/s. Dragging turns the view. Standing in the world, guest CPU: ClassiCube 33% of one core, backboardd 45%. Building, multiplayer, sound and longer than a few minutes were not tried. |
| [CaesarPad](https://github.com/chrissotraidis/caesarpad) | 0.1.1 | iPhone and iPad | yes, 24 s | yes | yes | Asks for the folder with the Caesar III data, as expected. |
| [RAtouch](https://github.com/chrissotraidis/ratouch) | 0.1.3 | iPhone and iPad | yes, 2 s | yes | yes | Asks for the Red Alert data files, as expected. |
| [VaultPad](https://github.com/chrissotraidis/vaultpad) | 0.1.1 | iPad only | yes, 2 s | yes | yes | Asks for the Fallout 2 folder, as expected. |
| [Phira](https://github.com/TeamFlos/phira) | 0.6.7 | iPhone and iPad | yes, 6 s | yes | yes, with defects from 0.5.32 | In 0.5.31: black at 10 and 30 seconds, process alive with almost no CPU use. From 0.5.32 its OpenGL ES home screen draws character art, panels and icons at 30 frames/s behind the update box and 64 to 89 after. Touch dismissed the box and opened login. Some letters are missing or wrong (Play shows as lay; small text shows as blocks), and the login panel leaves trails while sliding. Cause not found. Play was not tried. See [Why OpenGL ES fails](#why-opengl-es-fails). |

The two apps made for the iPad only installed and opened on the iPhone.

Later the same day the two downloads the apps offer were made from inside the apps, by
taps sent through the control service (the PC's screen was locked, so nobody watched the
window):

- ETPad downloaded the free game data and showed "Original game data verified", then its
  list of practice maps. After a practice round was asked for, the window received about 30
  frames/s for a minute while pictures taken through the control service were black; after
  a map was chosen it received 120 frames/s while iOS compiled shaders
  (`MTLCompilerService` at one whole guest CPU) and the picture taken still showed the
  menu. Whether a round was running was not seen. The phone dimmed and locked after a
  minute without a touch during this.
- Taps sent through the control service are in the phone's upright coordinates: for an app
  shown in landscape, a point at (x, y) of the picture is sent as (1 - y, x). `tools/try-app.py`
  `--tap` turns them since the same day.
- A second try at an ETPad practice round, with a touch every 20 seconds to keep the phone
  awake: the engine's own screen came up with "CONNECTING..." and then "DOWNLOADING..." in a
  corner on black, and stayed so for four and a half minutes, at 70 to 105 frames/s and about
  one guest CPU. No round was reached. Why was not looked into.
- osu! 2026.1211.1 (269 MB) installed over 2026.1204.0 in 13.5 seconds and drew its first-run
  setup at 59 to 72 frames/s, using 1.0 guest CPU and 320 MB. It was not played.

## Every app again on 0.5.32

2026-12-12, installed 0.5.32, same PC (Intel Core i9-14900F, NVIDIA RTX 4080 SUPER, 32 GB),
iPhone 16 with iOS 27.0.1. Two phones were used: a throw-away one made with 0.5.30, and the
main test phone made with 0.5.14; both got OpenGL ES from `vphone-ctl.ps1 -OpenGLES` or the
same change done by hand. Seventeen apps were installed or already there. Every one
installed, started and stayed open, and the host refused no pipeline in any of these runs.
Taps were sent through the control service; the PC's screen was locked, so nobody watched the
window, and sound was not listened to.

| App | What was done | What was seen |
|---|---|---|
| ClassiCube 1.3.9 | Singleplayer, upright and in landscape; drag to look; walk pad held | A generated world at 115 to 120 frames/s; the view turns. On a phone where its 19.57 MB of resources were not downloaded, the world draws in plain colours without textures, as the app says it will. Placing or breaking a block was tried with taps and not seen to happen. |
| ETPad 0.1.1 | Practice with Bots, maps Goldrush and Oasis; joined the Allies; turned, fired | The round loads in about a minute and runs at 32 to 45 frames/s with ETPad at 1.2 guest CPUs. The engine's team screen, the heads-up display, the compass, the weapon and messages about the bots draw; turning works, a shot is counted, the bots hit the player. **The world itself is almost black**: plants and a light's glow can be made out, walls, ground and sky cannot. On Oasis, a daytime map, the sky, the palms and far hills draw, dimly, and every wall and the ground are flat black shapes: the surfaces that a Quake 3 engine lights with light maps. See [ETPad and Phira: what was found](#etpad-and-phira-what-was-found). |
| OpenTTDPad 0.2.1 | New Game, Generate | A 256 x 256 map is generated and the game runs (the date advances) at 27 to 31 frames/s in the first seconds and 60 after; the toolbar answers taps. Nothing was built. |
| iDOS 2.1 | Opened its keyboard, typed `dir` and Enter | The command and the directory listing appear on the DOS screen; 9 frames/s at the prompt (the cursor blinking), 0.24 guest CPUs. No DOS program was run. |
| PPSSPP 1.20.4 | Main menu, Settings | Menu at 47 to 48 frames/s; Settings > Graphics shows Backend: OpenGL. No game was run. |
| VCMI 1.7.5 | Opened | The launcher's language page, in landscape. Not gone further; it needs data files. |
| Delta 1.6 | Opened | Its Games / No Games screen. |
| Phira 0.6.7 | Opened | Its home screen at 100 to 118 frames/s, with the text defects described below. |
| osu! 2026.1211.1 | Opened, waited three minutes | Black for most of the first minute, then its first-run setup at 39 to 40 frames/s, 1.1 guest CPUs. Not played. |
| RetroArch 1.21.0 | Opened | Main menu. No core was loaded. |
| DevilutionX 1.5.5 | Opened without a data file | Its "Data File Error" box. |
| Dolphin, Mini vMac, iSH, CaesarPad 0.1.1, RAtouch 0.1.3, VaultPad 0.1.1 | Opened | The same first screens as before: Dolphin's analytics question, Mini vMac's ROM message, iSH's shell prompt, and the three requests for game data. |

Two things seen on the way that are not about graphics. A phone made with 0.5.30 that had
never finished its first start showed Apple's progress bar for some minutes on its first
start with 0.5.32 and refused to open any app until it was done. And an app that
`apps.terminate` of the control service had been called on came back with its old process;
iDOS in that state showed a still picture and used no CPU until it was started afresh.

## On the iPhone Duo

2026-12-08, installed version 0.5.3, iOS 27.1 at 3x, same PC. Two apps were tried; no game was played.

| App | What happens |
|---|---|
| osu! | Installs (269 MB) in about 19 seconds. On its first start the picture stayed black for about two minutes, until it was ended. Started again, it drew its first-run screen: sideways when folded, as on the iPhone 16, and upright across the whole window when unfolded. |
| iSH | Installs and opens. Unfolded, it is shown in a phone-shaped area in the middle. After 20 seconds its terminal was still empty; it was not watched for longer. |

## On the iPad mini

2026-12-11, installed version 0.5.20, iPadOS 27.0.1 at 2x (1488 x 2266), same PC, the day the first
iPad mini was made. Each app of the table above was installed and started by `tools/try-app.py` and
watched for 50 seconds through three pictures; nothing was touched and no game was played.

| App | Installs | Starts | What the picture shows after 50 seconds |
|---|---|---|---|
| osu! | yes, 18 s | yes | Black. In an earlier try the same day on another copy of the iPad it drew its first-run screen, upright across the whole screen, some time after the first minute |
| RetroArch | yes, 59 s | yes | Its main menu, in the upper half of the screen |
| Dolphin | yes, 19 s | yes | Its first-run question about analytics, in the iPad's layout |
| Mini vMac | yes | yes | Asks for a Mac ROM file, as expected |
| iSH | yes | yes | Its screen and bar; whether the shell answers was not looked at |
| iDOS | yes | yes | Its keyboard and frame; the DOS screen stays empty, as on the iPhone (with the version of that day) |
| DevilutionX | yes | yes | Black, as on the iPhone (with the version of that day). With the installed 0.5.23 (same day, later): its "Data File Error" box, upright in the middle of the screen; 0 refused pipelines. With the shareware `spawn.mpq` in its Documents folder: the main menu, in the middle of the upright screen with black around it; taps went through the menus into a new game, and the town is drawn in a band across the middle of the upright screen. The game's touch buttons are small there and lie over its own panel buttons. Walking was not tried on the iPad |
| VCMI | yes | yes | Black, as on the iPhone (with the version of that day) |
| PPSSPP | yes | no | Back at the Home Screen: it ended, as on the iPhone (with the version of that day) |
| Delta | yes | no | Ended after 5 seconds, as on the iPhone (with the version of that day) |

So the iPad mini gave the same result as the iPhone 16 (with the version of that day) for
each app, as far as 50 seconds showed. These tables were not re-run for 0.5.32.

### The iPad's own apps, and the same ten again

2026-12-11, installed version 0.5.26, the same iPad mini (iPadOS 27.0.1), same PC, with a game
running on the PC at the same time. Each of 49 apps was started through the control service, a
picture was taken 13 seconds later, and the app was then closed. The pictures were looked at; the
window itself was not.

- The 39 Apple apps that were tried all started and drew their screen: Settings, Safari, Maps,
  Notes, Photos, Camera, Calendar, Reminders, Clock, Mail, Messages, FaceTime, Contacts, Files,
  App Store, Music, TV, Podcasts, Books, News, Stocks, Weather, Calculator, Voice Memos, Home,
  Health, Shortcuts, Freeform, Translate, Measure, Magnifier, Find My, Tips, Photo Booth,
  Passwords, Journal, Games, Preview and Phone. Most stop at their welcome or sign-in sheet.
  Messages, FaceTime and Mail ask for an account, Home asks for iCloud, Tips says "Content is
  Unavailable", and Camera shows its controls over a black picture.
- Tapped inside seven of them: Settings opened General > About; Calculator gave 56 for 7 x 8;
  Safari loaded apple.com from its Favorites, with pictures; Clock switched to Stopwatch; Maps drew
  the map after "Not Now"; Notes went on to its empty list; Weather, given 30 seconds, showed Los
  Angeles with all its cards.
- The ten apps of the table: DevilutionX played its opening picture (its data file was still in
  place), RetroArch, iDOS and Dolphin showed their screens, Mini vMac asked for its ROM, iSH showed
  its Alpine shell prompt after 30 seconds (empty at 13), and osu! showed its first-run setup after
  60 seconds (black at 13). VCMI was still black after 40 seconds, PPSSPP ended and Delta did not
  come to the front, as before.
- The emulator's log had no fatal line in the whole run.

Not tried: typing, swipes and other gestures, sound, a signed-in Apple account, and playing
anything.

## What stops them

1. **OpenGL ES is fixed in 0.5.32.** The maker's renderer key, the renderer's depth texture
   and its shaders are now handled; phones made before 0.5.32 need the menu item below once.
   ClassiCube reaches a generated world; the other checks mostly reached first screens.
   Phira's missing or wrong letters and sliding-panel trails remain open. AMD and Intel GPUs
   were not tried. See [Why OpenGL ES fails](#why-opengl-es-fails).
   DevilutionX had a separate fault: SDL2's Metal renderer supplied an iOS 9 shader with a
   texture-call value the host refused. 0.5.23 takes that value, and DevilutionX draws.
2. **The launch watchdog.** iOS kills an app that takes too long to show its first screen.
   Emulated, big apps do: RetroArch was killed after 19.5 s, and osu! on a second launch after
   5.2 s. Setting `FBLaunchWatchdogScale` to 10 for SpringBoard gives them ten times as long,
   and both then start. From 0.3.0 the window sets this by itself; it applies from the phone's
   next start.
3. **Speed** was not what stopped anything here. Menus ran at 40–100 frames/s, and osu! at about
   54 in play. What a heavier game does is still unknown.
4. **A missing Metal feature** was found once: the shader form above (fixed in 0.5.23). The
   other Metal apps drew correctly as far as they were taken. Three apps is a small sample.

Installing was never the problem: all ten installed, in 2 to 46 seconds (46 for RetroArch's
450 MB).

## Why OpenGL ES fails

Three causes were found on 2026-12-12. Release 0.5.32 fixes all three:

1. **The phone named no OpenGL ES renderer.** iOS finds it through `IOGLESBundleName` on
   the graphics driver's registry entry. The maker's kernel patch adds
   `IOGLESBundleName = AppleMetalGLRenderer`, but its last check parsed the property list
   with Foundation, which fails on Linux. The patch was silently dropped while
   `PatchReceipt.plist` still listed it. Every phone made up to 0.5.31 lacks the renderer
   key. The rebuilt WSL tools archive compares bytes instead. In WSL on an iPhone 16
   folder made with 0.5.30 (iOS 27.0.1), the firmware-patch step reports 255 patches instead
   of 254; the kernel matches byte for byte the hand-changed kernel that starts and gives
   apps OpenGL ES contexts. Making a new phone from start to finish with this archive is
   not verified.
2. **The host refused the renderer's depth texture.** It is read through a channel mapping
   and also rendered to. metal2vulkan now accepts it when every stored channel maps to itself.
3. **The host did not read the renderer's shaders.** metal2vulkan now takes Apple's
   `OpenGL ES GLSL` shaders for ES 2/3 and `OpenGL ES Program` for ES 1 fixed function,
   along with their compile options, maths functions, fragment discard and interpolation
   marks on vertex outputs. OpenGL ES then follows the same Metal-to-Vulkan path.

A phone made with the 0.5.36 tools archive or later gets the key at its first start: the maker
leaves it out of the kernel, because with it the SSH ramdisk that the maker starts never shows its
USB device, and the window adds it through the control service as the menu below does. OpenGL ES
works from the phone's second start (checked on 2026-12-13: a new iPhone 16 with iOS 27.0.1, iDOS
drew its `C:\>` prompt). The 0.5.32 to 0.5.35 tools archives put the key in the kernel while making
the phone and stopped at the SSH ramdisk. For a phone made before 0.5.32,
start it and choose **Phone > Turn on OpenGL ES...** (below Jailbreak), then answer Yes
in the **OpenGL ES** box. Shut the phone down and start it again. Nothing changes unless
you choose this. The command-line form is `vphone-ctl.ps1 -OpenGLES`; see
[Command line](command-line.md#vphone-ctlps1).

The operation downloads the installed kernel through the control service, adds the key
without changing its size, uploads under another name, reads it back and compares SHA-256,
then keeps the original beside it as `kernelcache.before-opengles` and swaps in the new one.
There is no undo menu. Status: **OpenGL ES is on from the next start of this phone**, or
**OpenGL ES is already on in this phone**.

Verified on 2026-12-12 on the PC and throw-away iPhone 16 described above (made with 0.5.30):
the command-line operation took under a minute for the 43 MB kernel. After the next start,
`-[EAGLContext initWithAPI:]` succeeded for OpenGL ES 1, 2 and 3; a second run reported
already on. The menu item was not clicked; it calls the same function.

The app results are in the tables above. Only NVIDIA and this iPhone 16 with iOS 27.0.1
were tried; AMD, Intel, iPad, iPhone Duo and other iOS versions were not. Each app was
watched for 30 seconds to a few minutes, only as far as recorded. Phira's text and trails
remain unexplained. Games in play beyond ClassiCube's generated world were not tried in
this pass.

## Nine free apps on 0.5.50's emulator

2026-12-17, the emulator build that ships in 0.5.50 (the same graphics and QEMU sources as
0.5.43), the iPhone 16 on iOS 27.0.1 made with 0.5.36, same PC and NVIDIA GPU. Each `.ipa` is
the project's own unencrypted release, downloaded from its release page; the main binary of
each was checked to be unencrypted. Each was installed and opened with `tools/try-app.py` and
left for 60 seconds without a touch, then opened once more, its first-run prompt (notifications,
or iTorrent's cellular question, which was left open) dismissed with one tap, and a picture taken
about 50 seconds later. No game was played and no game data was added.

| App | Version | Installs | Starts | Draws | What happens |
|---|---|---|---|---|---|
| [Foxwick](https://github.com/atomsprout/foxwick-release) (free) | 1.9 (25) | yes, 6 s | yes | yes | Its title screen, in landscape: the fox, the fire, the moon and the Play button. |
| Block Drop | 1.0.82 | yes, 5 s | yes | yes, with a defect | A falling-block game that plays itself while idle: score, next piece and the board draw, but **every placed piece is solid black** with a coloured edge. Whether the pieces are meant to be coloured was not checked on a real device. Fixed in 0.5.53; see [below](#flutter-apps-black-shapes-fixed-in-0553). |
| Grimoji | 0.4.3 | yes, 14 s | yes | yes, with a defect | Its match board and timer after the notification prompt. Water drops and some emoji draw in colour; **the fire and rock tiles are solid black shapes**. Not checked on a real device. Fixed in 0.5.53; see [below](#flutter-apps-black-shapes-fixed-in-0553). |
| LÖVE template | 0.1.2 | yes, 2 s | yes | yes | A night forest scene with two moving eyes and a flame, in landscape, using 0.7 guest CPUs. |
| [PPSSPP](https://github.com/hrydgard/ppsspp) | 2.0.1 | yes, 4 s | yes | yes | Its Games tab listing the app's folder. No game was run. |
| [iSH](https://github.com/ish-app/ish) | build 494 | yes, 2 s | yes | yes | The Alpine welcome text and a shell prompt. Nothing was typed. |
| [iTorrent](https://github.com/XITRIX/iTorrent) | 2.3.0 | yes, 3 s | yes | yes | A notification prompt, then its "Allow Cellular Usage" page. |
| [Delta](https://github.com/rileytestut/Delta) | 1.6 | yes, 4 s | yes | yes | Its Games / No Games screen. |
| [Aidoku](https://github.com/Aidoku/Aidoku) | 0.9.1 | yes, 2 s | yes | yes | Its Library page, with a notification prompt over it. |

All nine were still running at the end of their minute. The black shapes in Block Drop and
Grimoji look like ETPad's black surfaces (see below), but that was not looked into.

## Flutter apps' black shapes: fixed in 0.5.53

Looked into and fixed on 2026-12-20, on the same PC and iPhone 16 (iOS 27.0.1). Block Drop and
Grimoji are both Flutter apps; Flutter draws with its Impeller renderer on iOS. Setting
`FLTEnableImpeller` to false in a copy of each app changed nothing: the Flutter in them no longer
has another renderer on iOS.

The shaders the apps handed over were kept with a debug build, and among them were Impeller's
gradient shaders that read their colour stops from a storage buffer
(`linear_gradient_ssbo_fill`, `radial_gradient_ssbo_fill`). Impeller's shaders are written in GLSL
and turned into Metal by SPIRV-Cross, which writes the GLSL array of unknown length as an array of
one element, `ColorPoint colors[1]`, in a struct passed by reference, and reads it past that
element. Metal does not bound those reads. metal2vulkan bound the buffer to the size the shader
declares for that struct, 32 bytes, one stop; under Vulkan's robust buffer access every later stop
then read as zero, and the gradient came out black. With the declared size raised to 4096 bytes in
a replaced copy of the two shaders, Grimoji's fire, rock and wave drew in colour. 0.5.53 no longer
bounds a `device` buffer passed by reference to its declared size (`constant` ones keep the bound,
since they may become uniform buffers, whose size is limited). With that build, Grimoji's tiles
and Block Drop's pieces draw in colour without any replaced shader.

Not checked: whether the purple blocks in a Flutter app on an Intel Arc
([issue 52](https://github.com/atomsprout/vphone-windows/issues/52)) have the same cause; no Intel
card is here. Flutter apps were tried only on NVIDIA.

## ETPad and Phira: what was found

Looked into on 2026-12-16 and 2026-12-17, about a day each at most, on the PC and iPhone 16
(iOS 27.0.1) described above, with a debug build of the 0.5.43 emulator that logs texture
uploads and replaces chosen guest shaders. Neither was fixed.

**ETPad's black walls.** The light-mapped surfaces are drawn by two fragment shaders. Changed to
draw magenta, they colour the walls and ground, so the right shaders run on the right surfaces.
Changed to show only the light map, or only the base texture, the walls stay black, and the
base texture reads as colour 0 with alpha 1. The upload log shows why: for about 1,400 of
ETPad's textures the data the game hands over for upload is already (0, 0, 0, 255) in every
pixel when the host reads it, before any GPU work. The colour is lost on the phone's CPU, in
the step that turns the game's RGB pixels into RGBA. The game uses software gamma ("GAMMA:
software w/ 0 overbright bits" in its console log), so every texture passes through a gamma
table first. Turning off the emulator's host floating-point instructions (`VPHONE_NATIVE_FP=0`),
its fast Neon float32 path (`VPHONE_FAST_F32=0`), long translated blocks (`VPHONE_LONG_TB=0`)
and inline cache-line zeroing (`VPHONE_INLINE_ZVA=0`) left the count about the same and the
walls black. Which instruction goes wrong was not found.

**Phira's missing letters.** The glyph atlas (2048 by 2048, RGBA8) is uploaded whole each time
it changes, and the uploaded data does hold the missing letters. The game adds the same
letters to the atlas again and again, so its glyph cache misses for them on every frame; the
letters that are missing on screen are likely drawn from a copy added after the last upload.
Turning off the emulator's floating-point paths, as above, changed nothing. Why the cache
misses was not found.

Not tried: AMD and Intel GPUs, ETPad on other maps beyond a first look at Oasis and Goldrush,
and Phira beyond its home screen.

## osu! in play

2026-12-07, version 0.5.2 before packaging, osu! 2026.1204.0, picture rotated to landscape, window
1550 by 715 pixels, guest at 860 by 1864. The level is osu!'s own tutorial, "new beginnings", 2:05.

| | Frames/s |
|---|---|
| Played: median second | 54 |
| Played: average of 112 seconds | 49.7 |
| Played: slowest second | 25 |
| Same level, nobody touching | about 60 |

The level was finished with 97.65% accuracy, grade A, longest combo 72. It was not played by a person:
a script read the level's note file and moved and clicked the real Windows mouse, so the touches took
the same way as a player's (circles as clicks, sliders as drags, the spinner as circles). The level
accepts a wide range of timing, so this says little about fast levels. Sound and delay as a player
feels them were not judged. One run each.

Key mapping was tried in the same game: a key bound to the retry button started the level again.

## Try one yourself

```
python tools/try-app.py APP.ipa --seconds 60 --out results
python tools/crash-summary.py            # list crash reports on the phone
python tools/crash-summary.py PPSSPP     # summarize the ones for an app
```

Start the phone with `REIMS_VGPU_STATS=1` in the environment to get frame rates in
`qemu.err.log` in the phone folder.
