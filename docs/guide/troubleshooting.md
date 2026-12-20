---
title: Troubleshooting
---

| What you see | What to do |
|---|---|
| "VM folder ... has no Disk.img" (or `nvram.bin`, `ecid`, `config.plist`) | The wrong folder was chosen, or the copy was incomplete. Run **Phones** from the Start menu, choose **Add a phone folder...** and pick the folder that contains those files. |
| "ecid does not hold an ECID", "gfx-res does not hold a screen size", "names a boot ROM that is not a plain file name" | A file in the phone folder holds something the launcher will not pass to QEMU. This happens with a phone imported from an export that someone edited. Import the phone again from a trusted export. |
| "The path of the phone folder has [ or ] in it" | Move or rename the phone folder so that its path has no square brackets. Windows PowerShell cannot write the emulator's log files to such a folder. |
| "Stopped in recovery mode: this phone cannot start iOS" | The phone's disk has no iOS that can start. See [recovery mode](#recovery-mode). |
| "The emulator stopped because of an error", or the window closes at once | See [the section below](#the-emulator-stopped-because-of-an-error). |
| "WSL did not create the Ubuntu environment vphone-make", or the maker's log says `WSL_E_DISTRO_NOT_FOUND` | Windows is usually waiting for a restart, or WSL is not completely installed. See [WSL did not create the environment](#wsl-did-not-create-the-environment). |
| The maker stops at once with "Failed to attach disk ... ext4.vhdx" and `ERROR_PATH_NOT_FOUND` | The folder of the build environment `vphone-make` was deleted or moved, but WSL still has it registered. From 0.5.50 the maker makes the environment again by itself. Until then, run `wsl --unregister vphone-make` in PowerShell, then click **Start** again. This removes nothing that still exists: the disk is already gone. |
| "already running" | An earlier phone is still running. Use Phone > Shut down, or `vphone.cmd -Stop`. |
| The phone's picture shows without its window (no frame, menus or bar) | The window's process was closed while the phone kept running. Start vphone-windows again: since 0.5.42 it opens a new window around the running phone. |
| The maker's status says "This step has written nothing for N minutes" | The log has had no new line for 45 minutes or more. Some steps are quiet for a long time (the restore writes nothing for about ten minutes at a time), so the maker does not stop them. If it stays like this for much longer, click **Cancel**, run `wsl --shutdown` in PowerShell and click **Start** again; the maker goes on from where it stopped. The maker also saved `make.report.txt` next to its log (the status line says where). It lists the running emulator and install processes with their CPU time; attach it to an [issue](https://github.com/atomsprout/vphone-windows/issues). A step that never ends while the guest uses most of its processors was reported in issue 28; the cause is not known. |
| The window stays black for more than a few minutes | Look at `qemu.err.log` and `serial.log` in the phone folder; **Help > Save logs for a report...** puts them in one ZIP for a report. A graphics card or driver without `VK_EXT_external_memory_host` is the usual cause. |
| `setup.sh` fails building `linux-apfs-rw` with "No targets specified and no makefile found" | Use this project's copy of vphone-linux. See [the section below](#setupsh-stops-with-no-targets-specified-and-no-makefile-found). |
| usbip is missing or does not work | Update this project's sources and rerun setup. See [usbip](#usbip-is-missing-or-does-not-work). |
| The first start, or any start, stays on the Apple logo far longer than it should, and `serial.log` has many lines like `tx_flush:1185: disk1 tx xid 3394 took 7539486 us to flush` | Up to 0.5.11: the phone had eight CPUs on a PC with fewer than eight performance cores (or fewer than eight cores, on a CPU without efficiency cores), for example the six of an i9-13900H. iOS then spends its time waiting; the drive is not the cause, although 0.5.11's status bar says it is. Fixed in 0.5.12, which gives the phone no more CPUs than such cores. In 0.5.11 and earlier, start with `-Smp 6` (your number of performance cores) from PowerShell: `& "$env:LOCALAPPDATA\Programs\vphone-windows\vphone.cmd" -Smp 6`. Measured on 2026-12-10 on the test machine held to six performance cores; see [Command line](../command-line.md#guest-cpus-and-cores). If it is still slow in 0.5.12, send the ZIP from **Help > Save logs for a report...**. |
| The window closes at once and `qemu.err.log` in the phone folder says "Insufficient system resources" | Windows has too little free memory for the phone (8 GB plus the emulator). Close other programs; `wsl --shutdown` gives back memory that WSL holds, and stops every running distribution. Since 0.5.31 the emulator uses more memory on PCs with 22 GB or more. Set `VPHONE_TB_SIZE=2048` before starting for the old buffer size; see [Command line](../command-line.md#translated-code-buffer-vphone_tb_size-and-vphone_tb_arena). |
| Restore hangs or says "Unable to send data to ASR" | Check for leftover USB helpers in other WSL distributions. See [restore failures](#restore-hangs-or-says-unable-to-send-data-to-asr). |
| Something about **Phone > Jailbreak**, Irisin, SSH or packages: a source shows as Unavailable, Settings stops opening, the ssh window closes at once | See [When something goes wrong](jailbreak.md#when-something-goes-wrong) on the Jailbreak page. The way back from almost anything is **Phone > Jailbreak > Remove...** |
| Anything else | Ask on [Discord](https://discord.gg/eGzEaP6TzR) or open an [issue](https://github.com/atomsprout/vphone-windows/issues), with those two log files. |

## The emulator stopped because of an error

Since 0.5.5 the app shows the error; before, the window only closed. The same text is at the end of
`qemu.err.log` in the phone folder. Many lines in that file that begin with `metal2vulkan:` are ordinary
notes and also appear when the phone works. The last lines count.

Since 0.5.29 a crash of the emulator itself (a fault in its own code or inside the graphics driver)
also leaves something. `qemu.err.log` gets lines that begin with `vphone: crash:`, and a file
`crash-<date>-<time>.dmp` is written into the phone folder. The next start keeps that log as
`qemu.err.crash.log`. **Help > Save logs for a report...** puts both into its ZIP, also after the
phone has been started again; attach that ZIP to the report. The dump holds the emulator's thread
stacks and the list of loaded modules: folder names from the PC and a small part of the emulator's
memory. Nothing is sent by itself. `tools/crash-report.py` in the repository reads both.
Since 0.5.30, when the fault is inside the graphics driver while it compiles a compute shader, a
line before the record, `metal2vulkan: an exception ... while the driver was making a compute
pipeline: function ...`, names the shader's function. It is a name and a few numbers, not the shader.

Since 0.5.37, a phone that crashed can be started in safe mode: the next start from a shortcut asks,
and the Start menu has **vphone-windows (safe mode)**. Safe mode leaves out the graphics features
that drivers have mishandled and is slower; it lasts for one start. If the phone runs in safe mode
and not without it, say so in the report. Details: [Safe mode](../command-line.md#safe-mode).

| The last line says | What it means |
|---|---|
| `display.buffer.null_contents` | A fault up to 0.5.4: memory at a low address, which Windows may hand out, was taken for an error. Install 0.5.5 or later. On older versions it happens when **High-entropy ASLR** is off in Windows Security under **App & browser control > Exploit protection settings**; its normal setting is on. |
| `MTLCreateSystemDefaultDevice(): the Vulkan runtime refused it` or `no such Metal device` | The graphics driver refused something the emulator needs. Since 0.5.5 the lines before it begin with `metal2vulkan: device creation:` and name the failed call. Update the graphics driver first. If that does not help, send those lines: [issue 6](https://github.com/atomsprout/vphone-windows/issues/6) collects such a case on an AMD Radeon 780M. It is not solved. |
| `replaceBackingWithRanges:readOnly:: the Vulkan runtime refused it: unsupported: ... HostMemory` | The graphics driver refused to use a part of the phone's memory directly; reported on AMD Radeon RX 9070 and 9070 XT ([issue 27](https://github.com/atomsprout/vphone-windows/issues/27)). Install 0.5.10 or later: on an AMD card such memory is copied instead. This was not tested on an AMD card. If it still stops, try `VPHONE_HOST_MEMORY=copy` ([command line](../command-line.md#graphics-memory-vphone_host_memory)) and send `qemu.err.log`. |
| `the Vulkan device was lost` | The graphics driver stopped answering; reported on the same AMD cards about 13 minutes into the first start ([issue 12](https://github.com/atomsprout/vphone-windows/issues/12)). With 0.5.10 one of them reported it one to two minutes after the start, in both `fallback` and `copy` modes, with a driver timeout shown by AMD's software. The cause is not known and there is no fix. Do not turn off Windows' GPU timeout (TDR): one PC froze. With 0.5.13 and [`VPHONE_PIXEL_INTERLOCK=0`](../command-line.md#pixel-interlock-vphone_pixel_interlock) a reporter's RX 9070 XT reached the Home Screen (2026-12-10); from 0.5.14 the launcher sets it by itself on a PC with AMD graphics only. The picture then still has blocks of red and cyan noise, which is open. A report that helps: start with [`REIMS_VGPU_TRACE`](../command-line.md#graphics-trace-reims_vgpu_trace) set, then attach the ZIP from **Help > Save logs for a report...** to the issue. |
| `Insufficient system resources` | Windows has too little free memory. See the table above. |

## WSL did not create the environment

The first step installs a separate Ubuntu named `vphone-make`. If a Windows feature that WSL needs was
missing, `wsl.exe` can switch it on, report success and install nothing until Windows is restarted.
One user [reported](https://github.com/atomsprout/vphone-windows/issues/9) the resulting `WSL_E_DISTRO_NOT_FOUND`; whether
this was the cause on that PC is not confirmed.

1. Restart Windows and click **Start** again.
2. If it fails again, run these in an administrator PowerShell, one after the other, and restart:

```powershell
wsl --install --no-distribution
```

```powershell
wsl --update
```

Since 0.5.5 the maker's log also contains what `wsl.exe` said. The version of the WSL program is not the
problem: the test PC has WSL 3.0.5, and distributions there are still listed as version 2 by `wsl -l -v`.

## Recovery mode

The window stays black and the status bar says **Stopped in recovery mode: this phone cannot start
iOS**. `serial.log` in the phone folder ends with `Entering recovery mode, starting command prompt`.
The phone's boot loader ran but found no iOS it could start. Waiting or starting again does not help.

An empty disk gives exactly this message, so the likely reason is that installing or changing iOS in
WSL did not finish. One user [reported](https://github.com/atomsprout/vphone-windows/issues/5) it after
a build that stopped part way and was resumed. The cause on that PC is not confirmed.

If the phone was made by the app (the **Make a phone folder** window) and its build environment is still there, iOS can
be installed again without downloading or preparing the firmware again:

1. Start **Phones** from the Start menu and choose **Make a phone...**.
2. Choose the same phone, and a new empty folder.
3. Tick **Install iOS again** and click **Start**.

The old folder is left alone; delete it when the new phone works. Nothing is carried over from it. If
the build environment was removed, make the phone again without the tick.

Since 0.5.3 the maker does this by itself when the step that changes iOS was interrupted, and it
checks before copying that the phone is set to start iOS by itself.

## `setup.sh` stops with "No targets specified and no makefile found"

The full output looks like this:

```text
==>  Building linux-apfs-rw for kernel 6.18.58.1-microsoft-standard-WSL2
make -C /lib/modules/6.18.58.1-microsoft-standard-WSL2/build M=...
make[1]: *** No targets specified and no makefile found.  Stop.
```

and `create-vm.sh` then reports `WARN missing: .../OpenAVB/OpenAVB.bin`,
`WARN missing: .../OpenSEP/OpenSEP.bin` and `ERROR step sanity failed`.

Cause: recent WSL kernels provide a `/lib/modules/<version>/build` directory that holds only
header files, with no Makefile. The original vphone-linux `setup.sh` sees that the directory
exists and tries to build the APFS module with it. Because `setup.sh` stops there, the boot
ROMs are never downloaded, which is what `create-vm.sh` complains about. Nothing on your system
is broken or missing.

Fix: use this project's copy of vphone-linux, which builds the module against Microsoft's kernel source when
that Makefile is absent. In the Ubuntu terminal:

```bash
git clone --depth 1 https://github.com/atomsprout/vphone-windows.git ~/vphone-windows-src
```

```bash
cd ~/vphone-windows-src/vphone-linux
```

```bash
./setup/setup.sh
```

Then run `./setup/create-vm.sh ... --no-first-boot` from this folder as in
[Make a phone folder](phone-folder.md#3-build-the-phone-create-vmsh). The tools are built again
in the new folder; the firmware in `~/.cache/vphone` is reused if you already downloaded it.

Update an older clone with `git pull` in `~/vphone-windows-src`, then run `./setup/setup.sh` again.

## usbip is missing or does not work

On clean Ubuntu, the old setup search did not follow the linux-tools directory symlink,
so it never found usbip and restore could not work. Update the sources with `git pull` and rerun setup.sh.
The fixed setup follows the link and checks that usbip works. If it reports no working
usbip, install the package it names and rerun setup:

```bash
sudo apt-get install linux-tools-generic
```

## Restore hangs or says "Unable to send data to ASR"

Leftover usbip-autoattach.sh or usbmuxd-32k helpers in another running WSL distribution
can take the phone's USB device. All WSL2 distributions share one network and kernel.
The 0.3.3 maker stops these helpers in every running distribution before creation and
before copying. Update the app and resume in the **Make a phone folder** window. For a manual
run, stop this project's helpers in every running distribution before retrying.

The setup tries restore up to three times. If the device reports failure, it stops that
attempt instead of waiting indefinitely. This error does not by itself prove that another
distribution was the cause.

## `create-vm.sh` stops at `prepare` with a GPU driver error

There are two forms.

**"On Linux, the cloudOS GPU driver cannot be extracted with a temporary VM yet. Pass
--gpu-driver-bundle ..."** Your vphone-linux checkout is too old: its `create-vm.sh` goes from
`firmware` straight to `prepare`. Current versions have a `gpu-driver` step in between that
extracts the driver from cloudOS (20-30 minutes, once). Clone this project's sources as shown in
the section above and run the same `create-vm.sh` command from it; finished steps and
downloaded firmware are reused.

**"The GPU driver at .../AppleParavirtGPUMetalIOGPUFamily.bundle is incomplete or invalid."**
The extracted driver folder is missing one of the three files it must hold
(`AppleParavirtGPUMetalIOGPUFamily`, `Info.plist`, `_CodeSignature/CodeResources`), for example
after an interrupted extraction. The step was still recorded as done, so re-running did not
repair it. The setup handles this since 2026-12-06: update and run the same command again.

```bash
cd ~/vphone-windows-src/vphone-linux
```

```bash
git pull
```

```bash
./setup/create-vm.sh --device iPhone17,3 --ios 27.0.1 --scale 2 --name ios27 --no-first-boot
```

It prints `the GPU driver is missing or incomplete: running the gpu-driver step again`, keeps
the old folder aside and extracts the driver again. The firmware does not need to be downloaded
again, whatever the error text says. This repair has been checked for syntax and its file test
only; it has not been run against a real incomplete driver. If the extraction ends with
`the driver read from the restored disk is incomplete`, report that output in an
[issue](https://github.com/atomsprout/vphone-windows/issues).

## Weather has no live data

Location Services are off in a fresh image, and the phone has no GPS. Choose **Phone > Set location...**, type a latitude and longitude, and answer Weather's permission prompt once. From 0.5.51 **Phone > Use this PC's location** takes the position Windows has for this PC instead. From a source checkout, `python app/vphoned.py location <lat> <lon>` does the same. See [Command line](../command-line.md).

![Weather with live data](../images/window-weather.png)

## Slow startup, quiet sound or blank camera

The first minutes after boot are slower because of iOS background activity. The [benchmarks](../benchmarks.md) document the measurement conditions; this remains slow compared with a real phone. Sound was raised four times in 0.5.7 (`VPHONE_SOUND_GAIN` changes it); how late it comes has not been measured. Camera opens but receives no frames yet.

## An app installs but does not work

Only unencrypted `.ipa` files work. From 0.5.32 tested OpenGL ES apps draw, with limits and Phira defects recorded in [Compatibility](../compatibility.md#why-opengl-es-fails). Consult that page before assuming an installation problem.

## An OpenGL ES app stays black or ends at once

On a phone made before 0.5.32, while it is running, choose **Phone > Turn on OpenGL ES...**
and answer Yes. Shut the phone down and start it again. A phone made with the 0.5.36 tools
archive or later gets the same change by itself at its first start (the window's status bar says
`OpenGL ES is on from the next start of this phone`); OpenGL ES works from its second start. See [Compatibility](../compatibility.md#why-opengl-es-fails) for
what was checked and what remains open.

## The maker stops with "the SSH ramdisk did not answer in 30 min"

With the tools archives of 0.5.32 to 0.5.35 this happened to every new phone: the kernel patch
that gives the phone OpenGL ES also went into the kernel the SSH ramdisk starts, and with it the
ramdisk never showed its USB device. The log shows `waiting for the next stage's device` in
`.runs-sshrd/usbip.log` and `USB init done` in the ramdisk's serial log. Install 0.5.36 or later
and run the maker again with the same choices: it prepares and patches the firmware again without
that key and installs iOS again. The firmware already downloaded is reused.

## The maker stops with "sending the SSH ramdisk to the phone failed"

The restore tools could not send the SSH ramdisk to the phone; the lines above the message show
the tools' own error, such as `Unable to send RestoreRamDisk component: Unable to upload data to
device` (issue 56). Before 0.5.52 the creation then waited 30 minutes for an SSH ramdisk that
never started. Continue the creation into the same folder. If it stops there again, report it with
the file the creation window names and, from the build environment,
`.runs-sshrd/boot-ramdisk.log` in the phone's folder there.

## The maker cannot create vphone-make

Update WSL with `wsl --update`; it must support `--name`. If WSL is missing, run
`wsl --install --no-distribution` in administrator PowerShell and restart.
You do not need to configure your own Ubuntu distribution. Allow 150 GiB free
on one drive for the default environment and phone destination.

## The maker stops with "Device did not disconnect. Possibly invalid iBSS"

Before 0.5.21 this could happen on some PCs every time, in the part that gets the graphics driver
or at the start of a restore, although the phone had switched to recovery mode: the restore code
misread the order of two USB events. 0.5.21 taught it that the phone arriving in recovery mode is
as good as it leaving DFU mode. From 0.5.35 the two waits around that switch also run to their
deadline instead of reading the phone's state after the first event of any kind, so an unrelated
device, or a wakeup with nothing changed, can no longer end the restore early. Update the app and
continue the creation.
If it still stops there, report it at [github.com/atomsprout/vphone-windows/issues](https://github.com/atomsprout/vphone-windows/issues) with the file the creation window names.

## The maker stops with "Device did not reconnect in DFU or recovery mode"

This is a different stop from the one above: the phone left DFU mode but did not come back in
recovery mode within the wait, 100 seconds by default. On a slow or old processor the emulated
start of iBSS can take longer than that (issue 58; not confirmed yet). From 0.5.51 the wait can be made longer in the part that gets the graphics driver, and from 0.5.52 in every restore of the creation. Close vphone-windows, open PowerShell, and set the wait:

```powershell
$env:VPHONE_RESTORE_TIMEOUT_SCALE = '40'
```

Then start vphone-windows from the same window, so that the maker inherits the setting:

```powershell
& "$env:LOCALAPPDATA\Programs\vphone-windows\vphone.cmd"
```

Continue the creation into the same folder. 40 makes the wait 400 seconds. The setting lasts
only for that window; see also [Command line](../command-line.md#vphone-makeps1). If it still stops
there, report it with the file the creation window names and, from the build environment,
`runs/gpu-recovery-*/restore.log` and `serial.log`.

## The maker cannot download ssh.tar.gz

The setting-up part needs one file from GitHub, 11.7 MB:

```text
https://github.com/verygenericname/sshtars/raw/9f9551a14a268148d920370635e9c1bce33bf49c/ssh.tar.gz
```

Its SHA-256 is `ddfa230acd2789c7e61ddb0d2ec3df9a6c741f2ddcab58fc1a826d278be1d74d`. If WSL cannot
reach GitHub on your network, get the file on the Windows side, check the SHA-256, and copy it into
the build environment, beside the firmware downloads. With the app's own environment that is:

```text
\\wsl.localhost\vphone-make\home\vphone\.cache\vphone\ssh.tar.gz
```

Then continue the creation. From 0.5.21 the maker looks there first, keeps its own download there,
and a new tools archive does not remove it. Before 0.5.21 the file had to be at
`~/vphone-wsl-tools/runs/sshramdisk/ssh.tar.gz` and was lost when the tools were unpacked again.

## Tools archive or APFS module errors

The downloaded archive is checked against `app/wsl-tools.txt` for SHA256 and
source commit. A checksum mismatch deletes that download; retry the maker.
`-Tools` selects a local archive and logs its hash, without enforcing the
published hash or commit. Use only an archive you trust. `-Build` compiles tools
instead. Setup builds a matching APFS module if the archive has none for the
running kernel. See [Make a phone folder](phone-folder.md).

## Export or import fails

Stop the phone before command-line `-Export`. Export needs a new ZIP filename;
import needs an empty folder and space for the uncompressed phone. Use an archive
made by **Phone > Export phone...**. Import checks ZIP checksums and required
phone files. Keep the original phone until the moved copy works. Second-PC use
remains unverified. Never share or publish exported phones.
