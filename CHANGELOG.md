# Changelog

## Unreleased

### Fixed

- The framed hamburger menu finishes closing its submenus before restoring the keyboard shortcuts.
- Phone, View and Help open on click in the framed hamburger menu so the pointer can cross other rows without switching submenus.
- The window restores its last normal size when reopened, limited to the available screen space.
- The iPhone 16 bezel and picture stay aligned when moved between monitors with different scaling.
- Fit to screen and Actual size set the zoom reference to 100%. The 75% and 50% presets resize relative to that reference.
- Returning from Classic view restores the themed iPhone 16 status bar.
- The iPhone 16 picture is clipped under the bezel and Dynamic Island to prevent flashes when the window regains focus.
- Resizing the iPhone 16 frame keeps the desktop covered while the picture window catches up.

## 0.5.55 — 2026-12-20

### Added

- An iPhone 16 opens in a device frame (pull request 60, from a contributor; issue 43). The
  frame is the CC0 iPhone 16 artwork from [OpenFrames](https://github.com/ethylene-glycol/openframes),
  shipped in `frames\iphone-16` with its licence and source. A rounded title bar above the phone
  shows the iOS version and **iPhone 16** and holds a menu button with **Phone**, **View** and
  **Help**; the status bar sits in a rounded bar below. Drag the title bar to move the window
  and the frame's edges to resize it. **View > Frame color** offers Black, Red, Pink, Teal,
  Ultramarine and White; **View > Classic window** goes back to the plain window and
  **View > iPhone 16 frame** returns. The bars and menus follow the Windows light or dark
  setting. Other models keep the plain window.

### Changed

- The window remembers its view, frame color and size in `%APPDATA%\vphone-windows\window.json`
  and opens at the saved size the next time the same model starts in the same view. The
  uninstaller removes the file.
- **Fit to screen** and **Actual size** each set the 100% reference shown in the status bar;
  **75%** and **50%** are fractions of the last one chosen.
- The "Version X is available" link sits in the middle of the status bar.

### Fixed

- In the pull request as sent, the framed window grew about 5% every time the picture turned,
  so a turn and back left it about 10% larger, and it grew once at start. It keeps its size now.
- In the pull request as sent, a size saved by one model was used for another, and closing an
  iPhone Duo saved the plain view as the iPhone 16's choice. The size is now kept per model and
  view, and only an iPhone 16 changes its view choice.
- The plain window places the emulator's picture without changing the stacking order again, as
  in 0.5.54.

### Checked

- 2026-12-20, NVIDIA test PC (i9-14900F, RTX 4080 SUPER, 32 GB), iPhone 16 (iOS 27.0.1): the
  framed window opened in Black; the picture sat in the frame's opening, clipped to its corners,
  with the frame stacked directly above it. **Rotate right** and **Rotate left** four times in a
  row: the window kept 748 × 1672 in portrait and 1516 × 904 in landscape. **Classic window** and
  back, and **Frame color > Teal**, redrew the window. A drag on the frame's right edge (sent as
  window messages) made the window smaller and the picture followed. **Game controls** loaded
  `Drive` (4 bindings) and turned off. After a restart the saved size (598 × 1369) and color
  (White) came back. An iPhone Duo (iOS 27.1) opened in the plain window with no black bars and
  ignored the iPhone 16's saved size.
- Idle CPU of the window in 60 s: 125 ms framed (0.5.54's plain window: 78 ms).
- Not checked: taps and drags with a real mouse in the framed window (the contributor reports
  that clicks reached iOS), several monitors with different scaling, and Intel or AMD graphics.

## 0.5.54 — 2026-12-20

### Changed

- The window, the launcher, the maker, phone transfer, `vphoned.py` and the tools under
  `tools/` do the same work with less CPU and memory (pull request 59, from a contributor). The
  window waits for replies from the emulator instead of checking for them every 30 ms, and asks
  iOS less often when nothing has changed; the launcher reads the PC's memory and graphics cards
  from Windows directly instead of through WMI; phone transfer checks a ZIP's checksums faster
  and skips the empty parts of `Disk.img` in larger steps. Measured on the NVIDIA test PC
  (i9-14900F, RTX 4080 SUPER, 32 GB) with an iPhone 16 (iOS 27.0.1), 2026-12-20: the window used
  78 ms of CPU in 60 s while the phone sat idle, 625 ms with 0.5.53.

### Fixed

- In the pull request as sent, the window never handled the emulator's replies, so rotation and
  Game controls would have said "Window controls are not connected". Fixed before the release.

### Checked

- 2026-12-20, NVIDIA test PC: a 64 GB iPhone 16 phone exported (429 s) and imported (136 s)
  with the new transfer code; the import's checksum check passed and the imported files are
  byte-identical to the originals. `tools/smoke.py` on the imported phone with Settings,
  Safari, Notes and Maps: PASS; iOS answered after 89 s. **Phone > Turn on OpenGL ES...** writes
  a kernel file byte-identical to 0.5.53's. The maker's step list gives the same results as
  0.5.53's on three saved maker logs, and its PC check the same text. The memory and graphics
  card read from Windows match WMI on this PC.
- Not checked by hand: the transfer window, the maker window and **Game controls** were not
  clicked through. The reply path Game controls use was checked with the rotate request the
  window sends at start.
- The installed 0.5.54, `tools/smoke.py` with Settings and Safari: PASS; iOS answered after 82 s.
- The emulator is 0.5.53's, and the maker keeps 0.5.52's WSL tools archive.

## 0.5.53 — 2026-12-20

### Fixed

- Flutter apps draw their gradients in colour instead of solid black: Block Drop's pieces and
  Grimoji's fire and rock tiles. Flutter's renderer reads a gradient's colour stops from a buffer
  that its shaders declare as one stop long and read past, as Metal allows; metal2vulkan bounded
  the buffer to that declared size, so every later stop read as zero. It no longer bounds a
  `device` buffer passed by reference. Checked on 2026-12-20 on the NVIDIA test PC with an
  iPhone 16 (iOS 27.0.1), Block Drop 1.0.82 and Grimoji 0.4.3; what was found is in the
  compatibility page. Whether this is also the cause of the purple blocks on an Intel Arc
  (issue 52) is not known.

### Checked

- The release emulator built from the new pin, `tools/smoke.py` on an iPhone 16 (iOS 27.0.1) on
  the NVIDIA test PC, 2026-12-20: PASS with Settings, Safari, Maps, Block Drop, Grimoji, Foxwick,
  the LÖVE template and PPSSPP. iOS answered after 87 s and shut down from inside in 11 s; no
  crash or refused line. A location prompt from Maps covered the later pictures; Block Drop and
  Grimoji were pictured again on their own and drew in colour.
- metal2vulkan's library tests in WSL: the changed test passes, and the same 320 tests fail with
  and without the change, all checks that need `spirv-val`, which that environment does not have.
- The installed 0.5.53 (its emulator the same file as above), `tools/smoke.py` with Settings,
  Safari and Block Drop: PASS; iOS answered after 77 s.
- The maker keeps 0.5.52's WSL tools archive: the change does not reach making a phone.

## 0.5.52 — 2026-12-20

### Fixed

- A new WSL tools archive, the first since 0.5.36, with two fixes for making a phone. When sending
  the SSH ramdisk to the phone fails ("Unable to send RestoreRamDisk component: Unable to upload
  data to device"), the creation now stops at once with the end of that log, instead of waiting
  30 minutes for SSH (issue 56). Every restore in the creation now takes
  `VPHONE_RESTORE_TIMEOUT_SCALE`, not only the step that gets the graphics driver (issue 58).
  The maker fetches the archive by itself. `vphone-linux/setup/test/sshrd-upload-fail.sh` runs the
  changed wait against a failed upload, an upload still running, and another error with the
  ramdisk up. The archive's QEMU is built from the same pins as the Windows emulator; the APFS
  modules for the four kernels other than the build's own are 0.5.36's, from the same APFS
  source.

### Checked

- An iPhone Duo (iOS 27.1) made from nothing with the new archive by the maker on the NVIDIA test
  PC, 2026-12-20, with `VPHONE_RESTORE_TIMEOUT_SCALE=12` and the firmware already downloaded: 1 h
  22 min for the WSL part, including the gpu-driver step, which was made to run by setting the
  driver extracted before aside (it took 6 min; the driver it got was the same, file for file).
  The maker's log said the restore tools wait 12 times as long. `tools/smoke.py` on the new phone
  with the release emulator: PASS. The first start reached the home screen after 776 s; Settings,
  Safari and Maps opened; iOS shut down from inside in 13 s; no crash or refused line. The
  failed ramdisk upload of issue 56 does not happen on this PC, so the new stop was run only
  with the test script.
- The installed 0.5.52, `tools/smoke.py` on an iPhone 16 (iOS 27.0.1) on the same PC: PASS. iOS
  answered after 94 s; Settings, Safari and Maps opened; iOS shut down from inside in 11 s; no
  crash or refused line. The emulator and graphics library are built from the same sources as
  0.5.43.

## 0.5.51 — 2026-12-20

### Added

- **Phone > Use this PC's location** turns Location Services on and sets the phone's position once
  to where Windows says this PC is (issue 57), for maps and navigation apps. Windows works the
  position out itself, usually from nearby Wi-Fi networks with Microsoft's location service; the
  app reads it only when the item is clicked and sends nothing anywhere. When Windows has location
  off, or does not let desktop apps use it, the status bar says which setting to turn on.
  Checked on 2026-12-20 on the test PC with an iPhone 16 (iOS 27.0.1): Windows gave a Wi-Fi
  position within about 115 m in under a second, and the phone's own location report afterwards
  was 0 m from it, marked simulated. The menu item's code was run in a worker set up as the
  window's, not clicked; the message for location turned off in Windows was not tried, and Maps
  was not looked at.

- `VPHONE_RESTORE_TIMEOUT_SCALE` set on Windows now reaches the WSL build environment: the part of
  the maker that gets the graphics driver waits that many times as long as a real device needs
  for the phone to come back at each boot stage, instead of 10. For slow PCs where that part
  stops with "Device did not reconnect in DFU or recovery mode" (issue 58, an old 6-core Xeon;
  whether the longer wait is enough there is not confirmed). The other restores in the creation
  keep 10 until the next WSL tools archive. Checked on 2026-12-20: the maker parses on Windows
  PowerShell 5.1, values outside 1 to 100 are refused with a message, and in the `vphone-make`
  environment an exported value reaches a script started the way the gpu-driver script is. A
  creation with the variable set was not run.

### Checked

- The installed 0.5.51, `tools/smoke.py` on an iPhone 16 (iOS 27.0.1) on the NVIDIA test PC,
  2026-12-20: PASS. iOS answered after 106 s; Settings, Safari and Maps opened; iOS shut down
  from inside in 13 s; no crash or refused line. The emulator and graphics library are built from
  the same sources as 0.5.43.

## 0.5.50 — 2026-12-17

The version number goes from 0.5.43 to 0.5.50 at the owner's request; there are no releases
0.5.44 to 0.5.49.

### Fixed

- The maker no longer stops at once with `Wsl/Service/CreateInstance/MountDisk/ERROR_PATH_NOT_FOUND`
  when the folder of its WSL environment `vphone-make` was deleted or moved: the environment
  stayed registered but its disk was gone. The maker now sees that the disk is missing, removes
  the registration and makes the environment again. Reported in issue 53. Checked on 2026-12-17 on
  the test PC with the maker's new check run against a small throwaway WSL environment whose
  registration pointed at a missing folder: it reported the missing disk and removed the
  registration, and the working `vphone-make` was left alone. A full make after deleting the
  real folder was not done.

### Documentation

- The compatibility page says what was found about ETPad's black walls and Phira's missing
  letters after about a day each; neither is fixed. It also lists nine free apps tried on
  2026-12-17 (Foxwick, Block Drop, Grimoji, a LÖVE template, PPSSPP 2.0.1, iSH, iTorrent, Delta,
  Aidoku): all installed, started and drew; Block Drop and Grimoji show some coloured shapes as
  solid black.

### Checked

- The installed 0.5.50, `tools/smoke.py` on an iPhone 16 (iOS 27.0.1) on the NVIDIA test PC,
  2026-12-17: PASS. iOS answered after 114 s; Settings, Safari and Foxwick opened; iOS shut down
  from inside in 9 s; no crash or refused line. The emulator and graphics library are built from
  the same sources as 0.5.43.

## 0.5.43 — 2026-12-15

### Changed

- A new phone gets the parts vphone-cli 2.20.0 puts inside the phone: vphoned, the launchd hook,
  SystemHook and the libraries beside them. Their hooks give tweak libraries signed with `ldid`
  the `CS_ADHOC` flag inside the phone, so tweaks load without **Phone > Jailbreak > Fix tweak
  signatures**. The maker downloads vphone-cli 2.20.0's release package (47 MB, from upstream's
  GitHub release page, checked against its SHA-256) once, and keeps the 2.17.1 parts beside the
  new ones in WSL. The boot ROMs stay 2.17.1's; the tools archive is unchanged. Phones made
  before keep their parts and still need **Fix tweak signatures**.
  Checked on 2026-12-15 on the test PC with a new iPhone 16 (iOS 27.0.1), made in 54 minutes:
  Irisin installed, the base system through vphoned's new `bootstrap.packages` (4 min 39 s),
  then ElleKit 1.2-3, PreferenceLoader 2.2.8, AltList 1.0.11 and Choicy 1.5.4 with `dpkg` as
  root. Their package scripts ran, the phone itself set `CS_ADHOC` on `libellekit.dylib`
  (CodeDirectory flags 0x0 in the package, 0x2 in the phone), Settings opened, the shell
  worked, no crash report was written, and Choicy's **Launch Without Tweaks** showed on a Home
  Screen icon after SpringBoard restarted. **Remove...** took 8 s and did not restart the phone.
  `tools/smoke.py` passed on the new phone.

## 0.5.42 — 2026-12-15

### Fixed

- A phone whose window was lost while iOS kept running gets its window back. When the window's
  process was killed (for example from Task Manager), the phone's picture stayed on the screen
  without a frame, menus or taskbar button, and starting vphone-windows again only said
  "already running". Now the launcher writes what the window needs to reach the phone to
  `%APPDATA%\vphone-windows\running.json` when the phone starts, and a later start (Start menu,
  shortcut or `vphone.cmd`) that finds that phone running without its window opens a new one
  around the picture. The window comes back upright and asks iOS for that side, as at a start.
  Checked on 2026-12-15 on the test PC with an iPhone 16 (iOS 27.0.1): the window process was
  killed, a new start opened a window that took the picture in, and iOS kept answering.
  A phone started by 0.5.41 or earlier has no such file and still gets "already running".

## 0.5.41 — 2026-12-15

### Fixed

- AMD Radeon RX 7700 XT (device 0x747e) is now made without `ShaderMaximalReconvergence`,
  `ShaderQuadControl` and the two extensions that carry them, the list its report used (the RX
  9000 cards also withhold `DynamicRenderingLocalRead`). The driver's shader compiler crashed in
  `amdvlk64.dll` while making a compute pipeline on that card (issue 49); the reporter confirmed
  the same list by hand reaches the Home Screen. The default path is not run on an AMD card here.
  From a contributor's pull request (#51, with atomsprout/metal2vulkan#5).
- `vphone.cmd -Stop` on a paused phone (**Phone > Pause**, Ctrl+P): it now resumes the phone over
  QEMU's control port before asking iOS to shut down, and pauses it again if that fails. Before,
  it waited 40 seconds for an answer that could not come and stopped nothing. It also returns
  exit code 0 on success. From a contributor's pull request (#50). Checked on 2026-12-15 on the
  test PC with an iPhone 16 (iOS 27.0.1): paused over QMP, `-Stop` shut it down in 10 s with exit
  code 0.

## 0.5.40 — 2026-12-13

### Added

- **Phone > Jailbreak > Fix tweak signatures** (and `vphone-ctl.ps1 -FixTweaks`): tweaks load.
  Package libraries signed with `ldid` have no CMS blob and no `CS_ADHOC` flag, and the phone's
  code signing kills any process that loads one from the jailbreak's folder ("CODESIGNING",
  "Invalid Page"). The item sets `CS_ADHOC` on such libraries and bundles in the jailbreak,
  writes each as a new file under the old name, and restarts SpringBoard. vphone-cli 2.20.0 does
  the same inside the phone; phones made here have 2.17.1's components. Checked on 2026-12-13 on
  an iPhone 16 with iOS 27.0.1: with ElleKit and Choicy installed, Settings was killed before and
  opened after, SSH worked, and Choicy's **Launch Without Tweaks** appeared in SpringBoard.
  Choicy's page in Settings did not. It has to be run after each install of a tweak. Not checked:
  a click on the menu item itself, tweaks installed through Irisin's queue, other tweaks.

