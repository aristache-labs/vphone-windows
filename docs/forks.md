---
title: Forks and upstreams
---

The Windows build uses three top-level submodules under `external/`, pinned to exact commits. The Windows work lives on each fork's `vphone-windows` branch. No patches need to be applied.

vphone-linux, which makes the phone in WSL, is not a submodule. Since 2026-12-09 it is a folder of this repository, `vphone-linux/`, copied from the `vphone-windows` branch of [atomsprout/vphone-linux](https://github.com/atomsprout/vphone-linux) at commit `10764d2`. Its own copies of QEMU, reims-vgpu and metal2vulkan were removed: `setup/setup.sh` links `vphone-linux/qemu`, `reims-vgpu` and `metal2vulkan` to the submodules under `external/`, so Windows and WSL build the same commits. Changes from upstream vphone-linux are copied in by hand. The old fork stays online for released versions that still clone it.

| Part | Where | Licence |
|---|---|---|
| Launcher, window shell, scripts, documentation | This repository | MIT (see [LICENSE](https://github.com/atomsprout/vphone-windows/blob/main/LICENSE)) |
| vphone-linux | The `vphone-linux` folder of this repository, copied from [atomsprout/vphone-linux](https://github.com/atomsprout/vphone-linux); upstream [YahiaAngelo/vphone-linux](https://github.com/YahiaAngelo/vphone-linux) | MIT for its own scripts; dependencies keep their own licences |
| QEMU fork | [atomsprout/qemu-vphone](https://github.com/atomsprout/qemu-vphone), upstream [YahiaAngelo/qemu-vphone](https://github.com/YahiaAngelo/qemu-vphone), based on [ChefKissInc/QEMUAppleSilicon](https://github.com/ChefKissInc/QEMUAppleSilicon); pinned at `external/qemu-vphone` | GPL-3.0 as a whole; the parts ChefKiss wrote are AGPL-3.0; original QEMU code keeps its own licences, mostly GPL-2.0-or-later |
| reims-vgpu fork | [atomsprout/reims-vgpu](https://github.com/atomsprout/reims-vgpu), upstream [YahiaAngelo/reims-vgpu](https://github.com/YahiaAngelo/reims-vgpu), based on [steelbrain/reims-vgpu](https://github.com/steelbrain/reims-vgpu); pinned at `external/reims-vgpu` | GPL-2.0-or-later or LGPL-3.0-or-later, at your choice |
| metal2vulkan fork | [atomsprout/metal2vulkan](https://github.com/atomsprout/metal2vulkan), upstream [YahiaAngelo/metal2vulkan](https://github.com/YahiaAngelo/metal2vulkan), based on [steelbrain/metal2vulkan](https://github.com/steelbrain/metal2vulkan); pinned at `external/metal2vulkan` | GPL-2.0-or-later or LGPL-3.0-or-later, at your choice |
| vphone-cli | [atomsprout/vphone-cli](https://github.com/atomsprout/vphone-cli), upstream [Lakr233/vphone-cli](https://github.com/Lakr233/vphone-cli); fetched at a pinned version by vphone-linux | [MIT](https://github.com/atomsprout/vphone-cli/blob/main/LICENSE) for its own code; bundled dependencies retain their licences |
| linux-apfs-rw | [atomsprout/linux-apfs-rw](https://github.com/atomsprout/linux-apfs-rw), upstream [linux-apfs/linux-apfs-rw](https://github.com/linux-apfs/linux-apfs-rw); fetched at a pinned commit by vphone-linux | [GPL-2.0](https://github.com/atomsprout/linux-apfs-rw/blob/master/LICENSE) |
| usbmuxd | [atomsprout/usbmuxd](https://github.com/atomsprout/usbmuxd), upstream [libimobiledevice/usbmuxd](https://github.com/libimobiledevice/usbmuxd); fetched at a pinned commit by vphone-linux | [GPL-2.0-only or GPL-3.0-only](https://github.com/atomsprout/usbmuxd/blob/master/README.md#license), at your choice; utility files are LGPL-2.1-or-later |



Upstream reims-vgpu and metal2vulkan no longer carry the path iOS needs. On 2026-11-07, the day
after the last upstream merge into our forks, steelbrain/reims-vgpu deleted Apple's paravirtual GPU
protocol, its device and the C API that our QEMU's `apple-gfx` calls (of the 21 `rvg_` functions it
uses, one is left upstream), and moved to a graphics device of its own with its own guest drivers.
Upstream metal2vulkan replaced the runtime our fork runs on with a new one that needs Vulkan 1.3 and
whose tests forbid per-vendor or per-device choices, such as the Radeon RX 9000 default. iOS can only
use Apple's own paravirtual GPU driver, so the forks' `vphone-windows` branches are now maintained
here on their own: they are no longer merged with upstream, and a fix from upstream is ported by
hand where it applies. The QEMU fork's upstreams have nothing newer than our pin. Checked on
2026-12-12.

For 0.5.53 (2026-12-20), metal2vulkan is pinned at `8f60cae`, "memory: a device reference does
not bound a dynamic index to its declared size", on top of `ad8dfcf`: a `device` buffer passed by
reference is no longer bound to the size its shader declares, which turned Flutter's gradients
black (see [Compatibility](compatibility.md#flutter-apps-black-shapes-fixed-in-0553)). Its changed
test passes in WSL; the library suite has the same 320 failures with and without it, all of them
checks that need `spirv-val`, which that environment does not have. A build with it drew Block
Drop and Grimoji in colour and passed `tools/smoke.py` on the NVIDIA test machine.

For 0.5.41 (2026-12-15), metal2vulkan is pinned at `f00c461`, "Radeon RX 7700 XT: also
without maximal reconvergence and quad control", from
[atomsprout/metal2vulkan#5](https://github.com/atomsprout/metal2vulkan/pull/5) (its merge commit
`ad8dfcf` has the same tree): that card gets the reconvergence and quad-control list its report
used. The contributor's test passes; no AMD card was run here. A build with it booted an iPhone 16
on the NVIDIA test machine, where the change does not apply.

For 0.5.35, metal2vulkan is pinned at `dad1d41`, which merges
[atomsprout/metal2vulkan#4](https://github.com/atomsprout/metal2vulkan/pull/4) on top of `085b061`:
on AMD's proprietary Windows driver, fragment colour outputs are declared with 32-bit lanes and
`half` values are rounded in the other form. Its 32 profile tests pass in WSL. A build with it
booted an iPhone 16 with iOS 27.0.1 to the Home Screen on an NVIDIA RTX 4080 SUPER, where the change
does not apply, with no crash and no refused pipeline; no AMD card was run here.

For 0.5.34 (2026-12-12), metal2vulkan is pinned at `085b061`, "Radeon RX 9000: also without
maximal reconvergence and quad control": those cards are made without
`ShaderMaximalReconvergence` and `ShaderQuadControl` as well, where the variable says nothing. Its
test passes in WSL. The `metal2vulkan-runtime` library suite has failures that are there without
this change as well (eight before it, six with it, out of about 1310, in `image_plan`, `exit_guard`,
`driver_defects` and `families`); the count varies from run to run.

For 0.5.33 (2026-12-12), metal2vulkan is pinned at `ae82a16`, "VPHONE_VK_WITHHOLD can also take
the pipeline-library route away", and qemu-vphone at `43f3f0a`, "A code buffer in large pages,
asked for by VPHONE_LARGE_PAGES". Both are switches for finding faults on PCs we cannot test on;
both are off unless the variable names them. reims-vgpu is unchanged.

For 0.5.32 (2026-12-12), metal2vulkan is pinned at `0e33e3d`,
"Take the shaders of Apple's OpenGL ES renderer". It takes the renderer's ES 2/3 and ES 1
shaders and builds its depth texture when the stored channels map to themselves. The
qemu-vphone and reims-vgpu pins are unchanged. See
[Compatibility](compatibility.md#why-opengl-es-fails) for app checks and limits.
The tests added for this change pass on Linux. One older test,
`a_specialization_computes_the_entry_dominator_tree_once`, fails in the full suite both
with and without the change.

The smaller vphone-cli, linux-apfs-rw and usbmuxd forks are dependencies of the WSL phone-creation tools, rather than additional Windows runtime submodules.

Initialize the Windows sources with `git submodule update --init --depth 1`. A recursive clone also fetches the Linux copies and nested dependencies and is much larger. Changing a branch name in `.gitmodules` does not move a pinned commit. See [Build from source](build.md#changing-a-fork) for the update procedure and [Licensing](LICENSING.md) for distribution obligations.

This project is based on vphone-cli and vphone-linux and is not affiliated with them.

## Thanks

Thanks to weishu ([@weishu1024](https://x.com/weishu1024)) for the many discussions we had early on, and for the insights and ideas that came from our discussions.

Thanks to [CLANKAK-DEV](https://github.com/CLANKAK-DEV) for [pull request 4](https://github.com/atomsprout/vphone-windows/pull/4), and to [reiasu2](https://github.com/reiasu2) for the detailed report in [issue 3](https://github.com/atomsprout/vphone-windows/issues/3) behind it. Together they led to the 0.5.1 fix for processors with fewer than eight usable threads. reiasu2 also found, measured and first wrote the placement of threads on processors with few performance cores ([pull request 7](https://github.com/atomsprout/vphone-windows/pull/7)), which 0.5.5 does inside QEMU.
