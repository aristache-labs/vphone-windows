---
title: Command line
---

Run launcher commands from the installed app folder, or prefix them with `app\` from a source checkout. Python commands require Python; the PowerShell client has no additional dependencies.

## vphone.cmd

```powershell
.\vphone.cmd -VM "C:\vphone\ios27"
```

```powershell
.\vphone.cmd -Stop
```

| Switch | Purpose |
|---|---|
| `-VM <folder>` | Choose the folder containing `Disk.img` |
| `-Gui -ChooseVM` | Show the list of phones and start the chosen one (installed copy only) |
| `-Gui` | Open the graphical first-start flow |
| `-Qemu <exe>` | Select a custom or debug QEMU executable |
| `-AllCores` | Disable default performance-core pinning, in the launcher and in QEMU (sets `VPHONE_CPUS=all`) |
| `-Smp 6` / `-Smp 4` | Set the number of guest CPUs. Without it the default is eight, or fewer when the PC has fewer: never more than the physical cores the guest CPUs run on (from 0.5.12; the performance cores of a hybrid CPU, otherwise all cores) and never more than their threads, and never fewer than two. `VPHONE_SMP_CORES=0` in the environment turns the physical-core limit off |
| `-Safe` | Start the phone in safe mode for this start only (from 0.5.37; see [Safe mode](#safe-mode)) |
| `-Export <file.zip>` | Export the selected stopped phone to a new ZIP; does not boot it |
| `-Stop` | Shut the phone down cleanly |

The installed copy keeps its list of phones in `%APPDATA%\vphone-windows\phones.txt` and the last one used in `vm-folder.txt` there. `-VM` adds a phone to the list; without `-VM` and `-Gui`, the last one used is started. Non-hybrid CPUs, multiple processor groups and detection failures keep the existing affinity. See the [launcher source](https://github.com/atomsprout/vphone-windows/blob/main/app/vphone.ps1) for the full parameter list.

### Safe mode

From 0.5.37, `-Safe`, or the Start menu shortcut **vphone-windows (safe mode)**, starts the phone
with the graphics settings that have helped on PCs where it did not start or crashed. Safe mode
replaces three variables for that start, whatever they were set to:

| Variable | In safe mode |
|---|---|
| `VPHONE_VK_WITHHOLD` | `DynamicRenderingLocalRead`, `ShaderMaximalReconvergence`, `ShaderQuadControl` and their two extensions, `AttachmentFeedbackLoopLayout` and `GraphicsPipelineLibrary`: every name in [Graphics features](#graphics-features-the-device-enables-line-and-vphone_vk_withhold) |
| `VPHONE_PIXEL_INTERLOCK` | `0` |
| `VPHONE_HOST_MEMORY` | `copy` |

The window's title begins `vphone-windows (safe mode)`, and `qemu.err.log` lists the features that were
left out. The phone is slower in safe mode, most of all in games. It changes nothing in the phone
folder, and the next start without `-Safe` uses the usual settings again.

When the last start of a phone ended in a crash (its log has a `vphone: crash:` record), starting
it from a shortcut asks whether to use safe mode this time.

Safe mode only changes the graphics. A phone that stops for another reason, such as too little
memory or a damaged phone folder, stops in safe mode too. Checked on 2026-12-13 on the NVIDIA test machine (RTX 4080 SUPER, an
iPhone 16 with iOS 27.0.1: Settings and Safari opened); no AMD or Intel card has been tried in
safe mode. The crash question was checked with a crash record planted in the log.

```powershell
.\vphone.cmd -VM "C:\vphone\ios27" -Safe
```

### Graphics memory: `VPHONE_HOST_MEMORY`

Since 0.5.10. iOS asks the graphics card to use parts of the phone's memory directly. Some drivers
refuse some of these requests. The environment variable `VPHONE_HOST_MEMORY`, set before the phone is
started, chooses what happens then:

| Value | Meaning |
|---|---|
| not set, or `auto` | `fallback` on an AMD card, `copy` on an Intel card (since 0.5.27), `import` on every other card |
| `import` | A refused request stops the emulator, as before 0.5.10 |
| `fallback` | Memory the driver refuses is copied instead; everything else is used directly |
| `copy` | Nothing is used directly: the graphics card always works on copies. Slower |

When the setting is not `import`, `qemu.err.log` in the phone folder has a line that begins with
`metal2vulkan: host memory mode`. For one start from PowerShell:

```powershell
$env:VPHONE_HOST_MEMORY = 'copy'
```

```powershell
& "$env:LOCALAPPDATA\Programs\vphone-windows\vphone.cmd"
```

`fallback` and `copy` were run on an NVIDIA card only (see the changelog for 0.5.10). No AMD card was
available. On 2026-12-10 a user with an AMD Radeon RX 9070 XT (driver 26.11.2) reported that the
refusal was gone in both modes and that the emulator then stopped with `the Vulkan device was lost`
one to two minutes after the start, with a driver timeout reported by AMD's software.

### Guest CPUs and cores

Measured on 2026-12-10 on the test machine (Intel Core i9-14900F), with the emulator held to part of
its cores by a processor affinity mask, an iPhone 16 (iOS 27.0.1) that had started before, one start
each:

| Cores the emulator may use | Guest CPUs | Home Screen | Slow disk writes in iOS's log |
|---|---|---|---|
| 8 performance cores (the normal case here) | 8 | 92 s | none |
| 6 performance cores | 8 | not after 15 min | 27, up to 5.8 s |
| 6 performance cores, other threads on 8 efficiency cores (`VPHONE_CPUS=tiered`) | 8 | not after 16 min | 19, up to 3.5 s |
| 6 performance cores, other threads on 8 efficiency cores | 6 | 77 s | none |
| 6 performance cores | 6 | 73 s | none |

With more guest CPUs than physical cores, two guest CPUs share the two threads of one core, and iOS
spends its time waiting for locks whose holders are not running. The log of a user's i9-13900H
(6 performance cores) showed the same slow disk writes. That user's PC itself was not measured.

### Disk cache: `VPHONE_DISK_CACHE`

Since 0.5.11. When iOS asks for its writes to be made durable, the emulator waits until the PC's drive
has done so. On a slow drive (a hard disk, a USB drive) each wait can take seconds, and a first start
has many. With `VPHONE_DISK_CACHE` set to `unsafe` before the phone is started, the emulator does not
wait (QEMU's `cache=unsafe` for `Disk.img`).

The risk: if Windows crashes or the power fails while the phone runs, the phone's disk can be damaged
and the phone may have to be made again. A normal shutdown of the phone is safe. Use it only when the
phone folder cannot be on an SSD.

```powershell
$env:VPHONE_DISK_CACHE = 'unsafe'
```

Checked on 2026-12-10 on the test machine's SSD: QEMU's command line had `cache=unsafe`, an iPhone 16
started, shut down and started again without it. Not tried on a slow drive, so the gain there is not
measured. The report that led to this switch turned out to come from a PC with a fast, idle NVMe
drive, so a slow drive was not its cause; whether the switch helps in that case is not known.

### Translated-code buffer: `VPHONE_TB_SIZE` and `VPHONE_TB_ARENA`

Since 0.5.31. QEMU keeps translated code so that an app opened before need not be translated
again. When the buffer fills, it drops every translation. The launcher chooses the buffer size
from the PC's memory:

| PC memory | Buffer size |
|---|---|
| 60 GB or more | 8 GB |
| 30 GB or more, below 60 GB | 6 GB |
| 22 GB or more, below 30 GB | 4 GB |
| Below 22 GB | 2 GB, as before |

`VPHONE_TB_SIZE` sets the size by hand in MiB, from 1024 to 16384. The buffer uses memory on
top of the phone's; to use the old 2 GiB size, set this before starting the phone:

```powershell
$env:VPHONE_TB_SIZE = '2048'
```

QEMU also keeps each block's record outside the code buffer, leaving more room for code even
at 2 GiB. `VPHONE_TB_ARENA=0` turns that change off:

```powershell
$env:VPHONE_TB_ARENA = '0'
```

Start from the same PowerShell window:

```powershell
& "$env:LOCALAPPDATA\Programs\vphone-windows\vphone.cmd"
```

Measured on 2026-12-11 on the i9-14900F, RTX 4080 SUPER, 32 GB test PC with an iPhone 16 and
eight guest CPUs: 24 app launches filled the buffer six times in 0.5.30, twice with records
moved out and 2 GiB, and never with 8 GiB. This avoids translating apps again after a drop;
it does not speed up a launch whose translations are in place. Other PCs, 16 GB PCs and
sessions of several hours were not checked. See [benchmarks](benchmarks.md#the-translated-code-buffer)
for the memory cost and test conditions.

### Large pages for the code buffer: `VPHONE_LARGE_PAGES`

Since 0.5.33. The processor keeps a small table of address translations. A code buffer of several
GB in ordinary 4 KiB pages needs far more entries than that table holds, and the suggestion is
that 2 MiB pages would make running translated code faster. `VPHONE_LARGE_PAGES=1` asks for the
buffer in large pages:

```powershell
$env:VPHONE_LARGE_PAGES = '1'
```

Windows gives large pages only to an account that holds the "Lock pages in memory" right, which
an administrator grants in the local security policy and which takes effect at the next sign-in.
The whole buffer is then taken from physical memory at once and never paged out: with the
default 6 GB buffer on a 32 GB PC, 6 GB of memory is held for the whole session. The allocation
also needs that much contiguous physical memory, so it can fail on a PC that has been running
for a while.

Every failure falls back to the ordinary buffer and writes the reason to `qemu.err.log`, for
example:

```
vphone: large pages not used: this account does not have the "Lock pages in memory" right (1300)
```

A buffer in large pages has no guard pages between the code regions, because the protection of
a part of it cannot be changed.

Whether it is faster is **unmeasured**: the test PC's account does not hold that right, so the
only runs here took the fallback. The suggestion came from a reader; if you have the right
granted, `tools/bench.py` before and after would settle it.

### Pixel interlock: `VPHONE_PIXEL_INTERLOCK`

Since 0.5.13, for AMD graphics cards that stop with `the Vulkan device was lost` (issue 12). iOS draws
some of its screens by reading a pixel while writing it. The graphics library does that with a Vulkan
feature called the fragment shader interlock where the card has it. With `VPHONE_PIXEL_INTERLOCK` set
to `0` before the phone is started, it does not use that feature and draws those screens the way it
does on a card without it. `qemu.err.log` then has a line that begins with
`reims-vgpu: pixel interlock off`.

```powershell
$env:VPHONE_PIXEL_INTERLOCK = '0'
```

From 0.5.14 the launcher sets it to `0` by itself when the PC's graphics cards are AMD's and none is NVIDIA's: a reporter with an RX 9070 XT reached the Home Screen for the first time with it (2026-12-10), with a picture that still has blocks of noise. Set it to `1` to keep the interlock.

When it was added it was a test: a reporter's trace showed the driver hanging right after the first passes
that use the interlock, which is a reason to try without it and no proof. Run on 2026-12-10 on the
NVIDIA test machine only: an iPhone 16 started, and the lock screen, Home Screen and Maps drew, with
no `fatal` line. Where several fragments of one draw cover the same pixel, the result can differ from
a real iPhone's.

### Graphics features: the `device enables` line and `VPHONE_VK_WITHHOLD`

For finding what a graphics driver mishandles on a PC we cannot debug on. `qemu.err.log` has one line
that begins with `metal2vulkan: device enables:` and lists the Vulkan features and extensions the
phone's graphics use on this card. `VPHONE_VK_WITHHOLD`, set before the phone is started, names some
of them as that line prints them, separated by commas; the device is then made without them and
draws another way where it has one. A second line says which were left out and which names were not
in the list.

```powershell
$env:VPHONE_VK_WITHHOLD = 'DynamicRenderingLocalRead,AttachmentFeedbackLoopLayout'
```

From 0.5.17, AMD's Radeon RX 9000 cards have a list of their own when the variable
is not set, and the log says so
(`the default for an AMD Radeon RX 9000 or RX 7700 XT card`). From 0.5.41 the Radeon RX 7700 XT
has a shorter list: the reconvergence and quad-control names, without `DynamicRenderingLocalRead`.

The list holds `DynamicRenderingLocalRead` since 0.5.17. Reports with AMD's driver 26.11.2 (issue
12, 2026-12-11): an RX 9060 XT and an RX 9070 reached the Home Screen and crashed soon after with
that feature; both stayed up and opened apps without it (the RX 9070 still stopped on some starts).
The noise in the picture is the same with and without it. An RX 6700 XT drew a black picture
without it, so older cards keep it.

From 0.5.34 the list also holds `ShaderMaximalReconvergence` and `ShaderQuadControl`, with the two
extensions that carry them. The same driver's shader compiler read address 0 while making a
graphics pipeline for iOS's glass-blur fragment shader on an RX 9070, and while making a compute
pipeline for its blur kernel on an RX 9070 XT, both at the same place in `amdvlk64.dll`. Those two
shaders share `SPV_KHR_maximal_reconvergence` and little else does; quad control requires it, so it
goes with it. On 2026-12-12 a reporter with an RX 9070 set the five names by hand and reached the
Home Screen, where 0.5.31 had crashed. Which of the three the driver mishandles is **not known**,
and no card of that family is here to narrow it down. Setting the variable replaces the list; this keeps everything:

```powershell
$env:VPHONE_VK_WITHHOLD = 'none'
```

From 0.5.33 the variable also takes one name that the `device enables` line does not print,
`GraphicsPipelineLibrary`: the phone's render pipelines are normally linked from graphics pipeline
libraries, which is fast, and with this name each one is made whole instead. A line in the log says
so. It is for the AMD reports in issue 12, where the emulator faults inside `amdvlk64.dll` while
the driver links such a pipeline; it is a way to find out whether linking is what breaks the phone,
not a fix.

```powershell
$env:VPHONE_VK_WITHHOLD = 'GraphicsPipelineLibrary'
```

Not checked here: any AMD card. On the NVIDIA test machine the phone starts as before without the
variable, with a name in it and with `none`. With `GraphicsPipelineLibrary` set there, ClassiCube's
world drew at 107 to 114 frames per second against 115 to 120 without it (2026-12-12, RTX 4080
SUPER, iPhone 16 with iOS 27.0.1).

Leaving out a feature that another one needs stops the start with
`MTLCreateSystemDefaultDevice(): the Vulkan runtime refused it`; take that name out again. Run on
2026-12-10 on the NVIDIA test machine: the line was written, and with
`AttachmentFeedbackLoopLayout` left out an iPhone 16 reached the Home Screen. It is a tool for a
report, not a setting to keep.

### Graphics trace: `REIMS_VGPU_TRACE`

For reports about graphics. The environment variable `REIMS_VGPU_TRACE`, set to a file name before the
phone is started, makes the graphics library write a timeline of its work to that file, one line per
event. When the emulator stops with a `reims-vgpu: fatal:` line, the last events before it are in the
file. It is off unless the variable is set.

```powershell
$env:REIMS_VGPU_TRACE = "$env:TEMP\vphone-trace.txt"
```

```powershell
& "$env:LOCALAPPDATA\Programs\vphone-windows\vphone.cmd"
```

**Help > Save logs for a report...** (since 0.5.11) puts the last 8 MB of that file into its ZIP as
`graphics-trace.txt` when the variable is set. If the emulator has already stopped, start the app
again from the same PowerShell window and choose the menu item before the phone overwrites the logs,
or attach the file yourself. Checked on 2026-12-10 on the NVIDIA test machine: 90 s of an iPhone 16
starting wrote 266 KB. Not checked: what the file holds after a device loss.

### A crash on purpose: `VPHONE_TEST_CRASH`

Since 0.5.29. `VPHONE_TEST_CRASH` set to a number of seconds makes one thread of the emulator
fault that long after the start, to try the crash record and the dump file
([troubleshooting](guide/troubleshooting.md#the-emulator-stopped-because-of-an-error)). The phone
is ended as by any crash, so use a phone whose state does not matter.

```powershell
$env:VPHONE_TEST_CRASH = '75'
```

Since 0.5.30 `VPHONE_TEST_CRASH_MAKING` set to a number `n` makes the n-th compute shader's
making fault instead, on the graphics library's own thread, to try the line that names the shader.
Since 0.5.31 it counts render pipelines as well as compute ones.

The launcher sets `VPHONE_CRASH_DIR` to the phone folder; the dump file goes there. To read a
record or a dump, with the emulator of the same release:

```powershell
python tools\crash-report.py qemu.err.log
```

## vphone-make.ps1

From a source checkout:

```powershell
.\app\vphone-make.ps1 -Destination FOLDER -RemoveDistro
```

| Option | Purpose |
|---|---|
| `-Destination FOLDER` | Empty Windows phone folder; default `%LOCALAPPDATA%\vphone-windows\phone` |
| `-Device MODEL` | `iPhone17,3` (iPhone 16, the default), `iPhone19,4` (iPhone Duo) or `iPad16,1` (iPad mini) |
| `-Reinstall` | Install iOS again on a blank disk from firmware that is already prepared; needs an empty destination |
| `-Smp N` | CPUs of the phone while it is made, 2 to 8. Without it: eight, or fewer when the PC has fewer performance cores or WSL fewer processors (from 0.5.14) |
| `-QuietMinutes N` | Minutes without a new log line after which the status says the step is quiet; default 45 |
| `-Log FILE` | Progress log; default `%LOCALAPPDATA%\vphone-windows\make.log` |
| `-WslFolder FOLDER` | Location of the new `vphone-make` environment; default `vphone-make-wsl` beside the destination |
| `-Tools FILE` | Local prebuilt tools archive; logs its SHA256 without enforcing published metadata |
| `-Build` | Compile tools instead of using the archive |
| `-Distro NAME` | Explicitly use an existing Ubuntu 25.04+ WSL2 distribution; otherwise create/reuse `vphone-make` |
| `-RemoveDistro` | Remove only the maker's own environment after successful copying; ignored with `-Distro` |

`VPHONE_RESTORE_TIMEOUT_SCALE=N` in the environment (a whole number from 1 to 100; from 0.5.51) makes the part that gets the graphics driver wait N times as long as a real
device needs for the phone to come back at each boot stage, instead of 10 times. It is for slow
PCs where that part stops with "Device did not reconnect in DFU or recovery mode". From 0.5.52,
with its WSL tools archive, every other restore in the creation waits as long too.

The prebuilt path requires Ubuntu 26.04 x86-64. Other supported environments
compile tools. See [Make a phone folder](guide/phone-folder.md) for disk space,
kernel modules and shared USB helpers.

For export, stop the phone first:

```powershell
.\vphone.cmd -VM FOLDER -Export FILE.zip
```

Import is available through **Open an exported phone...** on the first-start
page. Exports contain Apple software and personal data and must not be shared
or published. Second-PC use remains unverified.

## vphone-ctl.ps1

`-Button home`, `-Unlock`, `-Clock`, `-Screenshot f.jpg` and `-Stop` control the phone. `-Rpc <method> -Params '<json>'` calls a daemon method. `-Attend` and `-Bar` open the phone window; the launcher uses them.

```powershell
.\vphone-ctl.ps1 -Install APP.ipa -Launch BUNDLE_ID
```

With the phone running, this turns on OpenGL ES for a phone made before 0.5.32:

```powershell
.\vphone-ctl.ps1 -OpenGLES
```

Shut the phone down and start it again afterward. It keeps the original kernel on the phone
as `kernelcache.before-opengles`; there is no undo menu. A second run reports that it is
already on. See [Compatibility](compatibility.md#why-opengl-es-fails) for verification and limits.

## vphoned.py

```powershell
python vphoned.py install APP.ipa --launch BUNDLE_ID
```

```powershell
python vphoned.py location <lat> <lon>
```

```powershell
python vphoned.py top 8
```

```powershell
python vphoned.py methods
```

| Commands | Purpose |
|---|---|
| `button home`, `unlock`, `clock`, `screenshot f.jpg`, `shutdown` | Buttons, unlock, clock sync, screenshot and shutdown |
| `install APP.ipa [--launch BUNDLE_ID]` | Upload and install an unencrypted app, optionally launch it |
| `apps`, `uninstall BUNDLE_ID` | List or remove installed apps |
| `put LOCAL GUEST`, `get GUEST LOCAL` | Transfer files |
| `location LAT LON` | Turn Location Services on and set the location; answer apps' permission prompts on the phone |
| `top 8` | Sample the busiest iOS processes |
| `methods`, `rpc METHOD [JSON]` | Discover or call daemon methods |
| `services trimmed`, `services none` | Apply or undo the trimmed service profile; reboot for it to take effect |

The trimmed profile keeps Weather by default. See [Benchmarks](benchmarks.md) for its measurement conditions.

## QEMU control and tools

Battery state is set through QEMU's control socket: `qom-set /machine/battery charge 80` and `qom-set /machine/battery connected false`. Machine options `sound=off` and `audiodev=<id>` disable sound or choose a QEMU audio backend.

- [tools/bench.py](https://github.com/atomsprout/vphone-windows/blob/main/tools/bench.py): idle CPU, app launch and scrolling measurements; see [Benchmarks](benchmarks.md).
- [tools/live-ab.py](https://github.com/atomsprout/vphone-windows/blob/main/tools/live-ab.py): compare two ways of translating in one running phone.
- [tools/translation-test](https://github.com/atomsprout/vphone-windows/blob/main/tools/translation-test/run.sh): run random ARM64 code with translation options off and on and compare the results.
- [tools/thread-cpu.ps1](https://github.com/atomsprout/vphone-windows/blob/main/tools/thread-cpu.ps1): host CPU time by QEMU thread name.
- [tools/try-app.py](https://github.com/atomsprout/vphone-windows/blob/main/tools/try-app.py): install, open and observe an app.
- [tools/phone-ssh.py](https://github.com/atomsprout/vphone-windows/blob/main/tools/phone-ssh.py): reach a jailbroken phone's SSH server from the PC as `mobile`, or with `--root` as `root` (forwards `127.0.0.1:2222`, installs a key and pins the phone's host key); see [Jailbreak](guide/jailbreak.md#ssh).
- [tools/smoke.py](https://github.com/atomsprout/vphone-windows/blob/main/tools/smoke.py): start a phone, open Settings and Safari (or the apps given), shut it down from inside iOS, and report crash or refused lines in the log; exits 1 on a failure (from 0.5.37).
- [tools/crash-summary.py](https://github.com/atomsprout/vphone-windows/blob/main/tools/crash-summary.py): list or summarize crash reports. See [Compatibility](compatibility.md).
- [tools/crash-report.py](https://github.com/atomsprout/vphone-windows/blob/main/tools/crash-report.py): read an emulator crash record or dump file and name the emulator's own frames.

Client sources: [vphone-ctl.ps1](https://github.com/atomsprout/vphone-windows/blob/main/app/vphone-ctl.ps1), [vphoned.py](https://github.com/atomsprout/vphone-windows/blob/main/app/vphoned.py).