### Changed

- The [Jailbreak](docs/guide/jailbreak.md) page: tweaks work after the new item. Its earlier
  reason for the crash (ElleKit changing code pages) was wrong; the cause is the missing flag.

## 0.5.39 — 2026-12-13

### Fixed

- **Phone > Jailbreak > Open SSH** after a new install of the base system. Each install makes new
  SSH host keys, and 0.5.38 had remembered the first one in the user's own `known_hosts`, so its
  window closed at once with "Host key verification failed". It now reads the phone's host key
  through the control service and writes it to `%USERPROFILE%\.ssh\vphone_known_hosts`, which
  `ssh` checks strictly. Checked on 2026-12-13: after a reinstall the window logged in, and a
  wrong key in that file was refused.

### Added

- `tools/phone-ssh.py --root`: the same key and host key setup for `root`, whose SSH login works
  with a key (`sudo` as `mobile` asks for a password that does not exist). As root, `apt` installs
  from the Stripe source with the keyring the base system has. It also pins the host key now.
- A [Jailbreak](docs/guide/jailbreak.md) page: what is installed and how, the steps, SSH, root,
  and what was checked on an iPhone 16 (iOS 27.0.1) and an iPhone Duo (iOS 27.1.0) on 2026-12-13.
  Daily use keeps a summary.

### Known

- Tweaks do not work. ElleKit, the injector they need, gets into every new process and iOS kills
  each with a code-signing fault: Settings does not open, the SSH server drops logins and package
  scripts cannot run. Seen on the iPhone 16 and the iPhone Duo. **Phone > Jailbreak > Remove...**
  undoes it without a restart (checked on the Duo).

## 0.5.38 — 2026-12-13

### Added

- **Phone > Jailbreak > Open SSH**: opens a window with `ssh` logged in to a jailbroken phone as
  `mobile`. It forwards a port on 127.0.0.1 (2222, or the next free one up to 2241) to the
  phone's port 22 through the emulator's QMP port, makes `%USERPROFILE%\.ssh\vphone_ed25519`
  if there is none and puts it into `mobile`'s `authorized_keys` through the control service.
  It needs the OwnGoal base system installed in Irisin and Windows' OpenSSH client. Checked on
  2026-12-13 on an iPhone 16 with iOS 27.0.1: the handler, run against the phone, opened an
  `ssh` window that logged in, and a second run reused the forward and the key. Not checked:
  clicking the menu item by hand.
- `tools/phone-ssh.py`: the same from a copy of the repository, without a window. It forwards
  `127.0.0.1:2222` to the phone's port 22 through the emulator's QMP port and puts a key into the
  `mobile` user's `authorized_keys` through the control service, then prints the `ssh` command.
  Daily use describes the base packages it needs. Checked on 2026-12-13 on an iPhone 16 with iOS
  27.0.1 and the OwnGoal base system: the key logged in, and a second run changed nothing.

## 0.5.37 — 2026-12-13

### Added

- **Safe mode.** `vphone.cmd -Safe`, and a Start menu shortcut **vphone-windows (safe mode)**,
  start a phone with every graphics feature a driver has been seen to mishandle left out, the
  pixel interlock off and the GPU working on copies of the phone's memory. The window's title
  begins `vphone-windows (safe mode)`. It changes nothing in the phone folder. It is slower, most of
  all in games. Checked on 2026-12-13 on the NVIDIA test machine (RTX 4080 SUPER) with an iPhone
  16 and iOS 27.0.1: iOS started, Settings and Safari opened, iOS shut down from inside, no crash
  line. No AMD or Intel card has been tried in safe mode.
- When the last start of a phone ended in a crash, starting it from a shortcut asks whether to
  start it in safe mode this time. Checked with a crash record planted in the log: the question
  came up, and Yes started the phone in safe mode.
- `tools/smoke.py`: starts a phone with the installed app (or a build of this checkout), waits for
  iOS and, on a first start, for its data, opens Settings and Safari or the apps given, takes
  pictures, reads the guest's frame rate, shuts iOS down from inside and checks the log for crash
  and refused lines. It writes `report.md` and `report.json` and exits with 1 on a failure. It is
  how 0.5.36 and this release were checked.

## 0.5.36 — 2026-12-13

### Changed

- The phone maker's usbmuxd moves from a 2025-12-06 commit to upstream's `78a75a3` (2026-11-25).
  Its fixes include one for a device that leaves while it is being set up, which is what the
  phone does each time it switches between DFU mode, recovery mode and the restore system over
  USB/IP; a failed receive now marks the device gone instead of stalling; and notifications are
  no longer sent for a device that has left. Built and its 32 KiB transfer size checked in WSL.
- linux-apfs-rw, the APFS driver the maker uses to change iOS's volumes, moves to our fork's new
  `vphone-windows` branch (`85d47e8`): 21 of upstream's 23 commits since our last pin, among them
  fixes for files left corrupt after macOS-style tail preallocation, for clones sharing one data
  stream, for a cached file name that differed from the one on disk, and for missing or existing
  extended attributes turning the volume read-only, plus checks against malformed images. Left
  out: upstream's flush of the disk on every transaction, which its author describes as a large
  slowdown, and the build fix that only that flush needed. The module was built for WSL's
  6.18.58.1 kernel.
- Making a phone works again. Since 0.5.32 the maker's kernel patch that gives the phone an
  OpenGL ES renderer (`kernel-cfw-paravirt_gles_renderer`) also went into the kernel the SSH ramdisk
  starts, and with it the ramdisk never showed its USB device: a new phone stopped with "the SSH
  ramdisk did not answer in 30 min". The maker now leaves the patch out, and the window puts the
  same key into the installed kernel at the phone's first start, as **Phone > Turn on OpenGL ES...**
  does; OpenGL ES works from the second start. Found on 2026-12-13 with an iPhone 16 (iOS 27.0.1,
  cloudOS 26.4): with the patch the ramdisk's device never appeared, twice; without it the phone
  was made, its first start reached the Home Screen and changed the kernel.
- The maker can prepare the firmware again after a patch step that did not finish. It kept the
  unfinished trees beside the new one, and `fw prepare` refuses to start while any folder there has
  "Restore" in its name, so the run stopped with "A restore tree already exists". They are now
  kept in WSL, in `.incomplete-trees` beside the phone's folder, and are not copied to Windows.
- Two fixes from vphone-cli after 2.17.1, ported into the maker by hand. Apps whose code is in
  Apple's trust cache and in ours keep Apple's flags, which development-signed apps need to launch
  (upstream `f086cada`). iOS 27 saves app snapshots, such as the cards of the app switcher, in an
  LZ4 compression that the phone's cloudOS 26 kernel cannot read; a new patch, on by default, has it
  use LZVN instead (upstream `e42f123d`). Neither has been seen to change anything on a phone here
  yet.
- When the graphics card's device is lost, the emulator's log now has the driver's own report of
  the fault, in lines that begin with `metal2vulkan: device lost:`, on a card whose driver offers
  one (`VK_EXT_device_fault`). `tools/crash-report.py` shows them. No device loss was produced to
  see one.
- The window keeps drawing after a failed swapchain remake (for example while minimized) instead of
  keeping its last frame for good, and makes no more swapchain calls once the device is lost
  (ported from upstream reims-vgpu). Not reproduced here.
- A fragment input marked both centre-sampled and flat is now read as flat, as Metal does (ported
  from upstream metal2vulkan). No app here is known to use it.

## 0.5.35 — 2026-12-13

### Fixed

