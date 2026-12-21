# vphone-windows

[English](README.md) | **简体中文**

**[网站](https://atomsprout.com/vphone-windows/)** · **[文档](https://atomsprout.com/vphone-windows/docs/guide/overview)** · **[工作原理](https://atomsprout.com/vphone-windows/blog/2026/12/06/how-it-works)** · **[常见问题](https://atomsprout.com/vphone-windows/docs/guide/faq)** · **演示视频:[iPhone Duo](https://www.youtube.com/shorts/Vtjr6on3_A0)、[iPhone 16](https://www.youtube.com/shorts/Ipp85Rp3m1o)**（网站和文档为英文）

在 x86-64 的 Windows 上,以一个普通窗口应用的形式运行完整的 iOS 27 虚拟 iPhone,画面由本机显卡渲染。

<p>
  <img src="docs/images/window-home.png" width="260" alt="vphone-windows 窗口里的 iOS 27 主屏幕">
  <img src="docs/images/window-settings.png" width="260" alt="vphone-windows 窗口里的设置">
  <img src="docs/images/window-safari.png" width="260" alt="vphone-windows 窗口里的 Safari 打开维基百科">
  <br>
  <img src="docs/images/window-duo-folded.png" width="242" alt="vphone-windows 窗口里折叠的 iPhone Duo">
  <img src="docs/images/window-duo.png" width="500" alt="vphone-windows 窗口里展开的 iPhone Duo">
  <br>
  <sub>上:iPhone 16;下:iPhone Duo,折叠和展开。<a href="https://atomsprout.com/vphone-windows/">网站上有更多截图</a>。</sub>
</p>

> **状态:0.5.55 (2026-12-20),早期可行性验证。** 目前只在一台机器上能启动、能用。模拟器有安装包,但手机镜像仍要自己做。速度不快,只测了几个小时。使用前请先看[能做什么](#能做什么)和[已知限制](#已知限制)。

## 这是什么

vphone-windows 是 [vphone-linux](https://github.com/YahiaAngelo/vphone-linux) 这套方案的原生 Windows 移植。运行时不经过 WSL,也不经过 Linux 虚拟机。

| 层 | 谁来做 | 本仓库做的 Windows 工作 |
|---|---|---|
| CPU | QEMU 的 TCG 把 arm64 指令翻译成 x86-64 执行(`qemu-vphone` 分叉) | 用 MSYS2/Clang 原生构建;客户机内存改成可共享的内存段;在大小核 CPU 上自动选性能核 |
| 显卡 | `apple-gfx` 设备 → reims-vgpu → metal2vulkan → Windows 的 Vulkan 驱动 | 给两个库加 Windows 支持(内存视图、Win32 窗口表面、线程、时钟) |
| 窗口和输入 | 图形库打开的 SDL3 窗口;USB 触摸和键盘 | 启动器、QMP 辅助脚本 |
| 虚拟机镜像 | vphone-linux 的 `create-vm.sh`(固件恢复和修补) | 仍在 WSL2 里制作,做好后拷到 Windows |

本项目与 vphone-cli、vphone-linux 没有隶属关系,名字相近是因为目标相同。

## 能做什么

只在一台机器上测过:Windows 11,Intel 大小核 CPU(用 16 个性能核线程),32 GB 内存,RTX 4080 SUPER,iOS 27.0.1(iPhone17,3 镜像,2 倍缩放)。从 0.5.3 起,iPhone Duo(iOS 27.1)也能启动、触摸和折叠;下面的速度数字不是它的,它更慢。

- 约 1 分钟到锁屏;启动器随后自动对时并解锁。
- 主屏幕、设置、Safari(真实网页)、天气(真实数据)、主屏幕小组件、Safari 里播放视频。
- 声音:iOS 通过 virtio 声卡出声。从 0.5.7 起在电脑这边放大 4 倍。
- 用鼠标在窗口上触摸(点按、滑动、长按),以及键盘输入。
- 状态栏电池电量:来自模拟的电池,运行中可以改电量和是否接电。
- 一个带图标的窗口:iPhone 16 默认在实时画面周围显示悬浮的 OpenFrames 手机边框,上方是圆角标题和菜单栏,下方是圆角状态栏。点击菜单按钮会打开含 Phone、View 和 Help 的下拉菜单。其他机型仍使用经典窗口。
  - **Phone** 菜单:Home(Ctrl+H)、Lock / Wake(锁屏/唤醒,Ctrl+L)、Volume up(音量加,Ctrl+Up)、Set location...(设置位置)、Use this PC's location(使用这台电脑的位置)、Volume down(音量减,Ctrl+Down)、Mute(静音模式,Ctrl+M)、Screenshot(截图,Ctrl+S)、Open screenshot folder(打开截图目录)、Pause(暂停/继续,Ctrl+P)、Shut down(关机)。
    **Phone > Auto-lock** 可选 Never(从不)、2 分钟、5 分钟。
  - **View** 菜单:Actual size(原始大小)、75%、50%、Fit to screen(适应屏幕)。窗口也可以拖动边框调整大小,画面跟着缩放。窗口打开时的大小会给屏幕留出一部分空间。
    iPhone 16 的 View 菜单可选择六种边框颜色,也可切换到经典窗口。应用会记住视图和颜色;首次启动默认黑色边框。
  - **Help** 菜单:Website、Discord、Telegram、Report a problem(报告问题)、Save logs for a report(保存日志,用于报告问题)、Check for updates(检查更新)、About。
  - 状态栏显示 iOS 当前的状态("iOS is starting"、"Ready")、操作的结果(音量大小、截图保存到哪里)、安装进度、直白的失败原因和当前缩放比例。
- 新版本检查:窗口打开时会向 GitHub 的公开发布列表查询一次有没有新版本,有的话在状态栏里显示一个 "Version X is available" 链接。Help > Check for updates 可以随时再查一次。除了这一次请求,不发送任何别的东西。
- 正常关机:关窗口时会先询问,然后正常关闭 iOS;Phone > Shut down 和 `app\vphone.cmd -Stop` 也一样(约 20 秒)。
- **速度:滚动流畅,打开应用慢**,整体比真手机慢:

| 测试机上的 iPhone 16 | 实测 |
|---|---|
| 启动到主屏幕进程有响应 | 约 1 分 35 秒;新手机的第一次启动用了 12 到 14 分钟 |
| 启动调用后应用出现 | 约 3.5–5 秒(设置曾到 5.53 秒) |
| 已打开的应用里滚动 | 约 70 帧/秒 |
| osu! 教程关,由脚本操作 | 每秒帧数中位数 54,最慢的一秒 25 |
| 主屏幕空闲 | 占 0.4–0.6 个主机核 |

应用、滚动和空闲的数字:开机 6 分钟后、精简后台服务、QEMU 绑定性能核。开机后的前几分钟更慢。这些数字来自不同的 0.x 版本;测法见 [docs/benchmarks.md](docs/benchmarks.md)。iPhone Duo 更慢:主屏幕进程 2 分到 2 分 15 秒才有响应,约五分钟后才稳定下来;它的应用打开时间和帧率还没有测过。

<p>
  <img src="docs/images/home-weather.jpg" width="200" alt="主屏幕:电池和天气小组件">
  <img src="docs/images/weather.jpg" width="200" alt="天气">
  <img src="docs/images/video.jpg" width="200" alt="Safari 里的视频">
</p>

当前测量见 [docs/benchmarks.md](docs/benchmarks.md),早期记录见 [docs/experiment-log.md](docs/experiment-log.md)(英文)。

## 游戏和应用

十个应用在测试机上的结果见[应用和游戏兼容性](docs/compatibility.md)(英文)。它们都安装成功。
Metal 应用在已测试的范围内可以工作,包括通过 MoltenVK 使用 Metal 的 RetroArch。从 0.5.32 起,已测试的 OpenGL ES 应用也能绘制:ClassiCube 能进入生成的世界;PPSSPP 不用改设置就能显示 OpenGL ES 主菜单;VCMI 显示语言页,Delta 显示空的 Games 页面,iDOS 显示 DOS 提示符。Phira 能绘制并响应触摸,但有字母缺失或错误、面板滑动时留下拖影的问题。0.5.32 之前做好的手机需用一次 **Phone > Turn on OpenGL ES...**,然后关机再启动;新手机不需要操作。这次只在 NVIDIA 显卡、iPhone 16 和 iOS 27.0.1 上测试,每个应用看了 30 秒到几分钟,只试到[记录的范围](docs/compatibility.md#why-opengl-es-fails)(英文)。DevilutionX 从 0.5.23 起可以绘制(能开始新游戏,人物能在城镇里走动)。从 0.3.0 起,窗口自动将启动看门狗的倍率设为 10,
从手机下次启动起生效;调整后 osu! 和 RetroArch 都能启动。osu! 的一个关卡已打通,约 54 帧/秒,
由脚本移动鼠标完成。键盘和手柄可以绑定到屏幕上的位置(见[游戏操作](docs/guide/game-controls.md),英文);手柄没有实测。

## 已知限制

- **声音可能有延迟。** 从 0.5.7 起声音放大 4 倍(`VPHONE_SOUND_GAIN`,1 到 16),因为 iOS 输出的音量只有满幅的约二十分之一;延迟还没测过。机器选项 `sound=off` 可以关掉声卡,`audiodev=<id>` 指定 QEMU 的音频后端。
- **相机能打开,但没有画面。** 还没有给它送图像。
- **开机后头几分钟偏慢。** iOS 的后台服务会占用好几个核,这段时间帧率大约低三分之一。
- **新镜像里定位服务是关的。** 手机没有 GPS。**Phone > Set location...**(设置位置)会打开定位服务并设一个位置;**Phone > Use this PC's location** 会设成 Windows 给这台电脑的位置。之后天气会弹一次授权。
- **安装包里没有手机镜像。** 里面是模拟器,不含 iOS。做镜像仍然需要 WSL2 和几个小时。
- **安装包只在一台机器上测过。**
- **窗口由一个辅助进程绘制。** 如果这个辅助进程被强行关掉,画面会消失,但 iOS 还在运行。这时 `vphone.cmd -Stop` 仍然可以正常关机。
- **没测长时间稳定性。**
- 图形库里的 Windows 代码是新写的,只审过一部分。

## 用脚本控制手机

镜像里的 iOS 运行着一个控制守护进程(vphoned,来自 vphone-cli)。QEMU 把它暴露在本机的一个 TCP 端口上,有两个小客户端:

- `app\vphone-ctl.ps1`(无依赖):`-Button home`、`-Unlock`、`-Clock`、`-Screenshot f.jpg`、`-Stop`、`-Rpc <方法> -Params '<json>'`。`-Attend` 和 `-Bar` 打开手机的窗口(菜单栏、画面、状态栏),启动器用的就是它们。
- `app/vphoned.py`(Python):以上功能,另有 `location <纬度> <经度>`、`top`(iOS 里最忙的进程)、`methods`(守护进程支持的全部方法)。

电池通过 QEMU 的控制接口设置,例如 `qom-set /machine/battery charge 80`、`qom-set /machine/battery connected false`。

## 怎么跑起来

### 安装和第一次启动

分两部分:程序本身,是一个普通安装包;还有一个装着 iOS 的**手机目录**,需要你自己做一次。程序不会让你选固件文件,你也不用手动挑固件:制作手机目录的脚本会自己从 Apple 下载对应的固件。

**需要:** Windows 10/11 x64;支持 Vulkan 和 `VK_EXT_external_memory_host` 的显卡(只在 NVIDIA 上测过);内存至少 16 GB;WSL2。使用制作手机目录按钮时，同一磁盘需预留 150 GiB 空间（WSL 环境 80 GiB，Windows 手机目录 70 GiB）。Windows 10 尚未验证。

**1. 安装程序。** 从[发布页](https://github.com/atomsprout/vphone-windows/releases/latest)下载 `vphone-windows-<版本>-setup.exe` 并运行。安装包没有代码签名,SmartScreen 会警告:点"更多信息",再点"仍要运行"。它只为当前用户安装,不需要管理员权限,装到 `%LOCALAPPDATA%\Programs\vphone-windows`,并在开始菜单里加快捷方式("vphone-windows"、"Phones"、README、Uninstall)。

没有现成的手机目录可下载：里面会包含苹果的 iOS，本项目无权分发，原因见[为什么没有现成的手机](https://atomsprout.com/vphone-windows/docs/guide/why-no-phone-image)（英文）。

**2. 制作手机目录。** 如果尚未安装 WSL2，在管理员 PowerShell 中运行以下命令，然后重启 Windows。

```powershell
wsl --install --no-distribution
```

打开程序，点击 **Make an iPhone 16**、**Make an iPhone Duo** 或 **Make an iPad mini**。只要电脑检查没有报告问题，制作就在默认目录里开始；窗口里的列表显示各个部分和大约还要多久。
制作工具创建独立的 Ubuntu 26.04 WSL2 环境 `vphone-make`；你自己的 Linux 发行版无需设置，
也不会被移除。默认目标目录是 `%LOCALAPPDATA%\vphone-windows\phone`。
由于所有 WSL 发行版共享内核和网络，制作工具会停止各运行中发行版内本项目残留的 USB 辅助进程。

默认下载适用于 Ubuntu 26.04 x86-64 的预编译工具包；有匹配的 APFS 模块时不编译任何工具。
模块覆盖 WSL 内核 6.18.58.1、6.18.54.1、6.18.33.2、6.6.114.1 和 6.6.87.2；
其他内核会现场构建模块。工具包不含 Apple 软件，由 `vphone-linux` 文件夹中的 `setup/prebuilt.sh` 构建。
`-Build` 改为从源码编译。固件下载合计约 13.5 GB，此外还要下载 Ubuntu 和工具。
固件在你自己的机器上恢复和修补。

日志显示进度。**Cancel** 停止制作；再次选择相同目标目录可接着已完成的步骤继续。
勾选 **Remove the build environment afterwards (frees about 60 GB)**，或使用
`-RemoveDistro`，会在成功复制后移除 `vphone-make`，保留 Windows 手机目录。
不勾选则保留环境以便复用。

**3. 打开手机。** 制作工具复制并检查手机，然后自动选择目录。请将 `Disk.img`（逻辑大小
64 GB）、`nvram.bin`、`ecid`、`config.plist`、`SEPStorage` 和启动 ROM 放在一起。
磁盘使用稀疏存储；小文件完整比较，磁盘检查大小并抽样比较 256 处、每处 1 MB，不比较整个磁盘。

手动 WSL 制作、将环境放到另一磁盘、`-Distro`、`-Tools` 及其他选项见
[手机目录指南](docs/guide/phone-folder.md)和[命令行](docs/command-line.md)（英文）。
0.4.0 的验证记录见[更新日志](CHANGELOG.md)。第二台电脑、AMD/Intel 显卡、其他 CPU
和 Windows 10 仍未验证；四个非当前内核模块已构建，但未加载。

**4. 启动。** 从开始菜单打开 "vphone-windows"。第一次会弹出对话框让你选手机目录:选择直接包含 `Disk.img` 的那一层目录。选过之后会记住。首次在 Windows 启动时，窗口等待 iOS 准备数据，然后跳过设置助理并解锁。新手机一分钟无操作会锁屏：按 Ctrl+H 解锁，或在 **Phone > Auto-lock** 选一次 Never。0.3.3 测试（i9-14900F、NVIDIA、2026-12-07）首次启动约用 13 分钟。已测试手机的后续启动约需一分钟。

**日常使用。** 从开始菜单启动。鼠标点击和拖动相当于手指,键盘可以直接打字。**Phone** 菜单里有 Home、Lock / Wake、音量、Screenshot 和 Shut down;**Phone > Auto-lock** 可选 Never(从不)、2 分钟、5 分钟,约 20 秒内生效。**Phone > Background services > Fewer (no Siri, Wallet, Find My, App Store...)** 应用精简服务配置，保留 Weather 和 `com.apple.generativeexperiencesd`；**All** 恢复已禁用的服务。两者从下次启动起生效。**Phone > Jailbreak > Install Irisin...** 在询问之后给手机装上 Irisin 包管理器;已验证和未验证的内容见[日常使用](docs/guide/daily-use.md#jailbreak)(英文)。**View** 菜单调窗口大小。关窗口时会先询问,然后让 iOS 正常关机。要换另一台手机,选 **Phone > Switch phone...**,或运行开始菜单里的 "Phones";有多台手机时,程序启动会先显示列表。一次只运行一台。在 iPhone Duo 上,**Phone > Fold / Unfold**(Ctrl+F)展开或合上手机。命令行用法:在安装目录里运行 `vphone.cmd -VM <目录>` 和 `vphone.cmd -Stop`。

**搬移手机。** 选择 **Phone > Export phone...** 并指定新的 ZIP 文件名；程序先关机再导出。
在另一台电脑安装模拟器，首次启动页面选择 **Open an exported phone...**，再选择空目录。
使用 `vphone.cmd -VM FOLDER -Export FILE.zip` 前须先停止手机。
导出文件包含 Apple 软件和个人数据，不得分享或发布。在第二台电脑打开仍未验证。
详见[迁移到另一台电脑](docs/guide/move-to-another-pc.md)（英文）。

**安装应用。** 选 **Phone > Install app...**,或把 `.ipa` 拖到窗口上。也可以在安装目录里运行 `python vphoned.py install APP.ipa`。只有未加密的应用文件能用。**Phone > Apps...** 可以查看已安装的应用并移除它们。
状态栏会显示安装进度和直白的失败原因。把文件拖到手机画面上和 Apps 对话框仍未手动测试。

**启动不了时**

| 现象 | 处理 |
|---|---|
| 提示 "VM folder ... has no Disk.img"(或 `nvram.bin`、`ecid`、`config.plist`) | 选错了目录,或者拷贝不完整。运行开始菜单里的 "Phones",点 "Add a phone folder...",选包含这些文件的那一层目录。 |
| 提示 "Stopped in recovery mode: this phone cannot start iOS" | 手机磁盘里没有能启动的 iOS。勾选 **Install iOS again** 重新制作手机;见[恢复模式](docs/guide/troubleshooting.md#recovery-mode)(英文)。 |
| 提示 "already running" | 上一台手机还在运行。用 Phone > Shut down,或 `vphone.cmd -Stop`。 |
| 手机画面在,但没有窗口(没有边框、菜单和底栏) | 手机还在运行时窗口进程被关掉了。再启动一次 vphone-windows:从 0.5.42 起它会给运行中的手机打开一个新窗口。 |
| 窗口黑屏超过几分钟 | 看手机目录里的 `qemu.err.log` 和 `serial.log`。最常见的原因是显卡或驱动不支持 `VK_EXT_external_memory_host`。 |
| `setup.sh` 构建 `linux-apfs-rw` 失败，提示 "No targets specified and no makefile found" | 新版 WSL 可能把 `/lib/modules/<release>/build` 挂载为只有 `include/`、没有 Makefile 的目录。上游只检查目录是否存在；机器上没有丢失或删除文件。用[本项目里的 vphone-linux](https://github.com/atomsprout/vphone-windows/tree/main/vphone-linux)制作手机目录可避免此问题：没有该 Makefile 时，它会改用 Microsoft 的内核源码构建。 |
| `create-vm.sh` 在 `prepare` 步骤因 GPU 驱动报错（"cannot be extracted with a temporary VM yet" 或 "is incomplete or invalid"） | vphone-linux 的检出太旧，或提取出的驱动文件夹缺文件。改用本项目里的 vphone-linux 并更新到最新，见[排错页](https://atomsprout.com/vphone-windows/docs/guide/troubleshooting)（英文）。 |
| 找不到 usbip，或恢复卡住并提示 "Unable to send data to ASR" | 更新程序和本项目的源码。设置脚本现在会沿 linux-tools 符号链接找到 Ubuntu 的 usbip。制作工具会停止所有运行中的 WSL 发行版内残留的 USB 辅助进程；它们共享网络和内核。见[排错页](docs/guide/troubleshooting.md)（英文）。 |
| 其他情况 | 带上这两个日志,到 [Discord](https://discord.gg/eGzEaP6TzR) 问,或者开一个 [issue](https://github.com/atomsprout/vphone-windows/issues)。 |

运行后,程序每次启动会联系 GitHub 一次,检查有没有新版本(见[能做什么](#能做什么))。升级时先关掉手机,再直接运行新的安装包覆盖旧版本:程序会被替换,手机文件夹不会被改动,也不用重做(见 [Update](docs/guide/install.md#update))。模拟器和两个图形库的源码以 `<组件>-<版本>-source.tar.gz` 的形式附在每个发布里。

### 从源码构建

Windows 源码由 `external/` 下的子模块固定版本，无需应用补丁。
源码和构建产物合计预留约 **7 GB**（不含工具、打包输出和手机镜像）。
**首次构建需要几十分钟；以后只重新构建有变化的部分**。
2026-12-06 已在 Windows 11 上验证 release 构建和安装包。
完整步骤、选项和故障排查见 [docs/build.md](docs/build.md)（英文）。

**1. 安装工具。** 安装 MSYS2，通过 Windows rustup 安装 Rust；需要制作安装包时，
还要安装 NSIS。从开始菜单打开 **MSYS2 CLANG64**，不要用 Git Bash 或 PowerShell。
运行 `pacman -Syu`，按提示重新打开 CLANG64 并再次运行，然后安装
[第 1 步中的软件包](docs/build.md#step-1-install-tools)。在 CLANG64 中运行：

```bash
export PATH="$(cygpath -u "$USERPROFILE")/.cargo/bin:$PATH"
```

```bash
rustup toolchain install nightly-2026-11-03 --profile minimal
```

```bash
rustup target add --toolchain nightly-2026-11-03 x86_64-pc-windows-gnullvm
```

依赖清单只在已经装齐工具的机器上使用过，尚未验证全新机器的安装流程。
如果某一步因缺少软件包而失败，请开一个
[issue](https://github.com/atomsprout/vphone-windows/issues)，注明缺少的软件包名称。

**2. 获取源码。** 在 CLANG64 中，先进入打算存放仓库的目录，再运行：

```bash
git clone https://github.com/atomsprout/vphone-windows.git
```

```bash
cd vphone-windows
```

```bash
git submodule update --init --depth 1
```

**3. 构建。** 在 CLANG64 中的仓库根目录运行：

```bash
bash build/build.sh
```

产物是 `_work\out\qemu-release\qemu-system-aarch64.exe`。
用 `--debug` 保留断言，用 `--out /d/builds/vphone` 指定其他输出目录。
输出路径不能有空格，也不能位于 `external/` 中。

**4. 不安装直接运行。** 打开 **Windows PowerShell**，进入同一个仓库根目录，
把示例手机目录替换成你自己的：

```powershell
.\app\vphone.cmd -VM "C:\vphone\ios27"
```

这会使用刚构建的 release 可执行文件。构建不会生成手机镜像；
仍需按[手机目录指南](#安装和第一次启动)，在 WSL2 中制作一次。

**5. 制作安装包。** 安装 NSIS 后，在 **Windows PowerShell** 中的仓库根目录运行
（如果 MSYS2 不在 `D:\msys64`，先将 `MSYS2_ROOT` 设为实际安装目录）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File installer\build.ps1
```

便携目录、安装包和三个源码归档生成在 `dist/` 下，版本号取自 `app/VERSION`。
使用自定义输出或 debug 可执行文件时，要向启动器和安装包脚本传入 `-Qemu`，
用法见[完整指南](docs/build.md)。

## 目录结构

| 路径 | 内容 |
|---|---|
| `app/` | Windows 启动器(`vphone.cmd`、`vphone.ps1`)、控制工具(`vphone-ctl.ps1`、`vphoned.py`)、打包脚本(`package.ps1`) |
| `installer/` | NSIS 安装包脚本和构建脚本 |
| `build/` | 统一构建脚本和构建说明 |
| `external/` | 固定版本的 atomsprout 分叉：QEMU、reims-vgpu、metal2vulkan |
| `vphone-linux/` | vphone-linux 的副本，在 WSL2 里制作手机（MIT） |
| `experiments/E-graphics-port` | 图形移植笔记 |
| `experiments/F-native-build` | QEMU 原生构建和音频笔记 |
| `experiments/G-vk-hostptr-probe` | 探针:把共享内存段导入 Vulkan |
| `tools/` | 基准测试(`bench.py`)和按线程统计 CPU(`thread-cpu.ps1`) |
| `docs/experiment-log.md` | 实验记录:做法、数据和结论(英文) |
| `docs/research-*.md` | 调研笔记和早期方案(英文) |
| `docs/` | 指南、参考文档、路线图、许可证说明和图片；索引见 [docs/README.md](docs/README.md) |
| `AGENTS.md` | 给编码代理和贡献者的工作规则 |
| `website/` | Docusaurus 英文站点、首页视频、博客和网站图片；构建方法见 [docs/site.md](docs/site.md) |

## 路线图

各版本的规划、现实预期和待办事项见 [docs/ROADMAP.md](docs/ROADMAP.md)(英文)。目标是:性能、安装应用(0.2 已完成)、游戏。

- **0.3.3,已完成:** 修复全新 Ubuntu 的 usbip 和跨发行版 USB 冲突，重试下载和恢复，首次启动留给 Windows，稀疏复制检查及后台服务菜单。在一台机器上通过多次停止和恢复，从零制作了手机。
- **0.3.2,已完成:** 修复在新版 WSL 上制作手机时的几处失败;在 WSL 里没完成的首次启动改由 Windows 完成;文档网站。
- **0.3.1,已完成:** 固定版本分叉、统一 Windows 构建，以及相应的打包和启动器路径更新。
- **0.3.0,已完成:** 兼容性结果、制作手机目录按钮、安装状态、Auto-lock 和自动设置启动看门狗倍率。该版本发布时，按钮只实际走过第 1–4 步。
- **0.4.1,已完成:** 自动锁定保持 iOS 原生行为；锁屏时状态栏提示如何解锁。
- **0.4.0,已完成:** 独立的 `vphone-make` WSL 环境、预编译工具及内核模块、导出/导入，以及[仅阅读源码的不依赖 WSL 调研](docs/research-no-wsl.md)。第二台电脑和其他硬件测试、签名、向上游提交修复仍待完成。Apple 固件仍在你自己的机器上下载和恢复。
- **0.5.0,已完成:** iOS 忙碌时窗口不再卡住,新增暂停(Ctrl+P),公布打开应用时的剖析结果,QEMU 使用 PGO 编译(未确认有提升),启动时预热图形管线。
- **0.5.1,已完成:** 可用线程少于 8 个的处理器也能正常启动手机,SHA-256 改用宿主处理器的 SHA 指令。打开应用没有明显变快。
- **0.5.2,已完成:** 实测 osu! 游玩帧率,加入横屏、键盘映射和多点触控。手柄支持已加入,但没有用实物测过。
- **0.5.3,已完成:** 制作手机时可选 iPhone 16 或 iPhone Duo,加入折叠/展开和手机列表;中断后继续制作时会重新安装 iOS,不再停在恢复模式。
- **0.5.4,已完成:** iPhone Duo 折叠后,窗口宽度约为展开时的一半。
- **0.5.5,已完成:** 支持更多电脑:修复在会分配低位内存地址的电脑上一启动就退出的问题;模拟器停止时窗口会说明原因;WSL 没有装好 Ubuntu 时,制作工具会给出提示。AMD 显卡仍不确定能用。
- **0.5.6,已完成:** 翻译后的代码连成更长的段:在测试电脑上,iPhone 16 打开应用快约 7%,iPhone Duo 快约 9%。
- **0.5.7,已完成:** AMD 显卡应该能启动(还没有在 AMD 显卡上确认);制作手机前检查 WSL 内存,失败时写一份报告;Mute 切换静音模式;新增 Phone > Set location...;声音更大。
- **0.5.8,已完成:** 制作手机更快:在测试电脑上,不算下载,做一部 iPhone Duo 用了 2 小时 32 分,0.5.3 是 3 小时 58 分;日志里记录每一步的耗时。vphone-linux 并入本仓库。
- **0.5.9,已完成:** 修复 issue 和一位贡献者的 PR 中的问题:拷贝到 Windows 失败时制作工具会停下;窗口里的 Phone > Mute 能用了;`vphoned.py get` 下载失败时保留原文件;安装程序不再删除别人文件夹里的目录;制作工具指定 WSL 2,日志框可以往上翻。
- **0.5.10,已完成:** 系统缓存的全部补丁都在电脑上做:在测试电脑上,iPhone Duo 的“改 iOS”一步用了 81 分钟(0.5.8 是 126 分钟),不算下载整个制作约 1 小时 53 分(由两次运行相加)。新的 WSL 工具包带上了 0.5.9 的脚本修复。在 AMD 显卡上,驱动拒绝直接使用的内存改为拷贝(`VPHONE_HOST_MEMORY`);这一点没有在 AMD 显卡上测试过。
- **0.5.11,已完成:** 制作手机又少了 17 分钟通过运行中的手机读取的时间(在测试电脑上,不算下载,一部 iPhone 16 用了 62 分钟)。**Help > Save logs for a report...** 把报告问题需要的日志写成一个 ZIP。第一次启动时如果硬盘慢,状态栏会直接说明,并提供 `VPHONE_DISK_CACHE=unsafe` 开关。一位 AMD 用户反馈:0.5.10 消除了被拒绝的导入,但设备仍因驱动超时而丢失;目前还没有修复,文档里写了 `REIMS_VGPU_TRACE`,用于下一次报告。
- **0.5.12,已完成:** 性能核少于 8 个的电脑(例如 6 个性能核的 i9-13900H)启动非常慢,原因是手机有 8 个处理器;现在手机的处理器数量不超过电脑的性能核数量。在限制为 6 个核的测试电脑上:之前 15 分钟到不了主屏幕,之后 73 秒。还没有在这样的电脑上确认。制作程序在复用以前做好的手机时会说明。
- **0.5.13,已完成:** 给 AMD 显卡用户测试用的开关 `VPHONE_PIXEL_INTERLOCK=0`。一位用户的跟踪记录显示有一个命令缓冲卡住了驱动。还不知道这个开关是否有效。
- **0.5.14,已完成:** 一位贡献者审查启动器、制作程序和 WSL 脚本后提交的修复。
- **0.5.15,已完成:** 给 AMD 显卡用户排查用的工具(AMD 现在能启动,但画面有噪点):日志列出图形在这块显卡上用到的功能,`VPHONE_VK_WITHHOLD` 可以关掉其中几项。画面本身还没修好。
- **0.5.16,已完成:** 制作窗口在开始前说明这台电脑的情况,制作时显示第几步、第几部分和估计的剩余时间。
- **0.5.17,已完成:** AMD Radeon RX 9000 系列显卡自动采用让手机不再崩溃的设置(两位用户的显卡在主屏幕出现后不久崩溃)。AMD 显卡画面上的噪点还没修好。手机文件夹的路径里可以有逗号。
- **0.5.18,已完成:** 制作手机大约缩短一刻钟(测试机上做一部 iPhone 16 用了 52 分钟,不含下载):系统的共享缓存直接取自电脑上的苹果镜像,不再从运行中的手机读回来。
- **0.5.19,已完成:** 在第一页点一下就开始制作手机,窗口用步骤列表代替日志,没做完的制作下次打开时可以接着做。
- **0.5.20,已完成:** 在 **Make a phone...** 里可以制作 iPad mini(iPadOS 27.0.1)。在测试机上做过一次:iPad 布局的主屏幕、设置、一个应用都正常;还没有用鼠标实际操作过。
- **0.5.21,已完成:** 修了用户报告的两个制作问题:部分电脑上制作停在“Device did not disconnect”;以及每次更新工具后都要重新从 GitHub 下载的一个文件。
- **0.5.22,已完成:** 首页有了 iPad mini 的制作按钮;测了 iPad 和 iPhone 16 的对比(iPad 滚动 30 帧每秒,iPhone 16 是 60)。
- **0.5.23,已完成:** DevilutionX 能画出画面了(主机之前拒绝了 SDL2 自带的着色器;是在查“更多应用被什么挡住”时找到的)。
- **0.5.24,已完成:** 首页的制作按钮从左到右依次是 iPhone 16、iPhone Duo、iPad mini。
- **0.5.25,已完成:** **Phone > Jailbreak** 可以安装和移除 Irisin 包管理器(vphone-cli 控制服务自带的 bootstrap);Irisin 能打开,还没试过装包。
- **0.5.26,已完成:** 从 iOS 内部发起的重启现在能让手机回来;之前会停住不再启动。
- **0.5.27,已完成:** Intel 显卡默认改为使用手机内存的副本;一位报告者的 Arc A770 靠这个设置能进入主屏幕。我们没有 Intel 显卡,未在本机验证。
- **0.5.28,已完成:** **View > Rotate** 会告诉 iOS 设备被转动了,iPad mini 因此进入真正的横屏。菜单点击本身没有在本机做。
- **0.5.29,已完成:** 模拟器崩溃时会在日志里留下记录,并保存一个小的转储文件用于报告。用故意制造的崩溃试过;没有用真实的驱动崩溃试过。
- **0.5.30,已完成:** 新的 WSL 工具包,带有 pull request 37 的制作修复;显卡驱动在编译计算着色器时出错,崩溃记录会写出该着色器的函数名。
- **0.5.31,已完成:** 按 PC 内存大小选择缓冲区,让翻译后的代码保留更久;崩溃记录也会写出渲染着色器的名称。
- **0.5.32,已完成:** OpenGL ES 渲染器键、深度纹理和着色器支持;旧手机可用 **Phone > Turn on OpenGL ES...** 开启,然后关机再启动。[兼容性](docs/compatibility.md#why-opengl-es-fails)(英文)记录了测试范围和限制。
- **0.5.33,已完成:** 两个用于排查我们这里测不到的故障的开关,默认都不启用:`VPHONE_VK_WITHHOLD=GraphicsPipelineLibrary` 让渲染管线整条编译而不由驱动拼接,用于 AMD 崩溃报告;`VPHONE_LARGE_PAGES=1` 让翻译后代码的缓冲区使用大页。两者都不是修复,后者未经测速,详见[命令行](docs/command-line.md)(英文)。
- **0.5.34,已完成:** AMD Radeon RX 9000 显卡默认也不再启用 maximal reconvergence 和 quad control。一位 RX 9070 用户此前在驱动编译 iOS 模糊着色器时崩溃,手动屏蔽这几项后能进入主屏,于是把它定为该系列的默认。**尚不清楚**:三个名字里究竟是哪一个被驱动搞坏,以及长时间使用是否稳定。
- **0.5.35,已完成:** 在使用 AMD 官方 Windows 驱动的 Radeon 显卡上,iOS 原先显示黑屏,修好后玻璃效果又发紫;一位贡献者修改了针对该驱动的颜色输出和 `half` 舍入的编译方式,在 RX 5600 XT 上主屏、设置和玻璃效果都与其他显卡一样正常。我们这里没有用 AMD 显卡测试,其他 AMD 显卡也未测量。造手机时等待手机离开 DFU 模式的两处等待,现在会一直等到截止时间,而不是在第一个设备事件后就结束(新的 WSL 工具档案)。
- **0.5.36,已完成:** 造手机重新可用。从 0.5.32 起,造手机时加 OpenGL ES 的内核补丁也进了 SSH ramdisk 启动的内核,每台新手机都在那里等 30 分钟后停下。现在这个键改为在手机第一次启动时写进已安装的内核(第二次启动起 OpenGL ES 可用)。另外:usbmuxd 和 APFS 驱动更新到上游较新的修复,移植了两个 vphone-cli 修复,设备丢失时日志里有显卡驱动自己的故障报告。在测试机上造出并启动了一台 iPhone 16;其他型号未造。
- **0.5.37,已完成:** 安全模式。开始菜单里的 **vphone-windows (safe mode)**,或 `-Safe`,启动手机时去掉显卡驱动出过问题的图形功能;上次启动崩溃后,从快捷方式再启动时会询问是否用安全模式。只在 NVIDIA 测试机上检查过。另有 `tools/smoke.py`:启动手机、打开应用、关机并检查日志。
- **0.5.38,已完成:** **Phone > Jailbreak > Open SSH** 打开一个已登录越狱手机的 `ssh` 窗口(它在 127.0.0.1 上转发一个端口,并为 `mobile` 装好密钥)。在 iPhone 16 上检查了 Irisin 装包和 SSH;所需的基础包见 Daily use。
- **0.5.39,已完成:** 删除越狱再重装后,**Open SSH** 又能用了(现在校验手机自己的主机密钥);`tools/phone-ssh.py --root` 可以以 `root` 登录。在 iPhone 16 和 iPhone Duo 上测过。Tweak 不能用:ElleKit 会让 iOS 杀掉设置和 shell,**Phone > Jailbreak > Remove...** 可以撤销。详见指南里的 Jailbreak 页面。
- **0.5.40,已完成:** 用 **Phone > Jailbreak > Fix tweak signatures** 之后 tweak 可以加载:它给越狱目录里的库加上手机代码签名要求的 `CS_ADHOC` 标志(vphone-cli 2.20.0 在手机内部做同样的事)。在 iPhone 16 上用 ElleKit 和 Choicy 检查过;每次装 tweak 后都要再运行一次。上面 0.5.39 一条说的原因是错的。
- **0.5.41,已完成:** Radeon RX 7700 XT 也有了和 RX 9000 同类的默认设置(卡主手动确认过这组设置;默认路径本身没有在 AMD 卡上跑过),`vphone.cmd -Stop` 能关掉暂停中的手机。两项都来自贡献者。
- **0.5.42,已完成:** 窗口进程被关掉、iOS 还在运行时,再启动一次 vphone-windows 会给这台手机打开一个新窗口,不再只提示 "already running"。
- **0.5.43,已完成:** 新做的手机带上 vphone-cli 2.20.0 放进手机的组件,它们会自己给 tweak 的库加标志:在一台新的 iPhone 16 上,不点 **Fix tweak signatures** 也能加载 ElleKit 和 Choicy。之前做的手机仍然要点。
- **0.5.50,已完成:** WSL 环境的文件夹被删掉后,制作工具会重新建这个环境(issue 53)。两个 OpenGL ES 游戏各查了大约一天,没有修好:ETPad 的贴图在游戏交出来时就已经是黑的,颜色是在手机的 CPU 上丢的;Phira 的字形缓存不停地重复加同样的字母。详见兼容性页面。
- **0.5.51,已完成:** 点 **Phone > Use this PC's location** 会把 Windows 给这台电脑的位置设给手机(issue 57);`VPHONE_RESTORE_TIMEOUT_SCALE` 让慢电脑在制作工具取显卡驱动那一步等得更久(issue 58)。
- **0.5.52,已完成:** 新的 WSL 工具包。往手机发送 SSH ramdisk 失败时,制作马上停下(issue 56);每次恢复都用 `VPHONE_RESTORE_TIMEOUT_SCALE`(issue 58)。在测试电脑上用它从头做了一台 iOS 27.1 的 iPhone Duo。
- **0.5.53,已完成:** Flutter 应用里的渐变画出颜色了:Block Drop 的方块和 Grimoji 的火、石头原来是纯黑的。原因是图形转换把渐变颜色节点所在的缓冲区限成了只有一个节点那么大。只在 NVIDIA 上验证过。
- **0.5.54,已完成:** 窗口、启动器、手机导入导出和工具占用的 CPU 和内存更少了(来自贡献者的 pull request)。在测试电脑上,手机闲着时窗口一分钟用 78 ms CPU,之前是 625 ms。
- **0.5.55,已完成:** iPhone 16 打开时带手机外框,外框用的是 OpenFrames 的 CC0 图,有六种颜色,也可以在菜单里换回普通窗口(来自贡献者的 pull request,issue 43)。
- **接下来**(2026-12-20 定,详见路线图):0.5.56 免费游戏表,每个玩十到十五分钟。

不在计划内:登录 Apple ID、App Store、iMessage。虚拟手机过不了苹果的设备验证,目前没有可行的办法。

安装指的是未加密的应用文件。App Store 下载的应用受 FairPlay 保护,本项目不做解除。

## 法律

- 不分发任何 Apple 的文件。固件由使用者自己从 Apple 下载。
- 没有 App Store,也没有 Apple ID 登录。
- 本仓库自己写的代码用 MIT 许可证([LICENSE](LICENSE))。`external/` 下各分叉的改动沿用各自项目的许可证,见 [docs/LICENSING.md](docs/LICENSING.md)。

## 致谢

本项目直接建立在 [vphone-linux](https://github.com/YahiaAngelo/vphone-linux) 及其 QEMU 分叉、[vphone-cli](https://github.com/Lakr233/vphone-cli)、[reims-vgpu](https://github.com/steelbrain/reims-vgpu)、[metal2vulkan](https://github.com/steelbrain/metal2vulkan) 和 QEMU 之上。

感谢 weishu（[@weishu1024](https://x.com/weishu1024)）在项目前期与我们的大量讨论，以及我们的讨论带来的见解和想法。

感谢 [CLANKAK-DEV](https://github.com/CLANKAK-DEV) 提交的 [PR 4](https://github.com/atomsprout/vphone-windows/pull/4),以及 [reiasu2](https://github.com/reiasu2) 在 [issue 3](https://github.com/atomsprout/vphone-windows/issues/3) 里的详细报告。0.5.1 对可用线程少于 8 个的处理器的修复由此而来。
