# vphone-windows

**English** | [简体中文](README.zh-CN.md)

**[Site](https://atomsprout.com/vphone-windows/)** · **[Documentation](https://atomsprout.com/vphone-windows/docs/guide/overview)** · **[How it works](https://atomsprout.com/vphone-windows/blog/2026/12/06/how-it-works)** · **[FAQ](https://atomsprout.com/vphone-windows/docs/guide/faq)** · **Videos: [iPhone Duo](https://www.youtube.com/shorts/Vtjr6on3_A0), [iPhone 16](https://www.youtube.com/shorts/Ipp85Rp3m1o)**

Run a full iOS 27 virtual iPhone as a normal windowed app on x86-64 Windows, with the screen
rendered by the host GPU.

<p>
  <img src="docs/images/window-home.png" width="260" alt="The vphone-windows window showing the iOS 27 home screen">
  <img src="docs/images/window-settings.png" width="260" alt="Settings in the vphone-windows window">
  <img src="docs/images/window-safari.png" width="260" alt="Safari showing Wikipedia in the vphone-windows window">
  <br>
  <img src="docs/images/window-duo-folded.png" width="242" alt="A folded iPhone Duo in the vphone-windows window">
  <img src="docs/images/window-duo.png" width="500" alt="An unfolded iPhone Duo in the vphone-windows window">
  <br>
  <sub>iPhone 16 (top) and iPhone Duo, folded and unfolded (bottom). <a href="https://atomsprout.com/vphone-windows/">More on the site</a>.</sub>
</p>

> **Status: 0.5.55 (2026-12-20), early proof of feasibility.** It boots and is usable on one machine. There is
> an installer for the emulator, but you still make the phone image yourself. It is not fast and
> has had only a few hours of testing. See [What works](#what-works) and
> [Known limits](#known-limits) before expecting anything.

## What it is

vphone-windows is a native Windows port of the [vphone-linux](https://github.com/YahiaAngelo/vphone-linux)
stack. Nothing runs inside WSL or a Linux VM at run time.

| Layer | What does it | Windows work in this repo |
|---|---|---|
| CPU | QEMU's TCG JIT translates arm64 to x86-64 (the `qemu-vphone` fork) | Native MSYS2/Clang build; guest RAM as a shareable section; automatic P-core placement on hybrid CPUs |
| GPU | `apple-gfx` device → reims-vgpu → metal2vulkan → the Windows Vulkan driver | Windows host support for both libraries (memory views, Win32 surface, threads, clocks) |
| Window and input | SDL3 window opened by the graphics library; USB touch and keyboard | Launcher, QMP helper scripts |
| VM image | vphone-linux's `create-vm.sh` (firmware restore and patching) | Still made in WSL2, then copied to Windows |

This project is not affiliated with vphone-cli or vphone-linux. The name is similar because the
goal is the same.

## What works

Tested on one machine: Windows 11, Intel hybrid CPU (16 P-threads used), 32 GB RAM, RTX 4080 SUPER,
iOS 27.0.1 (iPhone17,3 image, 2x display scale). Since 0.5.3 an iPhone Duo (iOS 27.1) also starts,
takes touches and folds; the speed figures below are not from it, and it is slower. Since 0.5.20 an
iPad mini (iPadOS 27.0.1) can be made too; it was made and started once.

- Boots to the lock screen in about a minute; the launcher then sets the clock and unlocks.
- Home screen, Settings, Safari (real web pages), Weather with live data, home-screen widgets,
  video playback in Safari.
- Sound: iOS plays through a virtio sound device. Since 0.5.7 it is raised four times on the PC side.
- Touch (tap, swipe, long press) with the mouse on the window, and keyboard input.
- Battery level in the status bar, from an emulated battery that can be changed while running.
- One window with an icon: iPhone 16 starts with a floating OpenFrames device frame around the
  live picture. A pill with the title and menu sits above the phone and a status pill below. The menu
  button opens a drop-down with Phone, View and Help. Other models keep the classic window.
  - **Phone** menu: Home (Ctrl+H), Lock / Wake (Ctrl+L), Set location..., Use this PC's location, Volume up (Ctrl+Up),
    Volume down (Ctrl+Down), Mute (Ctrl+M, Silent Mode), Screenshot (Ctrl+S), Open screenshot
    folder, Pause (Ctrl+P), Shut down.
    **Phone > Auto-lock** offers Never / 2 / 5 minutes.
  - **View** menu: Actual size, 75%, 50%, Fit to screen. The window can also be resized by
    dragging; the picture scales with it. It opens at a size that leaves part of the screen free.
    On iPhone 16, View offers six frame colors and a switch to the classic window. The app
    remembers the selected view and color; Black is the first-launch frame color.
  - **Help** menu: Website, Discord, Telegram, Report a problem, Save logs for a report, Check for updates, About.
  - The status bar shows what iOS is doing ("iOS is starting", "Ready"), the result of an action
    (the volume level, where a screenshot was saved), install progress and plain failure
    reasons, and the current zoom.
- New-version check: when the window opens it asks GitHub's public release list once whether a
  newer version exists and, if so, shows "Version X is available" as a link in the status bar.
  Help > Check for updates does the same on demand. Nothing is sent except that request.
- Clean shutdown: closing the window asks, then shuts iOS down; so do Phone > Shut down and
  `app\vphone.cmd -Stop` (about 20 seconds).
- **Speed: smooth to scroll, slow to open apps**, and slow compared with a real phone:

| iPhone 16 on the test machine | Measured |
|---|---|
| Start until the Home Screen process answers | about 1 min 35 s; the very first start of a new phone took 12 to 14 minutes |
| An app appears after the launch call | about 3.5–5 s (Settings once 5.53 s) |
| Scrolling in an open app | about 70 frames/s |
| osu! tutorial level, played by a script | 54 frames/s in the median second, 25 in the slowest |
| Idle on the Home Screen | 0.4–0.6 host cores |

App, scrolling and idle figures: six minutes after a start, with trimmed services and QEMU pinned to
performance cores. The first minutes after a start are slower. The figures come from different 0.x
versions; the method is in [docs/benchmarks.md](docs/benchmarks.md). The iPhone Duo is slower: its
Home Screen process answered after 2 min to 2 min 15 s, and it needs about five minutes to settle. Its
app and frame times have not been measured.

<p>
  <img src="docs/images/home-weather.jpg" width="200" alt="Home screen with battery and Weather widget">
  <img src="docs/images/weather.jpg" width="200" alt="Weather">
  <img src="docs/images/video.jpg" width="200" alt="Video in Safari">
</p>

Current measurements are in [docs/benchmarks.md](docs/benchmarks.md); the earlier log is in
[docs/experiment-log.md](docs/experiment-log.md).

## Games and apps

See [app and game compatibility](docs/compatibility.md) for the ten apps tried on the test
machine. All installed. The Metal apps work as far as tested, including RetroArch through
MoltenVK. From 0.5.32 tested OpenGL ES apps draw too: ClassiCube reaches a generated world;
PPSSPP opens its OpenGL ES menu without a setting; VCMI draws its language page, Delta its
empty Games screen, and iDOS its DOS prompt. Phira draws and accepts touch but has missing
or wrong letters and sliding-panel trails. Phones made before 0.5.32 need **Phone > Turn on
OpenGL ES...** once, then a shutdown and a new start; new phones need no action. Only an
NVIDIA GPU and iPhone 16 with iOS 27.0.1 were tried in this pass, for 30 seconds to a few
minutes per app, only as far as [recorded](docs/compatibility.md#why-opengl-es-fails).
DevilutionX draws from 0.5.23 (a new game starts and the character walks through the town).
From 0.3.0 the window automatically sets the launch watchdog scale to 10,
from the phone's next start; osu! and RetroArch then start. One level of osu! was
finished at about 54 frames/s, by a script moving the mouse. Keys and a controller can be bound to
places on the screen ([game controls](docs/guide/game-controls.md)); no controller was tested.

## Known limits

- **Sound may come late.** Since 0.5.7 it is raised four times (`VPHONE_SOUND_GAIN`, 1 to 16), as
  iOS plays at about a twentieth of full scale; the delay has not been measured. `sound=off` on the
  machine turns the sound device off; `audiodev=<id>` picks a QEMU audio backend.
- **Camera opens but shows no picture.** Nothing feeds it frames yet.
- **Slow for a few minutes after boot.** iOS background services keep several cores busy; frame
  rates are roughly a third lower until they finish.
- **Location Services are off in a fresh image.** The phone has no GPS. **Phone > Set location...**
  turns them on and sets a position, or **Phone > Use this PC's location** sets the position Windows
  has for this PC; Weather then asks for its permission once.
- **The installer has no phone image.** It contains the emulator, not iOS. Making the image still
  needs WSL2 and a few hours.
- **The installer was tested on one machine only.**
- **The window is drawn by a helper process.** If that helper is closed forcibly, the picture
  goes away while iOS keeps running. `vphone.cmd -Stop` still shuts it down cleanly.
- **No long-run stability testing.**
- The Windows code in the graphics libraries is new and only partly reviewed.

## Controlling the phone from scripts

iOS in this image runs a control daemon (vphoned, from vphone-cli). QEMU exposes it on a local
TCP port, and two small clients talk to it:

- `app\vphone-ctl.ps1` (no dependencies): `-Button home`, `-Unlock`, `-Clock`, `-Screenshot f.jpg`,
  `-Stop`, `-Rpc <method> -Params '<json>'`. `-Attend` and `-Bar` open the phone's window (menu
  bar, picture, status bar); the launcher uses them.
- `app/vphoned.py` (Python): the same plus `location <lat> <lon>`, `top` (busiest processes inside
  iOS) and `methods` (everything the daemon offers).

The battery is set through QEMU's control socket, for example
`qom-set /machine/battery charge 80` and `qom-set /machine/battery connected false`.

## Getting it running

### Install and first start

There are two parts: the app, which is a normal installer, and a **phone folder** with iOS in
it, which you make once on your PC. The app does not ask for a firmware file and you never pick
one by hand: the script that makes the phone folder downloads the right firmware from Apple.
There is no ready-made phone folder to download, because it would contain Apple's iOS, which
this project may not redistribute; see
[Why there is no ready-made phone](https://atomsprout.com/vphone-windows/docs/guide/why-no-phone-image).

**What you need:** Windows 10/11 x64; a Vulkan graphics card with
`VK_EXT_external_memory_host` (tested on NVIDIA only); 16 GB RAM or more; WSL2.
For the phone-folder button, allow 150 GiB free on one drive during creation
(80 GiB for its WSL environment and 70 GiB for the Windows phone destination). Windows 10 is unverified.

**1. Install the app.** Download `vphone-windows-<version>-setup.exe` from the
[releases page](https://github.com/atomsprout/vphone-windows/releases/latest) and run it. It is
not code-signed, so SmartScreen warns: choose "More info", then "Run anyway". It installs for
the current user, without administrator rights, to `%LOCALAPPDATA%\Programs\vphone-windows`,
and adds Start-menu shortcuts ("vphone-windows", "Phones", README, Uninstall).

**2. Make the phone folder.** Install WSL2 if it is missing: in administrator
PowerShell, run the following, then restart Windows.

```powershell
wsl --install --no-distribution
```

Open the app and click **Make an iPhone 16**, **Make an iPhone Duo** or **Make an iPad mini**. The creation starts in the
default destination unless the check of the PC names a problem; a list shows its parts and about
how long is left. The maker creates its own Ubuntu 26.04 WSL2
environment, `vphone-make`; your own Linux distributions need no setup and are
not removed. The default destination is `%LOCALAPPDATA%\vphone-windows\phone`.
The maker stops this project's leftover USB helpers across running WSL
distributions because they share a kernel and network.

The default path downloads a prebuilt tools archive for Ubuntu 26.04 x86-64;
nothing is compiled with a matching APFS module. Modules cover WSL kernels
6.18.58.1, 6.18.54.1, 6.18.33.2, 6.6.114.1 and 6.6.87.2; otherwise setup builds
one. The archive contains no Apple software and is built by `setup/prebuilt.sh`
in the `vphone-linux` folder. `-Build` compiles instead. Firmware downloads total about 13.5 GB,
plus Ubuntu and tools. Firmware is restored and patched on your machine.

The log shows progress. **Cancel** stops work; start again with the same
destination to resume. Select **Remove the build environment afterwards (frees about 60 GB)**,
or use `-RemoveDistro`, to remove `vphone-make` after a successful
copy. The Windows phone remains. Without removal, the environment stays for reuse.

**3. Open the phone.** The maker copies and checks the phone, then selects it
automatically. Keep `Disk.img` (64 GB logical size), `nvram.bin`, `ecid`,
`config.plist`, `SEPStorage` and the boot ROMs together. The maker keeps the disk
sparse, compares small files completely, and checks disk size and 256 sampled
1 MB places. It does not compare the whole disk.

For manual WSL creation, disk space on separate drives, `-Distro`, `-Tools` and
other options, see [Make a phone folder](docs/guide/phone-folder.md) and
[Command line](docs/command-line.md). The [changelog](CHANGELOG.md) holds the
0.4.0 verification record. Second-PC use, AMD/Intel GPUs, other CPUs and Windows
10 remain unverified; the four non-current modules were built but not loaded.

**4. Start.** Open "vphone-windows" from the Start menu. The first time, a dialog asks for the
phone folder: choose the folder that has
`Disk.img` directly inside. The choice is remembered. The first start on Windows waits for iOS
data preparation, then skips the setup assistant, and unlocks. A new phone locks itself after a
minute; press Ctrl+H to unlock, or choose **Phone > Auto-lock > Never** once.
In the 0.3.3 test (i9-14900F, NVIDIA, 2026-12-07), first start took about 13 minutes.
Later starts of the tested phone take about a minute.

**Every day.** Start it from the Start menu. Click and drag with the mouse as a finger, type
with the keyboard. The **Phone** menu has Home, Lock / Wake, volume, Screenshot and Shut down;
**Phone > Auto-lock** offers Never / 2 / 5 minutes and takes effect within about 20 seconds.
**Phone > Background services > Fewer (no Siri, Wallet, Find My, App Store...)** applies the
trimmed service profile, keeping Weather and `com.apple.generativeexperiencesd`; **All** restores
disabled services. Both apply from the next start.
**Phone > Jailbreak > Install Irisin...** puts the Irisin package manager on the phone, after a
question; see [daily use](docs/guide/daily-use.md#jailbreak) for what was and was not checked.
**View** sets the window size. Closing the window asks, then shuts iOS down cleanly. To use
another phone, choose **Phone > Switch phone...** or run "Phones" from the Start menu; with several
phones the app shows the list when it starts. One phone runs at a time. On an iPhone Duo,
**Phone > Fold / Unfold** (Ctrl+F) opens and closes it. From a terminal:
`vphone.cmd -VM <folder>` and `vphone.cmd -Stop` in the install folder.

**Move your phone.** Choose **Phone > Export phone...** and a new ZIP filename;
the app shuts down before export. On another PC, install the emulator and choose
**Open an exported phone...** on the first-start page, then an empty folder.
For `vphone.cmd -VM FOLDER -Export FILE.zip`, stop the phone first.
Exports contain Apple software and personal data and must not be shared or
published. Opening on a second PC remains unverified. See [Move to another PC](docs/guide/move-to-another-pc.md).

**Install an app.** Choose **Phone > Install app...**, or drag an `.ipa` onto the
window. From a terminal in the install folder, run
`python vphoned.py install APP.ipa`. Only app files that are not encrypted work.
**Phone > Apps...** lists installed apps and lets you remove them. Install progress and plain
failure reasons appear in the status bar. Dropping a file on the phone picture and the Apps
dialog are still untested by hand.

**If it does not start**

| What you see | What to do |
|---|---|
| "VM folder ... has no Disk.img" (or `nvram.bin`, `ecid`, `config.plist`) | The wrong folder was chosen, or the copy was incomplete. Run "Phones" from the Start menu, choose "Add a phone folder..." and pick the folder that contains those files. |
| "Stopped in recovery mode: this phone cannot start iOS" | The phone's disk has no iOS that can start. Make the phone again with **Install iOS again** ticked; see [recovery mode](docs/guide/troubleshooting.md#recovery-mode). |
| "already running" | An earlier phone is still running. Use Phone > Shut down, or `vphone.cmd -Stop`. |
| The phone's picture shows without its window (no frame, menus or bar) | The window's process was closed while the phone kept running. Start vphone-windows again: since 0.5.42 it opens a new window around the running phone. |
| The window stays black for more than a few minutes | Look at `qemu.err.log` and `serial.log` in the phone folder. A graphics card or driver without `VK_EXT_external_memory_host` is the usual cause. |
| `setup.sh` fails building `linux-apfs-rw` with "No targets specified and no makefile found" | Newer WSL can mount `/lib/modules/<release>/build` with only `include/` and no Makefile. Upstream checked only whether the directory exists; nothing was missing or deleted on the machine. Make a phone folder with [this project's copy of vphone-linux](https://github.com/atomsprout/vphone-windows/tree/main/vphone-linux): it builds against Microsoft's kernel source when that Makefile is absent. |
| `create-vm.sh` stops at `prepare` with a GPU driver error ("cannot be extracted with a temporary VM yet" or "is incomplete or invalid") | The vphone-linux checkout is too old, or the extracted driver folder is missing a file. Use this project's copy of vphone-linux and update it; see [Troubleshooting](https://atomsprout.com/vphone-windows/docs/guide/troubleshooting). |
| usbip is missing, or restore hangs with "Unable to send data to ASR" | Update the app and this project's sources. Setup now finds Ubuntu's usbip through the linux-tools symlink. The maker stops leftover USB helpers in all running WSL distributions; they share one network and kernel. See [Troubleshooting](docs/guide/troubleshooting.md). |
| Anything else | Ask on [Discord](https://discord.gg/eGzEaP6TzR) or open an [issue](https://github.com/atomsprout/vphone-windows/issues), with those two log files. |

Once running, the app contacts GitHub once per start to check for a newer version (see
[What works](#what-works)). To update, shut the phone down and run the newer installer over the old
one: the app is replaced, the phone folder is not touched and is not made again (see
[Update](docs/guide/install.md#update)). The source of the emulator and of the two graphics libraries is
attached to each release as `<component>-<version>-source.tar.gz`.

### Build from source

The Windows sources are pinned submodules under `external/`; no patches are needed.
Allow about **7 GB for source plus build** (excluding tools, packaging output and the phone
image), and **some tens of minutes the first time; later builds only redo what changed**.
The release build and installer were verified on Windows 11 on 2026-12-06.
See [docs/build.md](docs/build.md) for the full guide, options and troubleshooting.

**1. Install tools.** Install MSYS2 and Rust through Windows rustup, and install NSIS
if you want an installer. Open **MSYS2 CLANG64** from the Start menu, not Git Bash
or PowerShell. Run `pacman -Syu`, reopening CLANG64 and repeating if requested,
then install the [packages in step 1](docs/build.md#step-1-install-tools). In CLANG64:

```bash
export PATH="$(cygpath -u "$USERPROFILE")/.cargo/bin:$PATH"
```

```bash
rustup toolchain install nightly-2026-11-03 --profile minimal
```

```bash
rustup target add --toolchain nightly-2026-11-03 x86_64-pc-windows-gnullvm
```

The prerequisite list has only been used on a machine that already had everything
installed. If a step fails because a package is missing, open an
[issue](https://github.com/atomsprout/vphone-windows/issues) with the missing package name.

**2. Get the source.** In CLANG64, from the directory where you want the checkout:

```bash
git clone https://github.com/atomsprout/vphone-windows.git
```

```bash
cd vphone-windows
```

```bash
git submodule update --init --depth 1
```

**3. Build.** At the repository root in CLANG64:

```bash
bash build/build.sh
```

The result is `_work\out\qemu-release\qemu-system-aarch64.exe`.
Use `--debug` for assertions, or `--out /d/builds/vphone` for another output directory.
The output path must have no spaces and must be outside `external/`.

**4. Run without installing.** Open **Windows PowerShell**, change to the same repository
root, and replace the example phone folder with yours:

```powershell
.\app\vphone.cmd -VM "C:\vphone\ios27"
```

This uses the freshly built release executable. Building does not make a phone image;
make it once in WSL2 using the [phone-folder guide](#install-and-first-start).

**5. Make the installer.** With NSIS installed, in **Windows PowerShell** at the repository
root (set `MSYS2_ROOT` to your MSYS2 installation if it is not `D:\msys64`):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File installer\build.ps1
```

The portable folder, installer and three source archives go under `dist/`; the version
comes from `app/VERSION`. For custom or debug executables, pass `-Qemu` to the launcher
and installer as described in the [full guide](docs/build.md).

## Repository layout

| Path | Contents |
|---|---|
| `app/` | Windows launcher (`vphone.cmd`, `vphone.ps1`), control tools (`vphone-ctl.ps1`, `vphoned.py`), packaging script (`package.ps1`) |
| `installer/` | NSIS installer script and build script |
| `build/` | Unified build script and build instructions |
| `external/` | Pinned atomsprout forks: QEMU, reims-vgpu and metal2vulkan |
| `vphone-linux/` | Copy of vphone-linux, which makes the phone in WSL2 (MIT) |
| `experiments/E-graphics-port` | Graphics port notes |
| `experiments/F-native-build` | Native QEMU build and audio notes |
| `experiments/G-vk-hostptr-probe` | Probe: importing shared-section memory into Vulkan |
| `tools/` | Benchmark (`bench.py`) and per-thread CPU use (`thread-cpu.ps1`) |
| `docs/experiment-log.md` | The experiment log: methods, measurements and conclusions |
| `docs/research-*.md` | Research notes and the early plan |
| `docs/` | Guides, reference, roadmap, licensing notes and images; index in [docs/README.md](docs/README.md) |
| `AGENTS.md` | Working rules for coding agents and contributors |
| `website/` | English Docusaurus site, home-page video, blog and site images; build guide in [docs/site.md](docs/site.md) |

## Roadmap

The plan, with what is realistic and the open tasks for each version, is in
[docs/ROADMAP.md](docs/ROADMAP.md). The goals are speed, installing apps (done in 0.2), and games.

- **0.3.3, done:** clean-Ubuntu usbip and cross-distribution USB fixes, download and restore
  retries, Windows first-start flow, sparse copy checks and background-service menu. Creation
  verified through stopped and resumed runs on one machine.
- **0.3.2, done:** fixes for making the phone on recent WSL; a first start that fails in WSL
  finishes on Windows; documentation site.
- **0.3.1, done:** pinned forks, a unified Windows build, and matching packaging and launcher paths.
- **0.3.0, done:** compatibility results, phone-folder button, install status, Auto-lock and
  automatic launch watchdog scale. At that release, only button steps 1–4 had been exercised.
- **0.4.1, done:** Auto-lock stays as iOS has it; the status bar says how to unlock.
- **0.4.0, done:** separate `vphone-make` WSL environment, prebuilt tools and kernel modules,
  export/import, and [source-only no-WSL research](docs/research-no-wsl.md).
  Second-PC and other-hardware testing, signing and upstream offers remain open.
  Apple's firmware is downloaded and restored on your own machine.
- **0.5.0, done:** the window no longer freezes while iOS is busy, Pause (Ctrl+P), a published
  profile of app launches, a profile-guided build of QEMU (no gain established) and prepared pipelines.
- **0.5.1, done:** the phone starts on processors with fewer than eight usable threads, and SHA-256 uses
  the host's SHA instructions. Opening an app is not noticeably faster.
- **0.5.2, done:** frame rate of osu! in play, landscape, key mapping and multi-touch. Controller
  support is in but was not tested with hardware.
- **0.5.3, done:** choose iPhone 16 or iPhone Duo when making a phone, Fold / Unfold, a list of phones, and
  a resumed build that installs iOS again instead of ending in recovery mode.
- **0.5.4, done:** a folded iPhone Duo's window is about half as wide as the unfolded one.
- **0.5.5, done:** more PCs: a start failure on PCs that hand out low memory addresses is fixed, the app says
  why the emulator stopped, and the maker says when WSL did not install its Ubuntu. AMD graphics cards are
  still not known to work.
- **0.5.6, done:** translated code comes in longer pieces: apps open about 7% sooner on an iPhone 16 and about
  9% on an iPhone Duo, on the test machine.
- **0.5.7, done:** AMD graphics cards should start (not yet confirmed on one); making a phone checks WSL's
  memory and writes a report when it fails; Mute switches Silent Mode; Phone > Set location...; louder sound.
- **0.5.8, done:** making a phone is faster: an iPhone Duo took 2 h 32 min without downloads on the
  test machine, against 3 h 58 min in 0.5.3; each step's time is in the log. vphone-linux is now part
  of this repository.
- **0.5.9, done:** fixes from issues and from a contributor's pull requests: the maker stops when the
  copy to Windows fails, Phone > Mute works from the window, `vphoned.py get` keeps the old file on a
  failed download, the installer no longer deletes folders in a folder that is not its own, and the
  maker asks for WSL 2 and has a log box that can be scrolled back.
- **0.5.10, done:** every system-cache patch runs on the PC: the step that changes iOS took 81
  minutes for an iPhone Duo on the test machine (126 in 0.5.8), the whole creation about 1 h 53 min
  without downloads, added from two runs. A new WSL tools archive carries 0.5.9's script fixes. On
  AMD graphics cards, memory the driver refuses is copied instead (`VPHONE_HOST_MEMORY`); this
  could not be tested on an AMD card.
- **0.5.11, done:** making a phone lost another 17 minutes of reading through the running phone (an
  iPhone 16 took 62 minutes without downloads on the test machine). **Help > Save logs for a
  report...** writes one ZIP for a report. A slow drive is named on the first start, with
  `VPHONE_DISK_CACHE=unsafe` as a switch for it. An AMD user reported that 0.5.10 removed the refused
  import and that the device is still lost by a driver timeout; there is no fix yet, and
  `REIMS_VGPU_TRACE` is documented for the next report.
- **0.5.12, done:** a PC with fewer than eight performance cores (for example an i9-13900H with six)
  started very slowly, because the phone had eight CPUs; it now gets no more than the PC has such
  cores. On the test machine held to six cores: not at the Home Screen after 15 minutes before, 73 s
  after. Not yet confirmed on such a PC. The maker says when it copies a phone it made before.
- **0.5.13, done:** a switch for AMD graphics cards to test, `VPHONE_PIXEL_INTERLOCK=0`, after a
  reporter's trace showed one command buffer hanging the driver. It is not known to help yet.
- **0.5.14, done:** fixes from a contributor's review of the launcher, the maker and the WSL scripts.
- **0.5.15, done:** a tool for reporters with AMD graphics cards, which now start but draw noise:
  the log lists what the graphics use on the card, and `VPHONE_VK_WITHHOLD` leaves parts out. The
  picture is not fixed yet.
- **0.5.16, done:** the creation window says what the PC has before a phone is made, and while it
  is made names the step and part with an estimate of the time left.
- **0.5.17, done:** AMD Radeon RX 9000 cards are set up so that the phone stays up (two reporters'
  cards crashed soon after the Home Screen). The noise in the picture on AMD cards is not fixed.
  A comma in the phone folder's path works.
- **0.5.18, done:** making a phone is about a quarter of an hour shorter (an iPhone 16 in 52 minutes
  on the test machine, without the downloads): the system's shared cache is taken from Apple's image
  on the PC instead of being read back out of the running phone.
- **0.5.19, done:** making a phone starts with one click on the first page, shows a list of steps
  in place of the log, and is offered again if it did not finish.
- **0.5.20, done:** an iPad mini with iPadOS 27.0.1 can be made in **Make a phone...**. Made once
  on the test machine: Home Screen in the iPad's layout, Settings, one app. Not used by hand yet.
- **0.5.21, done:** two faults in making a phone that a user reported: a stop with "Device did not
  disconnect" on some PCs, and a file that had to come from GitHub after every tools update.
- **0.5.22, done:** the first page has a button for the iPad mini; the iPad measured beside the
  iPhone 16 (it scrolls at 30 frames a second where the iPhone reaches 60).
- **0.5.23, done:** DevilutionX draws (its SDL2 shader was refused by the host; found while
  looking for what stops more apps).
- **0.5.24, done:** the first page's buttons read iPhone 16, iPhone Duo, iPad mini from left
  to right.
- **0.5.25, done:** **Phone > Jailbreak** installs and removes the Irisin package manager
  (the bootstrap vphone-cli's control service carries); Irisin opens, no package was tried.
- **0.5.26, done:** a restart from inside iOS brings the phone back; before, it stayed dark.
- **0.5.27, done:** an Intel graphics card works on copies of the phone's memory by default, which
  is what let a reporter's Arc A770 reach the Home Screen. Not run here on an Intel card.
- **0.5.28, done:** **View > Rotate** tells iOS that the device was turned, so an iPad mini goes
  to real landscape. The menu click itself was not made here.
- **0.5.29, done:** a crash of the emulator leaves a record in the log and a small dump file
  for the report. Tried with a crash made on purpose; not with a real driver crash.
- **0.5.30, done:** a new WSL tools archive with the maker fix from pull request 37, and the
  crash record names the compute shader a graphics driver was compiling when it faulted.
- **0.5.31, done:** translated code stays longer in a buffer sized for the PC's memory, and the crash record names render shaders too.
- **0.5.32, done:** OpenGL ES renderer key, depth texture and shader support; existing phones
  can turn it on with **Phone > Turn on OpenGL ES...**, then shut down and start again.
  [Compatibility](docs/compatibility.md#why-opengl-es-fails) records the checks and limits.
- **0.5.33, done:** two switches for finding faults on PCs we cannot test on, both off unless
  set: `VPHONE_VK_WITHHOLD=GraphicsPipelineLibrary` makes render pipelines whole instead of
  linked, for the AMD crash reports, and `VPHONE_LARGE_PAGES=1` asks for the translated-code
  buffer in large pages. Neither is a fix and the second is unmeasured; see
  [the command line](docs/command-line.md).
- **0.5.34, done:** AMD Radeon RX 9000 cards are made without maximal reconvergence and quad
  control as well. A reporter whose RX 9070 crashed while the driver compiled iOS's blur
  shaders reached the Home Screen with those withheld by hand; this makes it the default for
  that family. **Not known**: which of the three names the driver mishandles, or how it holds
  up in longer use.
- **0.5.35, done:** on AMD Radeon cards under AMD's own Windows driver, iOS drew a black screen
  and then purple glass; a contributor's change to how colour outputs and `half` rounding are
  compiled for that driver makes the Home Screen, Settings and the glass draw as on other cards,
  measured on an RX 5600 XT. No AMD card was run here, and other AMD cards are unmeasured. The
  maker's waits for the phone to leave DFU mode now loop to their deadline instead of ending on
  the first device event (a new WSL tools archive).
- **0.5.36, done:** making a phone works again. Since 0.5.32 the maker's OpenGL ES kernel
  patch also went into the kernel of the SSH ramdisk it starts, and every new phone stopped there
  after 30 minutes. The key now goes into the installed kernel at the phone's first start
  (OpenGL ES works from the second start). Also: usbmuxd and the APFS driver at newer upstream
  fixes, two vphone-cli fixes ported, the graphics driver's own fault report in the log when the
  device is lost. An iPhone 16 was made and started on the test machine; no other model was made.
- **0.5.37, done:** a safe mode. **vphone-windows (safe mode)** in the Start menu, or `-Safe`,
  starts the phone with the graphics features that drivers have mishandled left out; after a
  crash, the next start from a shortcut offers it. Checked on the NVIDIA test machine only. Also
  `tools/smoke.py`, which starts a phone, opens apps, shuts it down and checks the log.
- **0.5.38, done:** **Phone > Jailbreak > Open SSH** opens an `ssh` window into a jailbroken
  phone (it forwards a port on 127.0.0.1 and installs a key for `mobile`). Package installs in
  Irisin and SSH were checked on an iPhone 16; see Daily use for the base packages it needs.
- **0.5.39, done:** **Open SSH** works again after the jailbreak is removed and installed again
  (it now checks the phone's own host key), and `tools/phone-ssh.py --root` logs in as `root`.
  Tested on an iPhone 16 and an iPhone Duo. Tweaks do not work: ElleKit makes iOS kill Settings
  and the shell; **Phone > Jailbreak > Remove...** undoes it. See the Jailbreak page in the guide.
- **0.5.40, done:** tweaks load after **Phone > Jailbreak > Fix tweak signatures**, which gives
  the jailbreak's libraries the `CS_ADHOC` flag that the phone's code signing asks for (as
  vphone-cli 2.20.0 does inside the phone). Checked on an iPhone 16 with ElleKit and Choicy; it
  has to be run after each tweak install. The 0.5.39 line above had the cause wrong.
- **0.5.41, done:** the Radeon RX 7700 XT starts with the same kind of default as the RX 9000
  cards (its owner confirmed the list by hand; the default itself is not run on an AMD card
  here), and `vphone.cmd -Stop` shuts down a paused phone. Both from contributors.
- **0.5.42, done:** a phone whose window was lost (its process killed) while iOS kept running
  gets a new window when vphone-windows is started again, instead of "already running".
- **0.5.43, done:** a new phone gets vphone-cli 2.20.0's parts inside the phone, which mark tweak
  libraries themselves: ElleKit and Choicy loaded on a new iPhone 16 without **Fix tweak
  signatures**. Phones made before still need it.
- **0.5.50, done:** the maker makes its WSL environment again when that environment's folder was
  deleted (issue 53). The two OpenGL ES games were looked into for about a day each and not
  fixed: ETPad's textures are already black when the game hands them over, so the colour is lost
  on the phone's CPU; Phira's glyph cache keeps adding the same letters. Details in the
  compatibility page.
- **0.5.51, done:** **Phone > Use this PC's location** sets the phone's position from Windows
  when clicked (issue 57), and `VPHONE_RESTORE_TIMEOUT_SCALE` lets a slow PC wait longer in the
  maker's graphics-driver step (issue 58).
- **0.5.52, done:** a new WSL tools archive. Making a phone stops at once when sending the SSH
  ramdisk fails (issue 56), and every restore takes `VPHONE_RESTORE_TIMEOUT_SCALE` (issue 58).
  An iPhone Duo with iOS 27.1 was made with it from nothing on the test PC.
- **0.5.53, done:** Flutter apps draw their gradients in colour: Block Drop's pieces and Grimoji's
  fire and rock tiles were solid black. The graphics translator bounded the buffer of a gradient's
  colour stops to one stop. Checked on NVIDIA only.
- **0.5.54, done:** the window, the launcher, phone transfer and the tools use less CPU and
  memory (a contributor's pull request). The window used 78 ms of CPU in a minute of idle on the
  test PC, 625 ms before.
- **0.5.55, done:** an iPhone 16 opens in a device frame drawn from the CC0 OpenFrames artwork,
  with six colours and the plain window as a menu choice (a contributor's pull request, issue 43).
- **Next** (planned 2026-12-20; details in the roadmap): 0.5.56 a table of free games played ten
  to fifteen minutes each.

Not planned: Apple ID sign-in, the App Store and iMessage. A virtual phone does not pass
Apple's device check and no workable route is known.

Installing is for app files that are not encrypted. App Store downloads are protected by
FairPlay and this project does not remove that.

## Legal

- No Apple files are distributed. Firmware is downloaded from Apple by the user.
- No App Store and no Apple ID sign-in.
- The code written for this repository is MIT-licensed ([LICENSE](LICENSE)). Changes in the
  forks under `external/` keep those projects' licences; see
  [docs/LICENSING.md](docs/LICENSING.md).

## Credits

This builds directly on [vphone-linux](https://github.com/YahiaAngelo/vphone-linux) and its QEMU
fork, [vphone-cli](https://github.com/Lakr233/vphone-cli),
[reims-vgpu](https://github.com/steelbrain/reims-vgpu) and
[metal2vulkan](https://github.com/steelbrain/metal2vulkan), and on QEMU.

Thanks to weishu ([@weishu1024](https://x.com/weishu1024)) for the many discussions we had early on, and for the insights and ideas that came from our discussions.

Thanks to [CLANKAK-DEV](https://github.com/CLANKAK-DEV) for [pull request 4](https://github.com/atomsprout/vphone-windows/pull/4), and to [reiasu2](https://github.com/reiasu2) for the detailed report in [issue 3](https://github.com/atomsprout/vphone-windows/issues/3) behind it. Together they led to the 0.5.1 fix for processors with fewer than eight usable threads.