- AMD Radeon cards under AMD's own Windows driver: iOS drew a black screen, and once that was
  fixed, Liquid Glass drew purple (the Settings search bar) with white crescents under the home
  screen's widgets. metal2vulkan now declares fragment colour outputs with 32-bit lanes and
  rounds `half` values without the 16-bit float-control modes on that driver. Measured by the
  contributor on a Radeon RX 5600 XT (RDNA1), driver 26.11.2, iPhone 16 with iOS 27.0.1: the
  home screen, Settings and the glass search bar draw as on other drivers, and
  `VPHONE_PIXEL_INTERLOCK` is not needed for it. That run used the 0.5.31 sources plus this
  change; other AMD GPUs were not run, and no AMD card was run here. The Radeon RX 9000 cards
  use the same driver, so they take both workarounds too, on top of 0.5.34's withheld features;
  that pairing is unmeasured. App icons rendered while the screen was black stay wrong in iOS's
  icon cache until it is rebuilt.
  ([metal2vulkan#4](https://github.com/atomsprout/metal2vulkan/pull/4))
- The maker's restore no longer reads the phone's state after the first device event of any kind
  while it waits for the phone to switch out of DFU mode. idevicerestore signals one condition for
  every device event, and both waits in `dfu_enter_recovery` took a single wait and then read
  `client->mode`, so an unrelated device, or a wakeup with nothing changed, could end the restore
  with "Device did not disconnect. Possibly invalid iBSS" while the switch was under way. They now
  loop until the phone is gone or back, or the deadline passes. This completes the fix of
  [issue 38](https://github.com/atomsprout/vphone-windows/issues/38): 0.5.21 taught the first wait
  that an arrival in recovery mode counts as gone and back, which covered the order that reporter
  saw, but left the single wait itself in place.
  `vphone-linux/setup/test/dfu-enter-recovery-wait.sh` is new and checks both: that the edits
  produce the looping waits, and that the loop answers five event orders where the single wait got
  two of them wrong. It reaches users only with a rebuilt WSL tools archive.

## 0.5.34 — 2026-12-12

### Fixed

- AMD's Radeon RX 9000 cards are now made without `ShaderMaximalReconvergence` and
  `ShaderQuadControl` as well, and without the two extensions that carry them, unless
  `VPHONE_VK_WITHHOLD` says otherwise. In
  [issue 12](https://github.com/atomsprout/vphone-windows/issues/12) that driver's shader compiler
  read address 0 while making a graphics pipeline for iOS's glass-blur fragment shader on an
  RX 9070, and while making a compute pipeline for its blur kernel on an RX 9070 XT, both at the
  same place in `amdvlk64.dll`. The two shaders share `SPV_KHR_maximal_reconvergence`, which little
  else uses. On 2026-12-12 a reporter with an RX 9070 set those names by hand and reached iOS's
  Home Screen, where 0.5.31 had crashed. **Not known**: which of the three the driver mishandles,
  and whether it holds for longer use or for the other cards in the family; no card of that family
  is here. On the NVIDIA test PC nothing changes: the list is only for device IDs 0x75xx.

## 0.5.33 — 2026-12-12

### Added

- `VPHONE_VK_WITHHOLD` takes one more name, `GraphicsPipelineLibrary`: the render pipelines are
  then made whole instead of linked from graphics pipeline libraries, and a line in the log says
  so. For the AMD reports in
  [issue 12](https://github.com/atomsprout/vphone-windows/issues/12), where the emulator faults
  inside `amdvlk64.dll` while the driver links such a pipeline on a Radeon RX 9000 card with
  driver 26.11.2. This is a way to find out whether linking is what breaks those PCs, not a fix.
  On the NVIDIA test PC with the name set, ClassiCube's world drew at 107 to 114 frames per second
  against 115 to 120 without it. **Not checked**: any AMD card.
- `VPHONE_LARGE_PAGES=1` asks for the translated-code buffer in large pages (2 MiB), so that the
  processor needs far fewer address translations to run translated code. From a reader's
  suggestion. Off by default. Windows gives large pages only to an account that holds the "Lock
  pages in memory" right, holds the whole buffer in physical memory for the session and may fail
  when memory is fragmented; every failure falls back to the ordinary buffer and says why in
  `qemu.err.log`. Such a buffer has no guard pages between the code regions. **Unmeasured**: the
  test PC's account does not hold that right, so only the fallback was exercised here. See
  [the command line](docs/command-line.md).

## 0.5.32 — 2026-12-12

### Added

- OpenGL ES apps now draw. The rebuilt WSL tools archive fixes the kernel patch that adds
  `IOGLESBundleName = AppleMetalGLRenderer` to the paravirtual GPU's driver entry. Its last
  check used Foundation to parse the property list, which fails on Linux: the patch was
  silently dropped while `PatchReceipt.plist` still listed it. The check now compares bytes.
  In WSL, on an iPhone 16 folder made with 0.5.30 (iOS 27.0.1), the firmware-patch step
  reports 255 patches instead of 254; its kernel matches byte for byte the hand-changed one
  that starts and gives apps OpenGL ES contexts. Making a new phone from start to finish
  with the new archive is not verified.
- Phones made before 0.5.32 need **Phone > Turn on OpenGL ES...** once, while the phone is
  running, then a shutdown and a new start. Nothing changes unless chosen. After a Yes/No
  question titled **OpenGL ES**, it downloads the installed kernel through the control
  service, adds the key without changing the file size, uploads under another name, reads
  it back and compares SHA-256, keeps the original as `kernelcache.before-opengles` on the
  phone, and swaps in the new kernel. Status: **OpenGL ES is on from the next start of this
  phone**, or **OpenGL ES is already on in this phone**. The command-line form is
  `vphone-ctl.ps1 -OpenGLES`. On 2026-12-12, on the test PC below, this form took under a
  minute for the 43 MB kernel on a throw-away iPhone 16 (iOS 27.0.1, made with 0.5.30).
  After the next start `-[EAGLContext initWithAPI:]` succeeded for OpenGL ES 1, 2 and 3;
  a second run reported already on. The menu itself was not clicked; it calls the same
  function. There is no undo menu; the original kernel stays on the phone.
- metal2vulkan (`0e33e3d`) takes Apple's OpenGL ES renderer's shaders: languages
  `OpenGL ES GLSL` (ES 2/3) and `OpenGL ES Program` (ES 1 fixed function), two compile
  options, `mad` and `mod`, GLSL fragment discard, and interpolation marks on vertex outputs.
  It also builds the renderer's depth texture, read through a channel mapping and rendered
  to, when every stored channel maps to itself.
- App checks on 2026-12-12 with the emulator build in 0.5.32: Intel Core i9-14900F,
  NVIDIA RTX 4080 SUPER, 32 GB, Windows 11; throw-away iPhone 16, iOS 27.0.1, with the key
  added. ClassiCube 1.3.9 opens a generated Singleplayer world at 115 to 120 frames/s and
  dragging turns the view. PPSSPP 1.20.4 opens its OpenGL ES main menu without a setting;
  VCMI 1.7.5 draws its language page; Delta 1.6 stays on Games / No Games; iDOS 2.1 draws
  its DOS prompt. Phira 0.6.7 draws its home screen and accepts touch, but letters are missing
  or wrong and the login panel leaves trails as it slides; the cause is open. Each app was
  watched for 30 seconds to a few minutes. No game was run in PPSSPP or Delta, nothing was
  typed in iDOS, nothing beyond VCMI's first screen or Phira's home and login screens was
  tried. ClassiCube building, multiplayer, sound and longer play were not tried. No AMD or
  Intel GPU, iPad, iPhone Duo or other iOS version was tried. See
  [Compatibility](docs/compatibility.md#why-opengl-es-fails) for results and limits.

## 0.5.31 — 2026-12-12

### Changed

- Translated code stays longer in the emulator (QEMU fork). Measured on 2026-12-11 with
  installed 0.5.30, an iPhone 16 test phone, Intel Core i9-14900F, NVIDIA RTX 4080 SUPER,
  32 GB and eight guest CPUs: opening an app for the first time translated 0.5 to 0.7 million
  blocks, about 480 to 590 MB. The 2 GiB buffer was the largest QEMU allowed on x86-64,
  limited by the reach of a direct jump. When full, QEMU drops every translation and starts
  again. It filled twice during boot and six times in 24 launches: Settings, Safari, Notes,
  Calendar, Maps, Photos, Clock and Weather, three rounds. Clock appeared after 5.2 s when
  0.83 million blocks had to be made again, against 3.6 s without that work. With translations
  in place, opening Settings again translated 635 blocks instead of 207,000.
- Each block's 320-byte record now has memory of its own, outside the code buffer. An average
  block's code is about 530 bytes; a block took about 870 bytes of the buffer before and about
  555 after. In the same test with 2 GiB, drops in 24 launches fell from six to two.
  `VPHONE_TB_ARENA=0` turns this off.
- The buffer can exceed 2 GiB. A jump between blocks too far apart for a direct jump uses an
  indirect jump placed after it: 14 more bytes per block exit, only with a buffer larger than
  2 GiB. The launcher chooses 8 GB on PCs with 60 GB of memory or more, 6 GB with 30 GB or more,
  4 GB with 22 GB or more, otherwise 2 GB as before. `VPHONE_TB_SIZE` sets the size by hand in
  MiB, from 1024 to 16384. The same test with 8 GiB had no drop during boot or the 24 launches;
  the buffer held 4.2 GB at the end.
- Cost: the buffer uses memory on top of the phone's. After that test the emulator's private
  memory was 13.4 GB with 8 GiB, against about 4.8 GB right after boot with 2 GiB.
- This does not change launch time when translations are in place. Median "app appears" in
  round three was 3.47 s with 0.5.30, 3.19 s with records moved out and 2 GiB, and 3.23 s with
  8 GiB. These were single runs on different starts; the differences are within what one run
  shows. On the same test PC, osu! drew 66 frames per second (median of 20 s) with the new
  emulator, against 63 to 65 before. The gain is avoiding launches after a drop, or having
  fewer of them on PCs with less memory. See [benchmarks](docs/benchmarks.md#the-translated-code-buffer).
- **Not checked**: any other PC; PCs with 16 GB (they keep 2 GiB and get only the records moved
  out); a session of several hours.

### Added

- The crash record names render shaders too (metal2vulkan fork). With 0.5.30 the Radeon RX 9070
  reporter in [issue 12](https://github.com/atomsprout/vphone-windows/issues/12) started with
  `VPHONE_VK_WITHHOLD='DynamicRenderingLocalRead,SubgroupSizeControl,ComputeFullSubgroups'`.
  The phone stayed up longer, then ended at the same place in AMD's driver
  (`amdvlk64.dll+0x2295cb4`), under `vkCreateGraphicsPipelines`, which had no shader line.
  Now the line reads `metal2vulkan: an exception ... while the driver was making a graphics
  pipeline: vertex function ... and fragment ..., variant ..., topology ..., linked from
  libraries` (or `made whole`). Checked on the NVIDIA test PC above with
  `VPHONE_TEST_CRASH_MAKING=40`, which now counts render pipelines as well as compute ones.
  **Not checked**: an AMD card.

## 0.5.30 — 2026-12-11

### Added

- The crash record names the shader. The first crash file from a Radeon RX 9070
  ([issue 12](https://github.com/atomsprout/vphone-windows/issues/12), sent with 0.5.29) showed where the emulator ends: a read of
  address 0 inside AMD's driver, 17 frames deep, while it compiles one compute shader for us
  (`vkCreateComputePipelines` on a `metal2vulkan-pipelines` thread). It did not say which
  shader. Now, when a thread faults while a driver compiles a compute shader, `qemu.err.log`
  gets one more line before the record: `metal2vulkan: an exception ... while the driver was
  making a compute pipeline: function ...`, with the Metal function's name and a few numbers.
  It is text only; no shader leaves the PC. `tools/crash-report.py` shows the line.
- `VPHONE_TEST_CRASH_MAKING=<n>` makes the n-th compute shader's making fault on purpose.

### Changed

- A new WSL tools archive, the first since 0.5.21. It carries the fix from
  [pull request 37](https://github.com/atomsprout/vphone-windows/pull/37): while iOS is installed, the helper that attaches the
  phone's USB device to WSL no longer takes any other imported USB device for the phone. The fix
  was in the scripts since 0.5.21, but the archive the maker fetches did not have it.

### Fixed

- The maker's last step, the copy to Windows, stopped with `cp: cannot create special file
  ... vusb.sock: Operation not supported` when a helper had left its socket in the phone's
  folder in WSL. Seen here after `-Reinstall`. Leftover sockets and pipes are removed before
  the copy.

### Verified

On the test machine (Intel Core i9-14900F, NVIDIA RTX 4080 SUPER, 32 GB, Windows 11), 2026-12-11:

- With `VPHONE_TEST_CRASH_MAKING=5`, with the built and with the installed emulator, the log
  had the line with the function's name (`narrow_blur_15_compute`) before the crash record, and
  the dump was written. An ordinary start after it had no such line and no crash line.
- The archive was built in WSL from this repository at the commit in `app/wsl-tools.txt` and
  packed with `setup/prebuilt.sh`; its list was searched for firmware and disk images, none.
- `vphone-make.ps1 -Reinstall -Tools <the new archive>` installed iOS 27.0.1 again for an
  iPhone 16 on a blank disk: step 5 took 58 min 55 s, with the USB attachment done by the new
  script. The copy then failed as described under Fixed; with the fix the same phone was
  copied, started with the installed 0.5.30, finished its first start and opened Settings.
- App tests `crash-files`, `runspace-functions`, `shell-controls`, `installer-files` pass.
- **Not checked**: the new line on an AMD card, which is its purpose; a whole creation from
  nothing (firmware download and preparation) with the new archive; the maker's download of
  the archive from the release, as the test used the local file; the case pull request 37 is
  about, a second USB device imported into WSL. One start of the test phone right after a
  crash made on purpose reached the Lock Screen without its control service answering; the
  start after it was normal.

## 0.5.29 — 2026-12-11

### Added

- A crash of the emulator leaves a record and a dump file. Before, when a fault inside the
  emulator or inside a graphics driver ended it, the window closed and `qemu.err.log` said
  nothing; a reporter's Radeon RX 9070 ends that way about 70 seconds after a start
  ([issue 12](https://github.com/atomsprout/vphone-windows/issues/12)). Now:
  - `qemu.err.log` gets lines that begin with `vphone: crash:`: the exception, the module and
    offset where it happened, the thread's name and the call stack as module and offset.
  - A small dump file, `crash-<date>-<time>.dmp`, is written into the phone folder with Windows'
    own `dbghelp.dll`: the threads' stacks and the list of loaded modules, about 0.6 MB on the
    test machine. The three newest are kept.
  - The next start keeps the crashed run's log as `qemu.err.crash.log`, because `qemu.err.log`
    is written anew at each start.
  - The window's error message names the exception and says that a crash file was saved.
    **Help > Save logs for a report...** puts `qemu.err.crash.log` and the newest dump into its
    ZIP. Its message now says that the ZIP can hold a small part of the emulator's memory.
    Nothing is sent by itself.
- `tools/crash-report.py` reads a log's crash record or a dump file and names the functions and
  source lines of the frames in the emulator's own code. Frames in a driver stay module and
  offset. The released emulator keeps its debug information, so each release can be read.
- `VPHONE_TEST_CRASH=<seconds>` makes one thread of the emulator fault on purpose, to try all of
  this. See the Command line page.

### Verified

On the test machine (Intel Core i9-14900F, NVIDIA RTX 4080 SUPER, 32 GB, Windows 11), 2026-12-11,
iPhone 16:

- With `VPHONE_TEST_CRASH=75` the emulator ended after about 80 seconds. The log had the record
  (exception 0xc0000005, a write to address 0, the thread "vphone-test-crash", four frames) and a
  dump of 621,797 bytes was in the phone folder.
- `tools/crash-report.py` named both emulator frames with file and line from the log, and the
  faulting address from the dump, with the versions of the graphics driver's modules.
- The next, ordinary start kept the log as `qemu.err.crash.log`, reached the control service in
  92 s, opened Settings and shut down cleanly; no crash line and no fatal line.
- A new test, `app/tests/crash-files.ps1`: the reason the window shows comes from the record, and
  the logs ZIP has the crashed run's log and only the newest dump.
- **Not checked**: a real crash inside a graphics driver (there is no AMD card here), so whether
  the stack can be walked through AMD's driver is not known; the window's message seen by eye;
  the Save logs menu item clicked by hand; a crash on a thread that has run out of stack.

## 0.5.28 — 2026-12-11

### Added

- **View > Rotate left** and **Rotate right** (Ctrl+Left, Ctrl+Right) now also tell iOS that the
  device was turned, so the screen is laid out for the new side as on a real device: an iPad mini's
  Home Screen and apps go to landscape. Before, only the picture was turned and iOS stayed in
  portrait. An app that keeps one orientation stays as it is, as on a real device (an iPhone's
  Home Screen stays upright to the phone). The iPhone Duo is not changed: its Rotate items turn
  only the picture, as before.
- iOS keeps the side the device was last turned to across a shutdown, and the window starts
  upright, so the app brings iOS to the window's side when iOS first answers after a start.

### Verified

On the test machine (Intel Core i9-14900F, NVIDIA RTX 4080 SUPER, 32 GB, Windows 11), 2026-12-11,
on an iPad mini with iPadOS 27.0.1:

- Asked through the control service (`display.rotation`), the iPad turned both ways: the Home
  Screen was laid out in landscape with its widgets in one row, Safari opened in landscape, and
  it turned back to portrait.
- The emulator's own picture stays in the panel's portrait shape with the landscape screen drawn
  a quarter turn to the left in it, so the window's quarter turn to the right shows it upright:
  seen in a picture saved from the emulator.
- The app's tests pass.
- **Not done**: clicking the two menu items in the window. The menu's code sends the same turn
  to the window as before and the same request to iOS as above, but the click itself was not
  made. Also not tried: an iPhone 16 with this, taps in a turned iPad window, and the upside-down
  position.

## 0.5.27 — 2026-12-11

### Fixed

- On an Intel graphics card the graphics library now works on copies of the phone's memory by
  default (`VPHONE_HOST_MEMORY`'s `copy`). On an Intel Arc A770 the emulator stopped at the first
  start with `newTextureWithDescriptor:iosurface:plane:: ... the Vulkan device was lost`; the
  reporter's comparison on 0.5.21 showed that it stopped every time without `copy` and reached the
  Home Screen every time with it
  ([issue 40](https://github.com/atomsprout/vphone-windows/issues/40)). An Arc 140T report has the
  same line. `VPHONE_HOST_MEMORY=import` gives the earlier behaviour. `qemu.err.log` then has the
  line `metal2vulkan: host memory mode Copy (the default for an Intel device)`.

### Verified

On the test machine (Intel Core i9-14900F, NVIDIA RTX 4080 SUPER, 32 GB, Windows 11), 2026-12-11:

- The NVIDIA card is not changed by this: iPhone 16 with the rebuilt emulator reached the control
  service in 100 s, Settings opened, clean shutdown, no fatal line and no host memory line in the
  log.
- **Not run on an Intel card**: there is none here. The new default rests on the reporter's
  comparison on one Arc A770. `copy` itself was run on the NVIDIA card in 0.5.10. Not known: other
  Intel cards and integrated graphics, and the speed of `copy` on them.

## 0.5.26 — 2026-12-11

### Fixed

- A phone that restarts itself comes back. Before, after a restart asked for from inside iOS
  the window stayed and iOS never started again. The boot ROM keeps its variables in the
  phone's memory and counts on that memory being empty at start, as it is on a Mac, where a
  restarted virtual phone gets new memory. Here the memory still held the last run, and the ROM
  stopped before its first line of output. The emulator now clears the phone's memory on a
  restart.
  Checked on the test machine, 2026-12-11, iPhone 16 with iOS 27.0.1, 0.5.26's emulator: a
  reset asked of the emulator, then two restarts asked of iOS through the control service;
  each time the control service answered again 54 to 57 seconds later, the Home Screen and
  Settings were drawn, and after the last one frames reached the window as before the restart
  (frame statistics; the window itself could not be looked at, the PC's screen was off), 0
  fatal lines. The installed 0.5.26 then did one more restart from iOS: back in 61 seconds,
  Home Screen drawn, 0 fatal lines. Not checked: a restart during a restore or an update, an iPhone Duo or iPad
  mini, an AMD or Intel card.
- **Phone > Jailbreak > Remove...** no longer asks for a shutdown and start afterwards; the
  guide said so only because of the restart problem.

## 0.5.25 — 2026-12-11

### Added

- **Phone > Jailbreak**, with **Install Irisin...** and **Remove...**. The phone's control
  service (from vphone-cli) carries a bootstrap; a user pointed out that it works on phones made
  here, and the app had no way to call it. Install asks first, then puts the Irisin package
  manager and a root folder for its packages on the phone ("roothide" layout) and opens Irisin.
  Remove asks, then takes both away; shut the phone down and start it afterwards. Nothing is
  installed unless you choose it. [Daily use](docs/guide/daily-use.md#jailbreak) has the limits.
  Checked on the test machine, 2026-12-11, iPhone 16 with iOS 27.0.1: installed in 5 to 10
  seconds, Irisin 5.1.8 showed its welcome page, it was there after a shutdown and start, and
  the two menu actions' code ran remove, remove again, install, install again against the
  running phone with the right message each time. The installed 0.5.25 started that phone
  (Home Screen in 82 s, 0 fatal lines), and the submenu was built from the installed file's
  code with its two items. Not checked: the menu clicked by hand (the window's menu cannot be
  driven by a script), a
  source or package in Irisin, SSH, tweaks, the Duo and the iPad, and what the bootstrap
  fetches from the network.

### Known

- A phone that restarts itself does not come back: after the control service's own removal
  with its restart, the phone's log ended at "system reset", the emulator kept running and iOS
  did not start again (waited 10 minutes). The menu's removal asks for no restart for that
  reason. Shut down and start instead of restarting.

### Fixed

- **A USB device imported from another PC no longer holds up a creation.** While iOS is
  installed, the phone's USB device is attached again at each stage. The script that does this
  waited as long as any imported USB device was attached, so one from another host (for example
  through usbipd) stopped it for good. It now looks for the phone's own device. An attached
  device whose origin WSL cannot name still counts as the phone's, as before, and attaching
  that keeps failing is written to the log. From a contributor's pull request (37). It takes
  effect with the next WSL tools archive; the one 0.5.21 to 0.5.26 fetch does not have it.
  Checked on the test machine, 2026-12-11: the script's own test passes (after a fix to the
  test, whose variable the script's function hid) and fails when the match is loosened; with
  the new script the start of a restore ran twice on a scratch device and got as far as with
  the old one (iBSS, nonce, iBEC, the restore ramdisk being sent), the device attached at each
  of the three stages. A device imported from another host was not there to test with, and no
  whole creation was run.

## 0.5.24 — 2026-12-11

Nothing in the emulator changed: it is the one 0.5.23 has.

### Changed

- The first page's buttons read **Make an iPhone 16**, **Make an iPhone Duo**, **Make an iPad
  mini** from left to right. They were in the opposite order. Checked on the installed 0.5.24:
  the first page opened with no phone listed, and the buttons' places on the screen read from
  the window. The same build started an iPhone 16 (Home Screen in 80 s, 0 fatal lines).

### For AMD Radeon RX 9000 cards: one more thing to try

The noise in the picture is not fixed. A log from an RX 9060 XT (driver 26.11.2) with 0.5.17's
default has no error line up to its end, for the noise or for the crash, so it does not say
what is wrong. One more feature can be left out, to see whether the noise changes. In
PowerShell:

```powershell
$env:VPHONE_VK_WITHHOLD = 'DynamicRenderingLocalRead AttachmentFeedbackLoopLayout ExtAttachmentFeedbackLoopLayout'
```

```powershell
& "$env:LOCALAPPDATA\Programs\vphone-windows\vphone.cmd"
```

On the NVIDIA test machine, with the pixel interlock off as on AMD, the phone started that way
(Home Screen in 75 s) and the lock screen and Settings were drawn right, with 0 refused
pipelines and 0 fatal lines. It was not run on an AMD card. Noise that is gone, the same or
different is each an answer worth reporting in issue 12.

### Measured

- What stops the remaining apps of the compatibility list, looked at with 0.5.23: VCMI's launcher
  logs that its OpenGL ES context cannot be made current. PPSSPP aborts on its first start with
  "Failed to create EAGLContext", then falls back to Vulkan by itself: every second start shows
  its main menu (four starts: abort, menu, abort, menu). With Backend set to Vulkan in PPSSPP's
  own Graphics settings, three starts in a row showed the menu. No game was run. Nothing was
  changed in the app for this. [Compatibility](docs/compatibility.md) has the corrected table.
- The iPad mini with the installed 0.5.23: Home Screen 88 s after the start, and DevilutionX
  draws there too (without a data file its "Data File Error" box, with the shareware data its main menu and a new game), 0
  fatal lines. The game stays upright there, in a band across the middle of the screen.
- DevilutionX on the iPhone 16 with the installed 0.5.23 and the shareware data: taps go through
  its menus into a new game, and the town is drawn at 55 to 64 frames a second on the test PC
  (25 s, one second at 39). Holding the on-screen stick walks the character. Fighting and sound
  were not tried.
- The iPhone Duo with the installed 0.5.23: Home Screen 128 s after the start, RetroArch
  installed and alive after 40 s, 0 refused pipelines, 0 fatal lines. Folding was not tried.
- Delta's log up to its crash has no line about OpenGL ES; why its view cannot be made is still
  not known.

## 0.5.23 — 2026-12-11

### Fixed

- **DevilutionX draws.** Its screen stayed black. It draws with SDL2's Metal renderer, whose own
  shaders were built for iOS 9. iOS brings such a shader up to today's form before the graphics
  device gets it, and marks the texture call with a value (access 4) the host's translator did
  not know: it refused the pipeline, and the app drew nothing. The translator takes that value
  now. Other apps that draw with SDL2's Metal renderer were stopped by the same thing; only
  DevilutionX was tried. [Compatibility](docs/compatibility.md) has the details.
- The translator's command-line tool reads a shader library whose entries state no size, as
  SDL2's own does. The phone was not affected by this.

### Changed

- The emulator is new (the graphics translator changed); the WSL tools archive is the one of
  0.5.21.

### Checked

On the test machine (i9-14900F, RTX 4080 SUPER, Windows 11), 2026-12-11, with the installed
0.5.23 and an iPhone 16 (iOS 27.0.1):

- Home Screen 81 s after the start; 0 fatal lines and no refused pipeline in the host's log over
  the whole run.
- DevilutionX 1.5.5, with the shareware `spawn.mpq` put into its Documents folder: its main menu
  (Single Player, Multi Player, Settings, Support, Show Credits) with the animated markers, after
  45 seconds. Without the data file, on a test build with the same change: its "Data File Error"
  box. With 0.5.22 the same start gave a black screen and one refused pipeline.
- RetroArch drew its main menu and osu! stayed alive for 45 seconds, as before.
- The translator's own tests for the two changed parts pass (521 of 522 in the crate; the one
  that fails does so only when the whole set runs at once and passes alone, with and without
  this change).

Not checked: a game played in DevilutionX, touch in it, its frame rate; any other SDL2 app; the
iPad and the iPhone Duo with this emulator; AMD and Intel cards.

## 0.5.22 — 2026-12-11

### Changed

- The first page has **Make an iPad mini** beside the buttons for the iPhone 16 and the iPhone Duo.
  Before, the iPad was in the model list of **Make a phone folder** only.

### Measured

- The iPad mini beside the iPhone 16, one run each on the test machine with 0.5.21: scrolling
  Settings 28.5 frames a second against 57.6, apps up to three seconds later to appear. The iPad held a
  steady 30, every second refresh of the 60 Hz picture, with the graphics card busy 2 to 3 ms a
  frame, so the limit is the emulated processor's work per frame, not the card. The model list's
  note now says so, and says 2.5 times the iPhone 16's pixels where it said twice. [Benchmarks](docs/benchmarks.md#the-ipad-mini-beside-the-iphone-16).

### Checked

On the test machine (i9-14900F, RTX 4080 SUPER, Windows 11, WSL kernel 6.18), 2026-12-11:

- **The whole creation that 0.5.21 left unchecked.** An iPhone 16 was made from nothing with the
  0.5.21 tools archive as the maker installs it, by `setup/create-vm.sh` in WSL: 49 min 36 s,
  with the firmware and the graphics driver already downloaded (restore 19 min 3 s, setting up
  29 min 34 s). `ssh.tar.gz` was fetched once and kept beside the firmware. The app's windows then
  copied it to Windows, and the installed 0.5.22 started it: the Home Screen after 723 s (a first start), 0 fatal lines.
  The creation window's own check was not part of this run: it was started in WSL directly,
  because the window asks for 60 GiB free on the build environment's drive and the PC had 42 then.
- The first page opened from source: its buttons are Close, Make an iPhone 16, Make an iPhone Duo,
  Make an iPad mini, Choose phone folder..., Open an exported phone...; a click on the new one
  opened the creation window for the iPad and came back with a folder (with a stand-in for the
  maker, not a real creation).

Not checked: the iPad by hand in the window (mouse, the Rotate items, landscape).

## 0.5.21 — 2026-12-11

### Fixed

- **A creation that stopped with "Device did not disconnect. Possibly invalid iBSS."** A reporter's
  PC stopped there three times in a row, in the part that gets the graphics driver, although the
  phone had switched to recovery mode (issue 38; their reading of the source was checked here and
  is right). The restore code waits for the phone's USB device to go away and then to come back.
  Over the USB link that WSL uses, both can be handled before the waiting code runs again; it then
  saw the phone in recovery mode, took that for "never went away" and gave up. Seeing recovery
  mode at that point now counts as gone and back. The error could not be produced on the test
  machine, so whether the reporter's PC now gets through is for them to say.
- **The SSH tools file no longer has to come from GitHub every time** (issue 39). The setting-up
  part needs `ssh.tar.gz` (11.7 MB) from GitHub. It was kept in the tools folder, which a new
  tools archive replaces, so it was fetched again after each update, and a PC that cannot reach
  GitHub from WSL had no place to put a copy that lasted. It is now kept beside the firmware
  downloads (`~/.cache/vphone/ssh.tar.gz` in the build environment), a copy put there by hand is
  used, and a failed download names the address, the SHA-256 and that place.
  [Troubleshooting](docs/guide/troubleshooting.md#the-maker-cannot-download-sshtargz) has the steps.
- **`-Tools` with the archive that is already installed** no longer unpacks it again, which threw
  away what the tools folder had fetched and prepared.

### Changed

- The WSL tools archive is new, with the two fixes above. The maker fetches it by itself.

### Checked

On the test machine (i9-14900F, RTX 4080 SUPER, Windows 11, WSL kernel 6.18), 2026-12-11:

- The tools were rebuilt with the change and the start of a restore was run three times on a
  scratch device: iBSS sent, the nonce read (the step after the changed wait), iBEC sent, the
  restore system's files being sent when each run was ended. All three passed.
- The script that gets `ssh.tar.gz`, alone: it downloads and keeps the file; with GitHub made
  unreachable and a new tools folder it uses the kept copy; with nothing kept it stops with the
  address, the SHA-256 and the place; `SSH_TAR` with the right file works and with a wrong file
  is refused.
- The maker run twice with the same local archive: the first run unpacked it, the second said
  "Reusing the tools of the local archive" and went on (both copied an iPad made before).
- The installed 0.5.21 started an iPhone 16 that existed.

Not checked: a whole creation with the new archive. The test PC's drive with the build
environment had 42 GiB free and the maker asks for 60, so it refused; the parts above were run in
its place. The reporter's PC, where the stop happened, has not tried it.

## 0.5.20 — 2026-12-11

### Added

- **An iPad mini can be made.** **Make a phone...** lists a third model, **iPad mini, iPadOS
  27.0.1** (Apple's iPad16,1, the iPad mini with A17 Pro). It is made like the phones, from an
  11.8 GB firmware file that the maker downloads from Apple, into a folder named `ipad-mini`. Its
  picture is 1488 x 2266, 2.5 times as many pixels as the iPhone 16's at its scale 2 (786 x 1704). It is not on the first page:
  the two buttons there stay the iPhone 16 and the iPhone Duo.
- `tools/register-traffic.py` (source tree): which of the phone's registers the translated code
  reads and writes in memory.

### Changed

- The WSL tools archive is new: it knows the iPad mini's screen and firmware. The maker fetches it
  by itself.

### Checked

On the test machine (i9-14900F, RTX 4080 SUPER, Windows 11), 2026-12-11:

- One iPad mini was made in WSL2 with the maker's script. Without the download: installing 18 min,
  setting up 29 min. The first try stopped making progress while waiting for the helper system's
  USB device; the step was started again and went through.
- Its first start with the installed 0.5.19 emulator: the lock screen about five minutes after the
  start, then the Home Screen in the iPad's layout with widgets. Settings opens in two columns and
  says iPad mini (A17 Pro), iPadOS 27.0.1. A tap sent through the control channel landed on the
  right row. osu! 2026.1204.0 installed in 39 s, started and drew its setup screen. No `fatal`
  line in the log. A second start showed the lock screen after 79 s.
- The creation window from the source tree, with the new tools archive and the iPad mini chosen:
  it waited because the check named too little free space (the first time this wait was seen),
  **Start** went on, the new tools were installed, the iPad made before was copied to the folder
  (said so in a message) and the window returned the folder after 10 minutes. The list showed
  every part as done.
- That copy's first start with the installed 0.5.20: the Home Screen 13 minutes after the start
  (iPadOS moves its data first; the picture is the Apple logo until then), no `fatal` line. An
  iPhone 16 that existed was started with the installed 0.5.20 as well.

Not checked: the iPad in the window by hand (mouse, keyboard, the Rotate items, landscape apps);
frame rates and app start times; an AMD or Intel graphics card; another PC; a second creation from
nothing. Running speed was looked at and nothing was built; see the roadmap.

## 0.5.19 — 2026-12-11

### Changed

- **Making a phone starts with one click.** The first page has **Make an iPhone 16** and **Make an
  iPhone Duo** in place of **Make a phone folder...**. The creation window opens and starts at once
  in the default folder, unless its check of the PC names a problem; then it waits and says so.
  The phones list keeps **Make a phone...**, where the phone and folder are chosen first.
- **A list of steps in place of the log.** The creation window lists the creation's parts with
  what each took, how long the current one has run and the test machine's time for those to come,
  under a bar for the whole. **Show log** shows the maker's log as before; a creation that stops
  shows it by itself.
- **A creation that did not finish is offered again.** The app remembers the phone and folder of a
  creation that stopped, failed or was cut off (by a restart of Windows, for example). The first
  page then says so and has **Continue making it**, and the creation window opens with that phone
  and folder. The maker already kept what was downloaded and the steps that were finished.

### What was checked

On the test machine, 2026-12-11, with the windows run from the source tree by a script that presses
the buttons:

- **Make an iPhone 16** started a real creation at once. The maker and WSL were ended two minutes
  into installing iOS; the first page then offered **Continue making it**, which went on to a
  finished phone (the creation of 0.5.18's entry). The list and the bar followed it throughout.
- With the phone already made, **Make an iPhone 16** downloaded the tools archive of 0.5.18 from
  its release, copied the phone to a new folder and returned it.
- Against a stand-in maker: a failure in the middle shows the log and keeps the creation for
  **Continue making it**; **Show log** and back.
- The installed 0.5.19, started with an empty list of phones: the first page showed the two
  buttons; one click on **Make an iPhone 16** copied the phone made before into the default
  folder, said so in a message, and after **OK** the app started that phone by itself.

Not checked: a real restart of Windows in the middle; a PC that has never had WSL; the wait when
the check names a problem; an iPhone Duo.

## 0.5.18 — 2026-12-11

### Changed

- **Making a phone is about a quarter of an hour shorter.** While iOS is set up, the system's
  shared cache (6 GB) was read back out of the running phone to be patched on the PC, at about
  6 MB a second: 13 to 16 minutes in three creations. The same files are in Apple's image on the
  PC, from which they had just been copied in, so they are now taken from there: 15 seconds. The
  phone's copy is still the one that is patched; each file is used only if the phone's has the
  same size and first megabyte, and the phone's cache was not patched before. On the test
  machine (iPhone 16, firmware already downloaded, 2026-12-11): setting iOS up took 30 minutes
  (46 with the same 8 processors on 2026-12-10, 49 in the creation of 0.5.16), and the whole
  creation 52 minutes, including an installation that was interrupted on purpose after two
  minutes and done again. An iPhone Duo was not made with it. This needs the new tools archive,
  which the maker downloads by itself; phones that exist are not changed.
- The creation window's estimate uses the new time for setting iOS up (30 minutes on the test
  machine, 43 before).

## 0.5.17 — 2026-12-11

### Changed

- **AMD Radeon RX 9000 cards** are made without the Vulkan feature `DynamicRenderingLocalRead`, with
  no variable to set. Two reporters' cards (RX 9060 XT, RX 9070; AMD's driver 26.11.2) crashed
  soon after the Home Screen; the RX 9060 XT stayed up and opened apps with
  `VPHONE_VK_WITHHOLD=DynamicRenderingLocalRead`, which this makes the default there. The RX 9070's
  owner then tried it too: it stayed up and apps opened, though it still stopped on some starts
  and Messages closed when opened. The picture still has blocks of noise on that card; this
  change is about the crash only. The rule itself was run on the NVIDIA test machine alone,
  where it does not apply. Other AMD cards are
  not changed: an RX 6700 XT drew a black picture that way. `VPHONE_VK_WITHHOLD=none` turns it off.

### Added

- The check of the PC has a line for the Windows system drive, in the creation window and in the
  maker's log, and notes less than 20 GiB free there even when the phone is on another drive:
  Windows' paging file and WSL's swap file are there by default (issue 13, where the system drive
  was almost full). 20 is a round figure, not a measurement, and nothing stops for it. From a
  contributor's pull request (36).

### Fixed

- A phone folder whose path has a comma can be made, imported and started: the comma is doubled
  where QEMU reads options, instead of the folder being refused (issue 34). Checked on the test
  machine, 2026-12-11: a phone copied by the maker into a folder named `p,16`, and an iPhone 16
  started from a folder named `p16,w` (Home Screen in 70 s). Import into such a folder was not
  run. From a contributor's pull request (35).

## 0.5.16 — 2026-12-10

### Added

- **A check of the PC before a phone is made.** The creation window says, before Start, what the PC
  has: performance cores (and how many processors the phone gets), memory, graphics card, free
  space and WSL, each marked OK, Note or Problem. The maker writes the same lines to its log.
- **Where a creation is and about how long is left.** The window names the step and the part
  (nine parts, from the firmware download to the copy), the minutes spent in it and an estimate of
  the rest from the test machine's times. See "Use the button" on the Make a phone folder page for
  what the estimate is and is not.
- The first start's status says how long it has been:
  "First start: iOS is preparing its data (N of about 13 min)".

### Fixed

- The line above the log in the creation window showed lines of iOS's restore ("Done sending ...")
  as if they were the maker's, and stopped changing once a step had written more than 300 lines.

### What was checked

On the test machine (NVIDIA RTX 4080 SUPER, 8 performance cores, 32 GB), 2026-12-10:

- The creation window opened: its five lines about the PC were right.
- An iPhone 16 was made from nothing through the window (Start pressed by a script), firmware already
  downloaded: 1 h 12 min, with another phone running beside it for part of that. Installing took
  19 min, setting up 49. That run had the two faults under "Fixed", which it found; the window with
  the fixes was then run against a stand-in maker that replays a real creation's log, and named each
  part in turn. A whole creation with the fixed window was not run.
- The maker's log has the PC's lines. The estimate was run over the logs of two real creations.
- Two phones that had never been started were started. The first reached the Home Screen in 12 min,
  its status counting the minutes and ending with "First start finished". The second, the phone made
  through the window, was started with the installed 0.5.16: the Home Screen in 735 s,
  no `fatal` line, and the status "First start: iOS is preparing its data (3 of about 13 min)" seen
  whole in the bar.
- The app's 15 test files pass (one skips: it wants a WSL distribution named Ubuntu).

Not checked: any other PC. The lines for few cores, little memory, AMD and Intel graphics, little
space and no WSL were run on made-up PCs only. The estimate is the test machine's time and is not
fitted to the PC.

The emulator and the WSL tools archive are those of 0.5.15 and 0.5.14; only the app's scripts changed.

## 0.5.15 — 2026-12-10

A version for reporters with AMD graphics cards. It does not change the picture; it brings the
tool to find what does.

### Added

- **For reports about a wrong picture** (AMD cards draw blocks of noise since they start, 0.5.14):
  `qemu.err.log` lists the Vulkan features and extensions the graphics use on the card (a line
  beginning `metal2vulkan: device enables:`), and `VPHONE_VK_WITHHOLD` leaves named ones out, to
  find the one a driver mishandles. See the Command line page.

### What was checked

On the test machine (NVIDIA RTX 4080 SUPER), 2026-12-10: the line is written; with
`AttachmentFeedbackLoopLayout` left out, and the two settings an AMD card gets, an iPhone 16 reached
the Home Screen in 87 s; without the variable, in 75 s, with no `fatal` line. With an AMD card's
settings the log here has the same notes as an AMD reporter's and the Home Screen is right, so the
noise is the AMD driver's answer to one of those paths. Not checked: any AMD card.

The WSL tools archive is the one of 0.5.14; its copy of the graphics library is one commit older,
and is not used when a phone is made.

## 0.5.14 — 2026-12-10

Fixes from one contributor's review, pull requests 29 to 33.

### Fixed

- **AMD graphics cards reach the Home Screen.** A reporter with an RX 9070 XT set
  `VPHONE_PIXEL_INTERLOCK=0` (0.5.13) and got past the Apple logo for the first time, so the pixel
  interlock is what hung the driver. The launcher now sets it by itself on a PC whose graphics cards
  are AMD's and that has no NVIDIA card; `VPHONE_PIXEL_INTERLOCK=1` keeps the interlock. **The
  picture is not right yet**: the reporter's Home Screen shows blocks of red and cyan noise over
  the wallpaper and the glass of the icons. That is not fixed in this version.
- **A phone is made with no more CPUs than the PC has performance cores.** The maker's emulator in
  WSL always gave the phone eight, as the launcher did before 0.5.12. Issue 28 is a creation that
  hung with seven of eight guest CPUs busy and no disk activity, on a Core Ultra 7 255H, which has
  six performance cores: the picture 0.5.12 fixed for a start. The maker now uses the same count
  as the launcher, and no more than WSL has processors; its log says so when that is fewer than
  eight. `vphone-make.ps1 -Smp N` sets it by hand; `VPHONE_SMP_CORES=0` turns the rule off.
  Whether this ends that hang is not known until the reporter tries it.
- **The launcher checks what it takes from the phone folder.** The `ecid` and `gfx-res` files and the
  two boot ROM names in `config.plist` went into QEMU's command line as they were, so an imported
  phone could add QEMU options (a comma) or name a boot ROM outside its folder. They are now checked
  (hexadecimal ECID, `WIDTHxHEIGHT`, plain file names). A comma in the phone folder's path, which
  QEMU reads as the start of another option, is refused with a message by the launcher and by the
  Import and Make dialogs.
- **A mistyped `-VM` is no longer remembered.** It became the last phone, and the next start without
  `-VM` then failed.
- **Help > Check for updates** during the check made at start showed nothing. It now shows that
  check's answer.
- **The maker says when a step has gone quiet** (issue 28). After 45 minutes with no new line in the
  log (a good iPhone 16 creation was quiet for 24 minutes at its longest), the status says so and what to do, and a report is saved while the run is still going; it
  lists the processes in WSL. The step is not stopped. This does not fix the hang of that issue.
  The maker's own lines are no longer lost while WSL has the log open.
- **WSL scripts**: 19 places that hung, left a process or a half-made file behind, or ended with
  success after a failure. Among them: the USB exporter ends when QEMU does and frees its port;
  a creation that is resumed keeps the phone's CID; reading a file from the guest takes a third of
  the memory.
- Docs: the first app's start time, the iPhone Duo's creation time and the notes on sound said what
  older versions measured.

### What was checked

On the test machine, 2026-12-10. The 14 test files of `app/tests` pass under Windows PowerShell 5.1
(one skips: it needs a distro named Ubuntu). The 38 script tests pass in WSL. The site builds.
Two iPhone 16 were made from nothing through the maker with the new tools archive: with eight CPUs
(step 5 took 1 h 5 min 46 s; the log's longest quiet time was 24 min) and with `-Smp 6` (step 5 took
1 h 17 min 56 s, a part of it while another phone was starting on the same PC; the log had the
line about six processors). Both started for the first time with the
installed 0.5.14 and reached the Home Screen (847 s and 712 s), with no `fatal` line. With the launcher's rule
for AMD cards, this NVIDIA PC keeps the interlock (no `pixel interlock off` line); the rule was
run on the three lists of cards it has to tell apart. With the two settings an AMD card gets
(no interlock, memory copied) the Home Screen drew correctly here.

Not checked: any AMD card with this version, or the noise in its picture; a PC with fewer than
eight performance cores, for the maker's CPU rule (only `-Smp 6` by hand); QEMU started with a hostile phone folder (the launcher stops before that); the
quiet-step note on a step that really hangs; whether a good iPhone Duo creation has a step that is
quiet for 45 minutes.

The WSL tools archive is new (the scripts changed).

## 0.5.13 — 2026-12-10

### Added

- **A switch for AMD graphics cards to test: `VPHONE_PIXEL_INTERLOCK=0`.** The emulator then does not
  use the Vulkan fragment shader interlock and draws the screens that need it the way it does on a
  card without it. A reporter's trace (RX 9070 XT) showed one command buffer that never completes,
  right after the first render passes that use the interlock; the driver times out 8.6 s later. That
  is a reason to try without the interlock, not proof that it is the cause. See the Command line
  page.

### What was checked

On the test machine (NVIDIA RTX 4080 SUPER), 2026-12-10, with the switch set: `qemu.err.log` had the
`pixel interlock off` line, an iPhone 16 reached the Home Screen in 80 s, the lock screen, Home Screen
and Maps drew, and there was no `fatal` line. Without the switch, with the installed 0.5.13: the Home Screen in
76 s, no `pixel interlock off` line, no `fatal` line. Not checked: any AMD card, which is the point
of the switch.

The WSL tools archive is the one of 0.5.11. Its copy of the graphics library is one commit older
than this version's; that copy is not used when a phone is made.

## 0.5.12 — 2026-12-10

### Fixed

- **A PC with fewer than eight performance cores started very slowly.** The phone had eight CPUs
  whenever the PC had eight threads to run them on, so on six performance cores two pairs of guest
  CPUs shared a core each, and iOS spent its time waiting. The phone now gets no more CPUs than the
  PC has performance cores (or cores, on a CPU without efficiency cores). From a user's report (an
  i9-13900H: a first start on the Apple logo for a long time, with a fast, idle drive). On the test
  machine held to six performance cores: eight guest CPUs did not reach the Home Screen in 15 minutes;
  six did in 73 s.
- The first-start status added in 0.5.11 blamed the drive ("the drive of this phone folder is slow"),
  which was wrong for that report. It now names what is seen: "First start: iOS is running very
  slowly on this PC (a disk write waited N s). This can take hours".
- **Save logs for a report** also records how the emulator runs (processor time over running time,
  threads, memory, guest CPUs), the `VPHONE_CPUS` and `VPHONE_DISK_CACHE` settings, and mains or
  battery power with the power plan.
- **The maker says when it reuses a phone.** When the build environment already has a finished phone
  of the chosen model, the maker copies it instead of making a new one. It said so only in the log.
  The window now shows a message when it is done, with the date that phone was made, and how to make
  a new one.
- The maker's log no longer shows `FAILED open or read` before the tools archive is first downloaded.
  It was the check of a file that was not there yet, not an error.

### What was checked

On the test machine (Intel Core i9-14900F, 8 performance cores, NVIDIA RTX 4080 SUPER, 32 GB), 2026-12-10:

- Guest CPUs and cores: five starts of an iPhone 16 with the emulator held to part of the cores; the
  table is on the Command line page. These used `-Smp 6` by hand. The new rule itself counted 8
  performance cores here and left the phone at eight CPUs; it has not run on a PC with fewer.
- 0.5.12 installed over 0.5.11; the iPhone 16 reached the Home Screen in 88 s and shut down. No
  `fatal` line.
- The maker, run where a finished iPhone Duo existed: its log had the "made here on 2026-12-10 13:10;
  it is copied, not made again" line. The message box in the window was not seen.
- Save logs: the installed code was run while the phone was running and wrote the new emulator lines
  (6.9 cores on average, 8 guest CPUs). A user sent a ZIP made with the menu in 0.5.11. Clicking the
  menu by script here did not work.
- An iPhone Duo made through the installed 0.5.11 maker, which downloaded the tools archive itself:
  1 h 28 min 25 s without firmware downloads (about 1 h 53 min in 0.5.10), then 2 min 26 s to copy.

The WSL tools archive is the one of 0.5.11; the scripts in it did not change. Not checked: the fix on
the reporting user's PC or any PC with fewer than eight performance cores; a CPU without efficiency
cores; any AMD graphics card.

## 0.5.11 — 2026-12-10

### Added

- **Help > Save logs for a report...** writes one ZIP with the phone folder's `qemu.err.log`,
  `serial.log`, `qemu.out.log`, `restore-info.json` and `gfx-res` (the last 8 MB of each) and an
  `info.txt` with the app version, the status-bar text, Windows, processor, graphics card and driver,
  and memory. Nothing is sent. It works while the phone is running or stuck on its first start.
- **A slow drive is named on the first start.** When iOS's log shows a write waiting three seconds or
  more for the PC's drive, the status bar says "First start: the drive of this phone folder is slow (a
  write waited N s). This can take hours" instead of the usual text. From a user's report: the phone
  was not stuck, single writes waited up to 17 s.
- `VPHONE_DISK_CACHE=unsafe` makes the emulator not wait for the PC's drive when iOS asks for durable
  writes. For a slow drive, with a risk to the phone if Windows crashes; see the Command line page.
- `REIMS_VGPU_TRACE` is documented on the Command line page: a timeline of the graphics library's
  work for reports about a lost device. The ZIP above includes it when it is set.

### Changed

- **Making a phone is shorter again.** Before the system-cache patches, six trial runs of them still
  read the cache through the running phone. They now read the same local copy as the patches. In
  0.5.10 the dyld step took 998 s more than its cache stage (iPhone Duo); now the two are equal
  (861.6 s, iPhone 16).
- A new WSL tools archive carries that change.

### What was checked

On the test machine (Intel Core i9-14900F, NVIDIA RTX 4080 SUPER, 32 GB, Windows 11), 2026-12-10:

- An iPhone 16 (iPhone17,3, iOS 27.0.1) made with this version's scripts, firmware already downloaded:
  62 min 1 s (restore 18 min 48 s, changing iOS 41 min 54 s). Its first start with the installed
  0.5.11 reached the Home Screen in 11 min 24 s; Settings opened; shutdown; a second and third start
  took 85 s and 75 s. No `fatal` line in `qemu.err.log`.
- `VPHONE_DISK_CACHE=unsafe`: one start of that phone; QEMU's command line had `cache=unsafe`; the
  phone started, shut down and started again normally. Not tried on a slow drive.
- Save logs: the menu's code was run on a phone folder, once while the phone was running. The menu
  item itself was not clicked in the window.
- The slow-drive status: its text was produced from the reporting user's `serial.log` ("a write
  waited 17 s"). It was not seen in the window, since no slow drive was available.
- `REIMS_VGPU_TRACE`: 90 s of an iPhone 16 starting wrote 266 KB.

Not checked: an iPhone Duo with this version (its dyld step should be about 17 minutes shorter than
in 0.5.10; an estimate); the maker window's own path, which downloads the new archive; any AMD card.
An AMD user reported on 0.5.10 that the refused import is gone and the device is still lost by a
driver timeout, in both `fallback` and `copy` modes. This version has no fix for that.

## 0.5.10 — 2026-12-10

### Changed

- **Making an iPhone Duo is faster again.** Every patch of the dyld shared cache now runs on a copy of
  the cache in the WSL environment, not through the running phone. In 0.5.8 only the X1 rewrite did;
  the other patches each took 140 to 200 s through the phone, about 55 minutes together. They now take
  under a second each. The cache and its `.symbols` file are copied into WSL once, all patches run
  there, and only the changed 1 MiB blocks are written back, each read back to check it.
  On the test machine the step that changes iOS took 81 minutes (126 in 0.5.8): installing apps and
  cryptexes 22 min, copying the cache into WSL 15 min, all cache patches 78 s, writing back 3,376
  changed blocks (3.52 GB) 19 min, the rest about 24 min. The whole creation adds up to about
  1 h 53 min without downloads (2 h 32 min in 0.5.8). The 1 h 35 min expected beforehand was not
  reached: about 17 minutes of the cache step are still spent outside the local copy, and restore
  took 29 minutes in this run (20 in 0.5.8) while other tests ran on the same PC. The iPhone 16 was
  not made with this version.
- **AMD graphics cards: memory the driver refuses is copied.** On Radeon RX 9070 and 9070 XT (driver
  26.11.2) the emulator stopped with `replaceBackingWithRanges:readOnly:` ... `HostMemory`: iOS asked
  the graphics card to use a part of the phone's memory directly and the driver refused (issues 12 and
  27). Such memory is now copied instead on AMD cards. Other cards keep the path they had. The setting
  can be changed by hand with the environment variable `VPHONE_HOST_MEMORY` (`import`, `fallback`,
  `copy`); see [command-line.md](docs/command-line.md). **Not tested on an AMD card**: there is none
  in the project. The lost device about 13 minutes into the first start on these cards is not fixed,
  and its cause is not known.
- **New WSL tools archive.** It is built from this version's source, so the fixes to the WSL scripts
  that 0.5.9 merged now reach the maker: a dead download link is no longer retried without end, and
  the cloudOS cache name is right.

### What was checked (one machine, i9-14900F, NVIDIA RTX 4080 SUPER, Windows 11, WSL2 kernel 6.18.58.1)

- An iPhone Duo (iPhone19,4, iOS 27.1) was made with this version's WSL scripts, firmware already
  downloaded. A Windows Update restart stopped the first run while it wrote the cache back; the
  second run resumed at the step that changes iOS and finished. The times above are added from the
  two runs: prepare 28 s, patch 2 min 19 s, restore 29 min 1 s, installing apps and cryptexes 22 min
  (first run), the rest of changing iOS 58 min 50 s (second run). Every cache patch succeeded on the
  local copy; in the 0.5.8 try they had failed for the missing `.symbols` file. One optional patch,
  for text recognition, fails as before because the folder it changes does not exist.
- That phone, copied to Windows and started with this version's installer: its first start took about
  14 minutes, then the phone unlocked, Settings opened and Maps drew the globe (unfolded layout). The
  installer was installed silently over 0.5.9. Not tried on it: folding, the camera, other apps.
- `VPHONE_HOST_MEMORY` on the NVIDIA card, iPhone 16, with this version's emulator: not set
  (`import`), `fallback` and `copy` each reached the Home Screen, opened Settings and Maps (the globe
  drew) and shut down cleanly. With `copy`, the log names the copies. On NVIDIA no import is refused,
  so `fallback` did not have to copy anything there: the path that an AMD card would take after a
  refusal was not run.
- The WSL tools archive was built from commit `af7f187` after the phone above was made: the same
  scripts and vphone-cli, with the graphics library rebuilt at the new metal2vulkan commit. A phone
  was not made again with the rebuilt tools.
- Not checked: any AMD card; an iPhone 16 made with this version; the maker window's own path,
  which downloads the new tools archive (the phone above was made by running the WSL scripts
  directly); the maker on a PC whose default WSL architecture is 1 (WSL 1 is not available on the
  test machine); metal2vulkan's own tests.


## 0.5.9 — 2026-12-10

The QEMU and graphics library builds are the same as in 0.5.8, and so is the WSL tools archive: the
fixes to the WSL scripts below are in the source and reach the maker with the next tools archive.

### Fixed

- **Making a phone on a PC whose WSL default is version 1** gave a WSL 1 environment that could not
  work. The maker now asks for WSL 2 when it creates its Ubuntu environment (issue 9).
- **The maker's log box** did not grow with the window, and jumped back to the end at every update,
  so earlier lines could not be read. It now grows with the window, and stays where it is while
  scrolled up; scrolling back to the end follows the log again (issue 9).
- **A phone folder with [ or ] in its path.** The launcher said "VM folder ... has no Disk.img" for a folder that has it,
  and the step after that, writing `qemu.err.log`, stopped with a wildcard error. It now says that the path has [ or ] in
  it and what to do, and the maker refuses such a destination in its first step instead of after the phone is made.
  Checked with the launcher on Windows PowerShell 5.1 (a stand-in for QEMU, a folder named `vp phone [1] test`): before,
  the message above; after, the new one. Not checked: the maker in a full run. The folder is refused rather than
  supported because Windows PowerShell 5.1's `Start-Process` rejected every way of writing the log files there that was
  tried (escaping the path, a path relative to the folder).
- **Phone > Mute and Ctrl+M did nothing from the window.** The status bar said "Did not work: The term
  'Switch-SilentMode' is not recognized": the menu runs its action in a background pool, and the pool was not given
  that function. Only `-Button mute` worked. Checked with the real pool, built from the real function list, against a
  fake vphoned: before, the error above; after, both button presses (down, up) arrive. Not checked on a phone.
- **A second click on the window's X while iOS was shutting down closed the window at once.** `$true -eq 'now'` is true
  in PowerShell, so the guard that keeps the window open let it go; a pending Export was then lost. Checked by running
  the window's real close handler.
- **Set location accepted `NaN`** and sent invalid JSON to the phone. It now says to type two numbers.
- **`vphoned.py get` emptied or overwrote the target before the download succeeded.** A refused (404) or cut-short
  download left an existing file empty or half written. It now writes `<target>.part` and moves it into place only when
  the whole body has arrived.
- **`vphoned.py install --launch` stopped at once if unlocking failed**, and `tools/bench.py` ended the whole run on
  any error reply from the phone: both caught `SystemExit`, which `vphoned.rpc` never raises (it raises `RuntimeError`).
  The install now goes on to launch the app, and a failed benchmark step is recorded as an error.
- **`tools/profile-cpu.py` counted `address_space_*` functions as pointer authentication** (its pattern `pac` matches
  "space"), and left `helper_autia` out of that group. **`tools/crash-summary.py`** stopped with a `KeyError` on a frame
  without `imageIndex`.
  All four are covered by `python tools/test_tools.py`, which runs the real code against a fake guest; on the code
  before this change 7 of its 9 checks fail, and after it all 9 pass (Windows, Python 3.x). Not run against a phone.
- **Export and import of a phone** (`app/vphone-transfer.ps1`):
  - Export left out the phone's `controls` folder, so game-control profiles made with
    **Phone > Game controls > Edit...** were gone after import. It is now exported.
  - Import to a network folder (`\\server\share\...`) failed with "Object must be a root directory".
    The free-space check now asks the nearest existing folder, which also works for a share.
  - A `.part` file left by an export that was killed made every later export to the same name fail
    with "already exists". It is now replaced.
  - A ZIP with folders marked by a backslash (what `Compress-Archive` writes in Windows PowerShell 5.1)
    made empty files instead of empty folders.
  Checked: `app/tests/transfer.ps1` runs the real script on small fake phones; the four checks fail on
  the old script and pass now. Not verified: a real phone, a share on another PC (the test uses
  `\\localhost\C$`), and that the "not enough free space" error still fires.
- **WSL tools `vphoned.sh` and `vphoned-update.sh`:**
  - `vphoned-update.sh` looped for ever, using a whole CPU core, when vphoned closed the connection
    before its reply was complete. It now stops with "vphoned closed the connection".
  - `vphoned.sh` sent a character count as `Content-Length`, so for a JSON body with a non-ASCII
    character the header was smaller than the body that followed. It now counts bytes. (What
    vphoned does with such a request was not tested.)
  Checked: `vphone-linux/tests/test_vphoned_tools.py` runs both real scripts in WSL (Ubuntu) against
  a fake guest and a fake `socat`; 3 of its 4 tests fail on the old scripts, all 4 pass now.
  Not verified: a real phone, and a real `socat` or `AF_VSOCK` connection.
- **Installer and release build:**
  - The uninstaller left `wsl-tools.txt`, `vphone-transfer.ps1` and `vphone-transfer-ui.ps1` in the
    install folder, so the folder itself stayed on disk, and it left `phones.txt` in
    `%APPDATA%\vphone-windows`. It now deletes them.
  - `installer\build.ps1` made a nearly empty source archive (no error) when a submodule folder had
    not been initialised, because git then answered with the commit of the repository around it. It
    now stops and says to run `git submodule update --init`.
  - The installer deleted `bin`, `share`, `licenses` and `docs` inside whatever folder was typed on
    the directory page, so installing into a folder such as `D:\Tools` destroyed the user's own
    `D:\Tools\bin`. A folder that holds other files and is not ours now gets a `vphone-windows`
    subfolder, and the installer says so. Ours means: it has `uninstall.exe`, it is where the last
    install went, or it holds files only vphone-windows puts there (what the uninstaller of 0.5.8 and
    earlier left behind). An empty folder, a new folder and an upgrade work as before.
  Checked: `app/tests/installer-files.ps1` compares the file list of `package.ps1` with the
  uninstaller's `Delete` lines (4 files fail on the old script, none now), and
  `app/tests/build-source-commit.ps1` runs the real `Get-SourceCommit` on throwaway git repositories.
  `installer/test-install.ps1` compiles the script with NSIS and runs the real installer and
  uninstaller silently on a small fake package: 18 checks, including a folder with the user's own
  files and the folder an old uninstaller left. It keeps a copy of `%APPDATA%\vphone-windows` and
  puts it back. Not verified: the directory page of the wizard (only silent installs were run), the
  installer with the real package, and a full `build.ps1` run.
- **Phone maker: a failed copy to Windows was ignored.** Step 6 copied everything but `Disk.img`
  with `find ... -exec cp -r {} "$dest/" ';'`, and `find` exits 0 when `cp` fails. A refused file or
  folder (the boot ROMs, `SEPStorage`, the restore folder) was then not noticed: only `nvram.bin`,
  `ecid` and `config.plist` are compared afterwards, so the maker said DONE, and with **Remove the
  build environment afterwards** it then deleted the only complete copy. The copy now uses
  `cp -r -t "$dest/" {} +`, which makes `find` fail, so the maker stops.
- **Transfer window:** a transfer that wrote `DONE` and exited between two reads of the log could
  be shown as "Transfer stopped". The window now reads the log again once the process has exited.
  Checked: `app/tests/maker-copy.ps1` runs the real copy line in WSL (Ubuntu) on throwaway folders,
  with a file in the way of a folder: before, the step went on and exited 0; now it stops (a normal
  copy still copies everything). `app/tests/transfer-ui-tick.ps1` runs the real timer handler with
  fake controls and a fake process whose exit comes just after `DONE` (the timing is forced by the
  fake; how often it happens for real was not measured). Not verified: a full phone build, a real
  failing copy to a Windows drive, and the transfer window on screen.
- **Making a phone: a dead firmware link was retried for ever** (WSL scripts; reaches the maker with
  the next tools archive). When Apple's download address was dead or expired (HTTP 404 or 403), the
  maker kept retrying without end. It now stops after 30
  tries in a row that added nothing (about 20 minutes) and says to re-run; a slow download that
  keeps growing is never stopped.
- **Making a phone: an interrupted cloudOS download could not resume** (WSL scripts; next tools archive) when its name was not
  recognised, because its cache file name changed with every run. It is now the same each run.
- **Developer tools in `vphone-linux/tools`:** `boot-test.sh` reports when vphoned never came up or
  the phone never unlocked, and exits 1; `scroll-measure.sh` no longer divides by zero; `stuck.sh`
  works with one argument; `dfu-diagnose.sh` sees the USB/IP exporter; `import-vm.sh` can be retried
  after a failed copy; `install-ipa.py` encodes the file name; `run-vphone.sh` falls back to the
  default ROM names when `config.plist` is missing; paths with spaces work in `-qmp` and `-chardev`.
  `vphone-linux/docs/SETUP.md` gives the free-space check correctly (stops below 25 GB, warns below
  60 GB), and the `make-bundle.py` docstring now says that `ZERO_DISK=0` skips the empty disk files.
  Checked: `vphone-linux/tests/test_script_fixes.py` runs the real scripts with fake `curl`,
  `sleep`, `gdb`, QEMU and helpers, without network. Not verified: a real download, VM boot or import.
- **The window: a second X while iOS shuts down** now asks "iOS is still shutting down. Stop it now?"
  instead of doing nothing, so a shutdown that hangs can still be ended.
- Removed `vphone-linux/tools/dl-duo2.sh`, a one-off download script copied in from upstream with
  another person's local paths in it.

Contributed by CLANKAK-DEV (pull requests 15 to 25).

### What was checked (one machine, i9-14900F, NVIDIA, Windows 11)

- The tests added with the pull requests: `app/tests` (8 scripts, Windows PowerShell 5.1),
  `tools/test_tools.py`, and `vphone-linux/tests` in WSL (19 tests). `installer/test-install.ps1`
  compiled the installer with NSIS and ran 18 install and uninstall checks.
- The log box's new rule (follow the end only while it is in view) with a test window: at the end,
  scrolled to the top, scrolled to the middle, and after resizing.
- The 0.5.9 installer installed silently over 0.5.8 in the same folder, and started the iPhone Duo
  from 0.5.8: unlock, Settings, Mute through `vphoned.py`, shutdown.
- Not checked: Phone > Mute and a second X clicked in the real window (the tests run the window's
  own code with stand-ins), the maker with WSL 1 as the default, a phone made with this version.

## 0.5.8 — 2026-12-09

### Changed

- **Making a phone is faster.** The last step of making a phone changes the installed iOS through the
  phone itself: sshfs, ssh and the emulated USB connection, served by translated ARM code, at about
  8 MB/s. The iPhone Duo's X1 rewrite of the dyld shared cache (79 files, 5.96 GB) was done there in
  hundreds of thousands of small reads and writes. Now the cache is copied into the WSL environment,
  the rewrite runs on that copy, and only the changed 1 MiB blocks are written back, each read back to
  check it. A failure while writing back puts the original blocks back. On the test machine an iPhone
  Duo was made in 2 h 32 min without downloads, against 3 h 58 min in 0.5.3. The iPhone 16 has no X1
  rewrite and is not affected.
- **Each step says how long it took.** The maker's log shows the time of each creation step
  (`restore took 19 min 49 s`) and `[time]` lines for each part of changing iOS.
- **vphone-linux is part of this repository.** The WSL scripts that make the phone are now the
  `vphone-linux` folder here instead of the `external/vphone-linux` submodule. Its own copies of
  QEMU, reims-vgpu and metal2vulkan are gone: setup links them to the submodules under `external/`,
  so the WSL tools and the Windows emulator are built from the same commits. Without the prebuilt
  tools (`-Build`), the maker now clones this repository into `~/vphone-windows-src` instead of the
  fork into `~/vphone-linux-atomsprout`, so those tools are built once more. The prebuilt tools archive is new in this version and is
  built from this layout (commit `fea0625`).
  The APFS modules for the four WSL kernels other than 6.18.58.1 are taken from the 0.4.0 archive:
  the APFS source and its patch are unchanged.

### Fixed

- Running setup again after the first download of vphone-cli's source had failed (for example a
  network timeout) stopped with "source checkout has no HEAD". It now downloads it again.

### What was checked (one machine, i9-14900F, NVIDIA, Windows 11, WSL2 kernel 6.18.58.1)

- The WSL tools were built from source with the new layout (Swift 6.4.1, Ubuntu 26.04), including
  QEMU from the same commits as the Windows build. Three network timeouts were retried by running
  setup again.
- An iPhone Duo made with this version's change (only the X1 rewrite copied, the other cache
  patches still on the phone), firmware already downloaded: 2 h 32 min in all, against 3 h 58 min
  in 0.5.3. Restore 19 min 49 s; changing iOS 126 min, of which installing apps and cryptexes took
  24 min, the X1 rewrite 34 min (copy 713 s, patch 82 s, write back 1,247 s), and the other cache
  patches about 55 min, 140 to 200 s each. That phone finished its first start on Windows, showed
  the home screen, opened Settings and Maps (the globe drew), and changed layout when opened and
  closed.
- A second form that ran every cache patch on the local copy was tried and taken out again: all
  patches ran in 89 s instead of about 55 minutes, but the camera patch needs the cache's
  `.symbols` file, which was not copied, and a later step (the GLES viewport update) then failed.
  It needs more work and is not in this version.
- The installer was built from the same QEMU and graphics library commits as 0.5.7 (the packaged
  programs and libraries are byte-identical to 0.5.7's), installed silently over 0.5.7, and started
  the iPhone Duo above: lock screen, unlock, Settings.
- One optional patch, for text recognition, fails on the iPhone Duo because the folder it changes
  does not exist. It failed the same way in 0.5.3.
- Not checked: an iPhone 16 made with this version, the maker's default path downloading the new
  tools archive, and other PCs.

## 0.5.7 — 2026-12-09

### Fixed

- **AMD graphics cards.** The driver of an RX 9070 refused one call of an optional Vulkan extension
  (`VK_EXT_device_generated_commands`) while the graphics device was being made, so the phone did not
  start ([issue 12](https://github.com/atomsprout/vphone-windows/issues/12)). The device is now made
  again without that extension, and `qemu.err.log` says so. Checked on an RTX 4080 SUPER by making
  that call fail on purpose (`METAL2VULKAN_FAIL_GENERATED_COMMANDS=1`): the phone reached its home
  screen. Not yet tried on an AMD card.
- **Phone > Mute** reported an error. It now presses the ring/silent switch, which switches Silent Mode
  as on the phone; the status bar shows the bell. iOS ignores a second press within about a second.

- **Sound was quiet.** iOS plays to the emulated sound device at about -26 dBFS at full volume (a lock click,
  recorded through QEMU's `wav` backend). The emulator now raises it four times, held to full scale; the same
  click then peaked at about -14 dBFS. `VPHONE_SOUND_GAIN` (1 to 16, set before the phone starts) changes
  the factor. How late the sound comes has not been measured.

### Added

- **Phone > Set location...** turns Location Services on and sets the phone's position to the latitude and
  longitude typed; the phone has no GPS. Weather then asks for its permission once. Checked on an iPhone 16:
  the location arrow showed and Weather opened. `vphoned.py location` now turns Location Services on too.

### Changed

- **Making a phone** stops at step 2 when WSL has less than 10 GB of memory, and says what to put in
  `.wslconfig`: the phone being made uses 8 GB. When `/dev/shm` is smaller than 9 GB it is enlarged for
  the run. A failed run writes `make.report.txt` beside `make.log` (memory, drives, WSL's
  out-of-memory lines, the helper system's logs, with the Windows user name and the phone's ECID
  replaced) and names it, to attach to an issue.

### What was checked

On 2026-12-08 and 2026-12-09 on the test machine (i9-14900F, RTX 4080 SUPER, Windows 11):

- With the installed 0.5.7, an iPhone 16 reached its home screen in 41 seconds; Mute switched Silent Mode;
  `vphoned.py location` turned Location Services on from off and set the position in about 5 seconds; Settings
  opened. The menu item was not clicked by hand; it makes the same calls.
- The memory check and the failure report were run on their own, not in a real failed phone creation.
- Not checked: an AMD card, the iPhone Duo with 0.5.7, folding, and other PCs.
- Maps, reported as black on its first opening after a start: on an iPhone 16 with this build it drew within
  10 seconds on its first opening after each of five starts. Not reproduced.
- The iPhone Duo's two crash reports on invalid memory addresses after 0.5.6 started: not reproduced in seven
  runs of about six minutes of heavy use (0.5.5, 0.5.6, and 0.5.6 with `VPHONE_ASID_NG=0`).

## 0.5.6 — 2026-12-08

### Changed

- Apps open a little faster. QEMU used to end a piece of translated code at every branch, after 4.6 ARM
  instructions on average; it now goes on past forward branches, which gives about 8. In one running phone,
  switched back and forth, apps appeared about 7% sooner on an iPhone 16 (median 3.6 instead of 3.9 seconds)
  and about 9% sooner on an iPhone Duo (5.9 instead of 6.5 seconds, with large differences between rounds).
  `VPHONE_LONG_TB=0` in the environment turns it off.
- The return-address prefetch is off. Upstream found that it costs more than it gives; here apps appeared about
  2% sooner without it.
- Upstream's change that keeps the kernel's address translations when iOS changes between processes is included
  and on. Its effect was not measured separately.

### For developers

- `tools/live-ab.py` compares two ways of translating in one running phone.
- `tools/translation-test` runs random ARM64 code with the new translation options off and on and compares the results.
- `tools/bench.py` reads the iPhone Duo's screen, whose rows are padded.

### What was checked

On 2026-12-08 on the test machine (i9-14900F, RTX 4080 SUPER, Windows 11), with the installed 0.5.6:

- An iPhone 16 was used by a script for 45 minutes: 243 times one of 20 of iOS's own apps was opened and scrolled, some
  were ended. No launch failed and the emulator reported no error.
- osu!, iSH, Dolphin and Mini vMac were installed, opened and stayed open. osu!'s menu ran at 50–60 frames per second; no level
  was played. Its first start after installing shows a black screen for about 50 seconds, with the old way of translating too.
  Delta ends at its start, as before.
- Idle use was about 0.5 cores with the old and the new way. Scrolling in Settings was not slower
  (four rounds each, averages of 71–89 frames per second new and 46–76 old, with large differences between rounds).
- 303 random programs of 400 routines each gave the same registers, flags and memory with the options off and on.
- The iPhone Duo got only a short test. It started and opened apps. In the first minutes after the start News was refused once
  (three later tries worked), iOS ended Files because it did not answer in time, and iOS's crash report service crashed twice in the same
  second on invalid memory addresses. The cause is not known, and it is not known whether 0.5.6 brought it: 0.5.5 was
  run for 6 minutes for comparison, had two refused launches out of 21 and no such crash. Folding was not checked again. If a Duo is
  less stable than with 0.5.5, set `VPHONE_LONG_TB=0` and `VPHONE_ASID_NG=0` before the start and report whether that helps.
- Other PCs were not tested. Conditions and numbers are in [benchmarks.md](docs/benchmarks.md#longer-translated-blocks).

Not solved: AMD graphics. A report from an RX 9070 now names the Vulkan call that fails at the start
([issue 12](https://github.com/atomsprout/vphone-windows/issues/12)).

## 0.5.5 — 2026-12-08

### Fixed

- On some PCs the emulator ended at the start with `display.buffer.null_contents` (reported on an RTX 4060).
  Memory below 4 GB was taken for an invalid address, a rule that holds on a Mac and not on Windows. The
  graphics library now uses Windows' own limit, as upstream does.
- The maker stopped with `WSL_E_DISTRO_NOT_FOUND` when `wsl.exe` reported success without installing
  anything ([issue 9](https://github.com/atomsprout/vphone-windows/issues/9)). It now checks, says to restart
  Windows or which commands to run, and puts what WSL said in its log.

### Added

- When the emulator stops because of an error, the app shows the error and where the log is. Before, the
  window only closed.
- When the graphics driver refuses the emulator, `qemu.err.log` names the failed Vulkan call, the graphics
  card and the driver ([issue 6](https://github.com/atomsprout/vphone-windows/issues/6)).

### Changed

- On processors with few performance cores, only the guest's CPUs and QEMU's main thread stay on them;
  graphics and disk threads may use the efficiency cores. This is the idea of
  [pull request 7](https://github.com/atomsprout/vphone-windows/pull/7) by reiasu2, done inside QEMU. Their
  measurements are in [benchmarks.md](docs/benchmarks.md).

### What was checked

On 2026-12-08 on the test machine (i9-14900F, RTX 4080 SUPER, Windows 11, WSL 3.0.5):

- The start failure was reproduced by switching off high-entropy address randomization in a copy of 0.5.4's
  emulator. With the same change, 0.5.5 started an iPhone 16 to the Home Screen and opened Settings. The
  reporter's PC has not been tested.
- The new error message and log lines, by starting without any Vulkan driver.
- The maker's new check, with a stand-in for `wsl.exe` that installs nothing, and the same step with the real
  one. No whole phone was made with this version.
- Thread placement, by asking for it on this PC and reading every thread's setting; the iPhone 16 started.
  Speed was not measured, and no processor with few performance cores was available. Without asking, this PC
  uses the same cores as before.
- The installer replaced 0.5.4. The installed copy started the iPhone Duo; folding, unfolding and taps in both
  positions worked. The first tap after the start did nothing, as in 0.5.4.

Not solved: AMD graphics. The failure on a Radeon 780M is not understood yet and will probably still happen.

## 0.5.4 — 2026-12-08

### Changed

- A folded iPhone Duo's window is as high as the unfolded one and about half as wide, so icons keep
  nearly the same size. Before, both windows were about equally large. Checked on 2026-12-08 on the test
  machine: three cycles at the starting size and one each at 50% and Fit to screen. Six of seven taps
  after folding or unfolding opened the right app; the first, about five minutes after the start, did not.

The installer replaced 0.5.3 and the installed copy started the iPhone Duo. Folding, unfolding and folding
again gave the right sizes, and taps opened Settings, except the first one, four to five minutes after the
start. In both starts the first tap after folding did nothing within nine seconds and the same place
worked later; this is the known slowness after a start (see 0.5.3).

The emulator is the one from 0.5.3; only the window script changed. An iPhone 16 was not started with
this version.

## 0.5.3 — 2026-12-08

### Added

- **iPhone Duo.** The maker asks which phone to make: iPhone 16 (iOS 27.0.1) or iPhone Duo
  (iOS 27.1). Each has its own folder. See [Which phone](docs/guide/phone-folder.md#which-phone).
- **Phone > Fold / Unfold** (Ctrl+F) on an iPhone Duo. Open, the phone shows its wide inner display and
  the window turns with it. Folding locks the phone, as iOS does it.
- A list of phones. With one phone the app starts it as before; with two or more it shows the list
  with the last one selected. **Phone > Switch phone...** shuts the running phone down and opens the
  list. One phone runs at a time. The phone used so far is in the list by itself.
- **Install iOS again** in the maker repeats only the part after the firmware was prepared, on a blank
  disk.
- **Help > The phone does not start** opens the troubleshooting page.

### Fixed

- A phone made in a run that was stopped and resumed could end in iOS's recovery mode with a black
  window ([issue 5](https://github.com/atomsprout/vphone-windows/issues/5)). If the step that changes
  iOS was interrupted, the disk is in an unknown state; the maker now installs iOS again on a blank
  disk instead of going on with it. Before copying it checks that the phone is set to start by itself.
  Whether this was the reporter's cause is not confirmed; a phone with a blank disk gives the same log.
- The window says when the phone is in recovery mode and what to do, instead of staying black.
- The maker refuses a folder that is not empty or already holds a phone before it starts, not hours later.

### Changed

- The window title names the phone, for example "vphone-windows: iPhone 16".
- The Start menu entry **Phones** replaces **Choose VM folder**.

### Verified (one machine, i9-14900F, NVIDIA, Windows 11)

- An iPhone Duo was made with the maker in two runs. The first was stopped on purpose while iOS was
  being changed; the second installed iOS again by itself and finished. With the firmware already
  downloaded, the second run needed 3 h 58 min to install and change iOS and 5 min 39 s to copy and
  check. More than two hours of that went into one Duo-only change to the system cache.
- The Duo finished its first start in about 14 minutes. Unfolding and folding worked in three cycles
  in a row with two taps after each, all six on the right app. Settings, opened folded, stayed open
  when unfolded and changed to two columns. Maps drew. Shut down while open, the phone came back open,
  and the window turned by itself.
- Switching from the Duo to an iPhone 16 and back to the list. Start from the list, a list with a
  missing phone, an existing 0.5.2 setup with one phone, and the recovery-mode message on a phone with a blank disk.
- The installer replaced 0.5.2 and started its one phone, an iPhone 16, directly. The installed copy
  started the iPhone Duo; folding, unfolding, taps in both positions and `-Stop` worked.
- After the release, with the installed 0.5.3 (2026-12-08): an iPhone 16 made as the second phone in an
  existing build environment took 1 h 55 min including its firmware download, plus 3 min 40 s to copy
  and check. Installing iOS again from that finished phone into a new folder, with `-Reinstall`, took
  1 h 33 min plus 5 min. Each phone was started once: Settings opened and the phone shut down. The
  second one had Settings open 13 to 14 minutes after its first start. The PC was locked, so both were
  checked with the phone's own screenshots, not with the mouse.
- Also after the release: two `.ipa` files on the iPhone Duo, see
  [compatibility](docs/compatibility.md#on-the-iphone-duo).
- Not verified: the **Install iOS again** box in the maker's window on a finished phone (the command line
  was used), playing a game on the iPhone Duo, and any other PC.

Known: the iPhone Duo is slower after a start than the iPhone 16. Its Home Screen process answered
after 2 min to 2 min 15 s in three starts, the iPhone 16's after about 1 min 35 s in two. For two to three
minutes after that the Home Screen can stand still; a tap in that time can be carried out late or not at
all, and iOS can close an app that does not answer in time. In three starts, about four minutes in, a tap
opened Settings after 4 and 8 seconds and once not within 8 seconds. Give it five minutes.

Known: while an iPhone Duo is made, the log says that the `text_recognition_ane` patch step failed.
The phone starts without it.

## 0.5.2 — 2026-12-07

### Added

- **Phone > Game controls** turns keys and a game controller into touches. A profile is a small text
  file that says which key presses which place on the screen; two examples are included, and
  **Show mouse position** gives the coordinates. See the
  [guide](docs/guide/game-controls.md).
- **View > Rotate left / Rotate right** (Ctrl+Left, Ctrl+Right) turns the picture for a game that
  draws in landscape, and the window takes the new shape. iOS itself is not told to turn.
- More than one finger: hold Ctrl and drag to pinch. Keys, controller and mouse together can hold up
  to four fingers.

### Measured

- osu! 2026.1204.0, a Metal game, in landscape: its 2:05 tutorial level was finished with an accuracy
  of 97.65% and a longest combo of 72. A script moved the real Windows mouse after the level's note
  file, so this shows that touches arrive in time, not how it feels to play. 54 frames per second in
  the median second, 49.7 on average, 25 in the slowest. Left alone, the same level ran at about 60.
  See [compatibility](docs/compatibility.md).

### Verified (one machine, i9-14900F, NVIDIA, Windows 11)

- On a running phone, before packaging, with the same source: rotation both ways, clicks in landscape,
  pinch zoom and a WASD stick in Maps, a mapped key that pressed osu!'s retry button, Reload, Edit and
  Show mouse position.
- The installer replaced 0.5.1, brought the example profiles and started an existing phone. Both
  examples loaded, Edit copied one into the phone folder, and the rotation menu was accepted.
- RetroArch 1.21.0: its menu answers to taps. Four taps, sent through QEMU, each opened what they should.
  0.3.0 had recorded that taps did not register; the cause of the difference was not looked for. No
  core was run.
- Automatic checks: the five unit tests of the key mapping and the two scripts in `app/tests`. The
  other tests of the graphics library do not compile on Windows.
- Not verified: a real game controller (none was available), a touch screen on the PC, and any game
  other than osu!. Not repeated for this release: making a phone, export and import.

Known: on its first start after installing, osu! still showed a black screen after about 45 seconds and
drew later. A few white specks appear in its artwork.

Known: Maps, reported for 0.5.0 as black on its first opening after a start, drew at once in one new
try. It does not happen every time.

## 0.5.1 — 2026-12-07

### Fixed

- The phone starts on processors with fewer than eight usable threads. The launcher gave it eight
  guest CPUs in every case; with fewer host threads than that, iOS stood on a black screen for ten
  minutes and more ([issue 3](https://github.com/atomsprout/vphone-windows/issues/3), an Intel Core
  Ultra with four performance cores). Without `-Smp`, the default is now the number of threads QEMU
  may use when that is lower than eight, and never fewer than two: performance-core threads on a
  hybrid processor (contributed in
  [pull request 4](https://github.com/atomsprout/vphone-windows/pull/4) by CLANKAK-DEV, with thanks),
  otherwise all threads.
- `-AllCores` now also turns off QEMU's own placement on performance cores (`VPHONE_CPUS=all`).

Reproduced on the i9-14900F by holding QEMU to four performance cores without their second threads:
with four guest CPUs the phone was unlocked after 35 and 33 seconds in two starts; with eight, in one
start, it was not up after 20 minutes, and answered 19 seconds after the limit was lifted.

### Changed

- The emulator computes SHA-256, which iOS uses to check signatures and data, with the host
  processor's SHA instructions where it has them. One round instruction took 4.8 ns instead of
  8.7 ns, and the results matched QEMU's C code for one million random inputs. Nothing a person
  notices became faster: installing osu! over itself took 21.3 and 18.5 seconds, and 20.5 and 17.2
  with 0.5.0.

### Tried and left out

- Letting an idle guest CPU watch for work for 50 microseconds before it sleeps. Opening apps was
  not faster and the idle phone used more of the host processor.

Opening an app is not faster on the test machine. In the 0.5.0 profile the emulator's own code has no
single large item left: address translation is 11%, spread over many functions, and the translated
iOS code itself is 58%. The aim of 2.5 seconds for opening an app again was not reached.

### Verified (one machine, i9-14900F, NVIDIA, Windows 11)

- The installer replaced 0.5.0 and started an existing phone with eight guest CPUs as before; the
  control service answered after 28 seconds.
- Settings, Safari and Calendar opened and drew. Chosen in the menu: screenshot, pause and continue,
  Home. During 10 seconds after the start the window answered within 33 ms.
- With four guest CPUs on four cores, Settings, Safari and Calendar opened and drew too.
- Not repeated for this release: making a phone, export and import.
- Not verified: a machine that really has fewer than eight usable threads, and the start with fewer
  than four guest CPUs.

## 0.5.0 — 2026-12-07

### Fixed

- The window no longer freezes. It asked iOS questions on its own thread and waited for the
  answers, so the menu was dead while the phone was busy, most of all just after a start. All
  requests, including the menu actions, now run in the background. Measured by sending the
  window a message every 10 ms during a start: 0.4.1 was frozen for 48.8 of 75 seconds, up to
  5 seconds at a time; this version for 0.03 of 80 seconds.

### Added

- **Phone > Pause** (Ctrl+P) stops the whole phone and continues it later from the same picture.
  Paused, the emulator used 0.02 processor cores and kept its memory. Longer pauses than three
  minutes have not been tested.
- Developer tools: repeated launches in `tools/bench.py`, `tools/ab.py` to compare builds over
  several starts, and `tools/profile-cpu.py`, a sampling profiler that needs no administrator.

### Changed

- QEMU is built with a profile of its own use (PGO). Functions that run often are laid out and
  inlined accordingly. The difference in opening apps was within the noise between starts; see
  [benchmarks](docs/benchmarks.md#opening-apps-with-041-and-with-the-profiled-build).
- Graphics pipelines used before are prepared at the next start. This existed but never ran for a
  phone started from the Start menu. No difference in speed was measured.

### Measured

- Where the time goes while an app is opened again and again: 58% in translated iOS code, 11% in
  address translation, 6% in locks and waking threads. Details in
  [benchmarks](docs/benchmarks.md#where-the-guest-cpus-time-goes-while-opening-an-app).

### Verified (one machine, i9-14900F, NVIDIA, Windows 11)

- The installer replaced 0.4.1 and started an existing phone. During the 70 seconds from 12 seconds
  after the start, the window always answered within 30 ms.
- Chosen in the menu: volume, screenshot, lock and Home, pause and continue, shut down. The Apps
  list, opening an app from it, and shutting down a paused phone were checked with the same
  window code before packaging. Settings, Calendar and Safari opened and drew.
- Not repeated for this release: making a phone, export and import, installing an `.ipa`.

Known: **Phone > Mute** reports an error on the test phone; the same request sent without the
window fails in the same way.

Known: Maps stayed black the first time it was opened after a start, and drew normally after it was
ended and opened again. The emulator of 0.4.1 did the same with the same phone.

## 0.4.1 — 2026-12-07

### Changed

- Auto-lock is left as iOS has it. A new phone locks itself after a minute, like a real one.
  0.3.3 and 0.4.0 tried to set it to Never at the end of the first start, but iOS could discard
  that, and 0.4.0 kept unlocking the phone during the first session. Both are removed.
- When the phone is locked, the status bar says **Locked: press Ctrl+H to unlock**.
- To keep the screen on, choose **Phone > Auto-lock > Never** once. It stays after a restart.

The WSL tools archive is unchanged; the maker downloads it from the 0.4.0 release.

### Verified (one machine, i9-14900F, NVIDIA, Windows 11)

- A new phone finished its first start in about 13 minutes, locked itself about two minutes
  later, and the status bar said so. **Phone > Home** (Ctrl+H) in the menu unlocked it.
- Settings > Display & Brightness > Auto-Lock > Never, chosen in iOS on that phone: it took effect
  after going back one page, the phone was not locked two minutes later, and the setting was
  still there after a restart.
- **Phone > Auto-lock > After 5 minutes**, chosen in the menu, was still set after a restart
  (tested with an earlier build of 0.4.1 that has the same menu code).

### Not verified

- The other limits listed for 0.4.0 still apply.

## 0.4.0 — 2026-12-07

### Added

- The maker creates its own Ubuntu 26.04 WSL2 environment, named `vphone-make`.
  No setup of the user's own Linux distributions is needed.
- Prebuilt tools for Ubuntu 26.04 x86-64, made by `setup/prebuilt.sh` in the
  vphone-linux fork. The archive contains no Apple software.
- APFS modules for WSL kernels 6.18.58.1, 6.18.54.1, 6.18.33.2, 6.6.114.1 and
  6.6.87.2. Setup builds a module when no matching module is available.
- **Phone > Export phone...**, **Open an exported phone...** and `-Export` for
  moving a phone to another PC. An exported phone contains Apple software and
  personal data; it must not be shared or published.
- [Source-only research on making a phone without WSL](docs/research-no-wsl.md).

### Changed

- The default maker downloads tools instead of compiling them on Ubuntu 26.04
  x86-64 with a matching module. `-Build` compiles instead; `-Tools` selects a
  local archive. `-Distro` explicitly selects an existing distribution.
- Allow 150 GiB free when making the phone and environment on one drive:
  80 GiB for the environment and 70 GiB for the Windows phone destination.
- **Phone > Auto-lock** now takes effect within about 20 seconds instead of from the next start.
- After a new phone's first start, the window unlocks the phone again when it locks itself.
  Before, it went dark after a minute and stayed dark. Auto-lock Never still counts from the
  next start, so in that first session the screen goes dark about once a minute for some
  seconds, and **Lock** does not hold.
- The maker makes WSL give back its memory before it reports that the phone is ready. Without
  this, a phone started right after the copy failed once with "Insufficient system resources".
- **Remove the build environment afterwards (frees about 60 GB)** or
  `-RemoveDistro` removes `vphone-make` after a successful copy. The user's own
  distributions are not removed. See the [guide](docs/guide/phone-folder.md).

### Verified (one machine, i9-14900F, NVIDIA, Windows 11, WSL2 kernel 6.18.58.1)

- The maker made a phone from nothing in its own new `vphone-make` environment, with the
  prebuilt tools from a local file, in one uninterrupted run of about 2 hours 11 minutes:
  tools and packages 47 seconds (about 20 minutes when compiling), firmware download,
  restore and patching 2 h 06 min 52 s, copy and check 2 min 53 s.
- The installed 0.4.0 started that phone; it finished the first start by itself in about
  13 minutes.
- Export of a set-up phone: 7 minutes, a 13 GB file. Import: 3 min 40 s. The imported phone
  started to the home screen on the same machine. This used the command-line script.
- **Phone > Auto-lock**: 2 minutes, 5 minutes and Never, chosen in the menu; the phone
  reported each new value within about 20 seconds.
- The installed maker downloaded the tools from this release, checked them and prepared a new
  environment: 1 min 46 s for the download, 45 seconds for the packages. That run was cancelled
  when the firmware download began.
- `-RemoveDistro` removed `vphone-make` after the copy and left the other distributions alone.
- The two fixes above, with another new phone made in an existing distribution: the maker waited
  for the memory, the phone started at once, finished its first start in about 13 minutes and
  still answered ten minutes later. In 30 screenshots taken over those ten minutes, 5 were
  dark and 2 could not be taken.

### Not verified

- Moving and opening a phone on a second PC.
- AMD/Intel GPUs, other CPUs and Windows 10.
- The four non-current kernel modules were built but not loaded.
- The installer is not signed.
- The export and import dialogs were not clicked by hand.

## 0.3.3 — 2026-12-07

### Fixed

- Fork: setup now finds Ubuntu's usbip through the linux-tools directory symlink.
  The old search missed it on every clean Ubuntu install, preventing restore for new users.
  Setup stops with a clear message if there is no working usbip.
- The maker stops leftover usbip-autoattach.sh and usbmuxd-32k helpers in every running
  WSL distribution before making the phone and before copying it. All WSL2 distributions
  share one network and kernel; helpers in another distribution could take the phone's USB
  device and break the restore.
- Fork: downloads of Swift, rustup, the SSH ramdisk and the release bundle are retried
  and resumed. Restore is tried up to three times. A failure
  reported by the device stops the restore attempt instead of leaving it waiting indefinitely.

### Changed

- The first start is always left to Windows with `create-vm.sh --no-first-boot`.
  The window waits for iOS data preparation, skips the setup assistant, unlocks, and sets
  Auto-lock to Never from the next start.
- The maker copies Disk.img as a sparse file: 64 GB logical size, but only the used part
  takes space. It compares nvram.bin, ecid and config.plist completely, checks the disk
  size and compares 256 sampled 1 MB places in the disk image, rather than the whole disk.
- The maker shows elapsed times for steps. `app\vphone-make.ps1 -Distro NAME` selects a WSL
  distribution; without it, the default distribution is used.
- **Phone > Background services > Fewer (no Siri, Wallet, Find My, App Store...)** applies
  the trimmed service profile, keeping Weather and `com.apple.generativeexperiencesd`.
  **All** restores disabled services. Both take effect from the next start.

### Verified (one machine, i9-14900F, NVIDIA, WSL2 kernel 6.18.58.1, fresh Ubuntu 26.04)

- On 2026-12-07, the maker made a phone from nothing on newly installed Ubuntu 26.04 that
  had never been used. It was stopped and resumed several times while the problems above
  were found and fixed. This was not one uninterrupted run.
- Installing packages and building tools took about 20 minutes. Final resumed run:
  setup check 2 min 24 s; restore plus firmware install 1 h 43 min 52 s;
  copy and check 4 min 21 s.
- The window finished the new phone's first start by itself: iOS prepared its data, the setup
  assistant was skipped and the home screen appeared about 13 minutes after the start (it took
  about 45 minutes for the 0.3.2 test phone). Most app icons appeared as grey squares for
  the first minutes. Auto-lock Never was stored and applies from the next start.
- **Background services > Fewer**, chosen in the menu: 5 disabled services became 141, and the
  phone started normally with them; **All** was chosen afterwards.
- The 0.3.3 installer was installed and started the new phone: home screen with all icons,
  Auto-lock Never in effect. QEMU and the graphics libraries are the 0.3.2 builds; their
  pinned sources did not change.

### Not verified

- One uninterrupted run from start to finish.
- The copied folder on a second PC; AMD/Intel GPUs and other CPUs.

## 0.3.2 — 2026-12-06

### Fixed

- **Make a phone folder...** now always uses this project's vphone-linux fork and updates it
  before each run. An original checkout in `~/vphone-linux` is left alone; the fork then lives
  in `~/vphone-linux-atomsprout`. Before, an existing old checkout was used as it was and failed.
- Fork: `create-vm.sh` detects an incomplete GPU driver folder and extracts it again
  ("The GPU driver ... is incomplete or invalid").
- A phone whose first start did not finish in WSL now finishes it on Windows: the window waits
  for iOS to prepare its data, then skips the setup assistant. The phone-folder script
  continues to the copy when only that WSL first start fails.
- The first-start page links to the install guide on the new site.

### Verified (one machine, WSL2 kernel 6.18.58.1, Ubuntu 26.04)

- The fork's `setup.sh` ran end to end from a fresh clone in 21 minutes, with system packages
  and the Swift toolchain already installed; the APFS module loaded.
- The fork's `create-vm.sh` built a new phone from `sanity` through `cfw` (restore and
  firmware install) in about 1 hour 50 minutes with the firmware already downloaded. Its last
  step, the first start inside WSL, stopped in the graphics library with WSL's software Vulkan
  driver (llvmpipe). The folder was copied to Windows, where the first start completed
  (about 45 minutes) and the phone reached the home screen after the setup assistant was
  skipped through the control channel.

### Not verified

- The new first-start handling in the window and the changed phone-folder script were not run
  end to end; the steps they automate were done by hand as described above.
- A first run on a clean Ubuntu, and the repair of an incomplete GPU driver on a real case.

### Documentation and site

- Docusaurus site under `website/`, English only: a fuller Getting started (requirements,
  install, why there is no ready-made phone, make a phone folder, first start, daily use,
  install apps, troubleshooting, FAQ), how it works with diagrams, a website build guide, two
  blog posts, and a home page with a video. `AGENTS.md` for contributors and coding agents.

## 0.3.1 — 2026-12-06

- Build from the pinned atomsprout forks under `external/` with `build/build.sh`;
  optimized and assertions-enabled builds keep output outside the submodules.
- Packaging and the launcher default to `_work/out`, with legacy executable fallbacks.
  Source archives use submodule commits. Old patches and build scripts are removed.
- New phone folders use atomsprout/vphone-linux branch `vphone-windows`, with pinned
  smaller forks and the WSL Makefile detection fix. Existing checkouts stay as is.
- Build instructions, licensing notes and both READMEs describe the fork layout and
  correct the earlier explanation of the linux-apfs-rw setup failure.

## 0.3.0 — 2026-12-06

### Added

- First-start **Make a phone folder...** button: drives WSL2, resumes completed steps and
  shows a live log. It grants the Linux user password-free sudo for the run and removes it after.
- **Phone > Auto-lock**: Never / 2 / 5 minutes; applies from the phone's next start.
- `tools/try-app.py`, `tools/crash-summary.py` and [app/game compatibility results](docs/compatibility.md).

### Changed

- Install progress and plain failure reasons appear in the status bar.
- SpringBoard's `FBLaunchWatchdogScale` is set to 10 automatically, from the phone's next
  start, so the launch watchdog gives slow-starting apps more time.
- The 0.4 and 0.5 plans follow the compatibility results: measure actual play, investigate
  system OpenGL ES, then RetroArch touch and the remaining input and sound work.

### Found

- All ten tested unencrypted apps installed. Metal apps drew correctly as far as tested,
  including RetroArch through MoltenVK. OpenGL ES apps failed; the two SDL2 black screens
  likely have the same cause, but that is unconfirmed. No missing Metal feature was found
  in the two Metal apps tested.
- The watchdog killed RetroArch and osu! before the scale change; both then started.
- Menus ran at 40–100 frames/s; speed was not the first blocker. RetroArch menu taps did not
  register. Gameplay speed remains unknown.
- Upstream `setup.sh` checked only whether `/lib/modules/<release>/build` exists.
  Newer WSL can mount it with only `include/` and no Makefile, causing linux-apfs-rw
  to fail with "No targets specified and no makefile found". Nothing was missing or
  deleted on the machine. Making a phone folder with this project's vphone-linux
  fork avoids this: it builds against Microsoft's kernel source when the Makefile
  is absent.

### Not done

- No osu! song or RetroArch core was run; none of the tested apps was played through.
- Only steps 1–4 of the phone-folder button were exercised on the test machine. The
  multi-hour build and the copy were not run through the button.
- Testing with an AMD graphics card or a CPU without efficiency cores: no such hardware
  was available. Dropping a file on the phone picture and the Apps dialog remain untested by hand.

## 0.2.0 — 2026-12-06

### Added

- Install apps from **Phone > Install app...** or by dropping an `.ipa` onto the window,
  the phone picture included. Only app files that are not encrypted work.
- **Phone > Apps...** lists installed apps, opens them and asks before removing them.
- Performance-core pinning by default; `-AllCores` uses all host cores.
- `vphoned.py services`, `install`, `apps`, `uninstall`, `put` and `get` commands.
- `tools/bench.py` measures idle CPU, app launches and scrolling; `docs/benchmarks.md`
  records results and comparisons.
- The QEMU patch names its threads on Windows; `tools/thread-cpu.ps1`
  reports CPU time by thread name.

### Changed

- The packaged QEMU uses the original optimized build script (now replaced by `build/build.sh`), a separate `build-opt`
  directory with `-O3 -DNDEBUG -DG_DISABLE_ASSERT`. Use the normal build when chasing a bug:
  assertions are off in the packaged build.

### Measured

- With `tools/bench.py`, from the launch call six minutes after boot, trimmed services and performance-core pinning: apps appear in about 3.5–5 s, scrolling is about 70 frames/s, idle is 0.4–0.6 host cores (0.58–0.69 before). Earlier figures used a different method: from a tap, early after boot, default services, no pinning. It remains slow compared with a real phone and slower in the first minutes after boot.
- Repeat launches are about 7% faster with the optimized build (3.3 versus 3.5 s); first launches and scrolling show no difference outside noise.
- Launches are a serial chain in the guest (2.4 of 8 guest CPUs busy) and do not respond to host settings; graphics threads use under 5% of host CPU.

## 0.1.1 — 2026-12-05

Makes the first start understandable. No change to the emulator.

### Added

- First start shows a page that says what a phone folder is, links to the step-by-step guide and
  to Apple's firmware file, and has the button to choose the folder. Before, only a bare folder
  picker appeared.
- A folder without `Disk.img`, `nvram.bin`, `ecid` or `config.plist` is refused with a message
  that says what is missing, instead of failing later.
- README (English and Chinese) and the site have a step-by-step setup guide with the firmware
  addresses, daily use and a troubleshooting table.

## 0.1.0 — 2026-12-05

First release. iOS 27.0.1 boots to the home screen on native x86-64 Windows with GPU rendering,
in one window with a menu bar and a status bar. There is an installer for the emulator; the phone
image is still made by the user.

### Added

Emulator and graphics:

- Native Windows build of the `qemu-vphone` fork (patch against `be35519`):
  - Linux-only code paths made portable.
  - Guest RAM allocated as a pagefile-backed section so the graphics library can map it again.
  - Automatic placement on performance cores and opt-out of power throttling.
  - `apple-gfx` passes the RAM section handle to the graphics library on Windows.
- Windows host support for the reims-vgpu and metal2vulkan forks (patches): memory views over the
  guest RAM section, Win32 Vulkan surface, threads, clocks. Builds for
  `x86_64-pc-windows-gnullvm`.
- QEMU device `virtio-vsock-user-pci`: relays a local TCP port to guest vsock ports, so the
  control daemon inside iOS (vphoned) is reachable on Windows.
- QEMU device for the Apple virtual-platform power source (PCI 106b:1a07). iOS shows a battery
  level; charge and connection can be changed at run time (`/machine/battery`).
- A virtio sound device on the machine; iOS plays sound through it. Machine options `sound=off`
  and `audiodev=<id>`.

The phone window:

- One window: a menu bar on top, the iPhone picture, and a status bar at the bottom. It appears
  as soon as the phone starts.
- Phone menu: Home (Ctrl+H), Lock / Wake (Ctrl+L), Volume up (Ctrl+Up), Volume down (Ctrl+Down),
  Mute (Ctrl+M), Screenshot (Ctrl+S), Open screenshot folder, Shut down.
- View menu: Actual size, 75%, 50%, Fit to screen. The window can be resized and the picture
  scales with it. It opens at a size that leaves part of the screen free.
- Help menu: Website, Discord, Telegram, Report a problem, Check for updates, About.
- The status bar shows what iOS is doing ("iOS is starting", "Ready"), the result of an action
  (the volume level, the path of a saved screenshot) and the current zoom.
- Closing the window asks, then shuts iOS down cleanly.
- New-version check: when the window opens it asks GitHub's public release list once whether a
  newer version exists and, if so, shows "Version X is available" as a link in the status bar.
  Help > Check for updates does the same on demand. Nothing is sent except that request.
- An icon (`app/vphone.ico`, drawn by `installer/make-icon.ps1`) for the window, the taskbar, the
  shortcuts and the installer.

Launcher, tools and packaging:

- Launcher `app/vphone.cmd` / `app/vphone.ps1`. It waits for iOS, sets the clock and unlocks.
  `vphone.cmd -Stop` shuts iOS down cleanly. Switches `-Gui` and `-ChooseVM`; the chosen VM
  folder is remembered in `%APPDATA%\vphone-windows\vm-folder.txt`.
- `app/vphone-ctl.ps1` and `app/vphoned.py`: buttons, unlock, clock sync, screenshot, location,
  process list, shutdown. `vphone-ctl.ps1 -Attend` / `-Bar` opens the phone window.
- `app/package.ps1`: makes a self-contained portable folder (the QEMU build, its DLLs and the
  launcher) that runs without MSYS2.
- A Windows installer, `vphone-windows-<version>-setup.exe`, built by `installer/build.ps1` from
  the NSIS script `installer/vphone-windows.nsi`. The version comes from `app/VERSION`. It
  installs per user without administrator rights to `%LOCALAPPDATA%\Programs\vphone-windows` and
  adds Start-menu shortcuts. It contains the emulator, not iOS.
- Boot script and QMP helpers under `experiments/H-native-boot` (tap, swipe, screenshot,
  frame-rate sampling), and benchmark and profiling helpers (`bench.sh`, `abtest.sh`,
  `sampler.py`, `stacks2.py`).
- Experiments: TCG benchmark on Windows, Vulkan host-pointer import probe.
- English and Simplified Chinese READMEs; experiment log.
- The project site, <https://atomsprout.com/vphone-windows/>.

### Verified on one machine (RTX 4080 SUPER, Windows 11)

- Boot to the lock screen in about a minute; unlock; Settings; Safari loading real pages.
- Mouse input on the phone window, verified by a person; keyboard input.
- Clean shutdown in about 20 seconds; lock and wake; volume buttons.
- Weather app and widget with live data (after turning Location Services on and setting a
  location); Calendar widget; video playback in Safari; Camera opens (no picture).
- Sound heard by a person.
- Scrolling Settings averages about 59 frames per second once the phone is idle after boot,
  measured with the graphics library's own frame counter. Cold app launches take 10–15 seconds
  at 12–19 frames per second.

### Known limits

- Sound is quiet; the volume is not tuned yet.
- Camera shows no picture.
- The installer has no phone image. VM images are still made in WSL2.
- The window is drawn by a helper process. If that helper is closed forcibly, the picture goes
  away while iOS keeps running; `vphone.cmd -Stop` still shuts it down cleanly.
- Tested on one machine only; no long-run stability testing.
