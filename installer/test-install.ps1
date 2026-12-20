# Compiles installer\vphone-windows.nsi with a tiny fake package, then runs the real installer and
# uninstaller silently in a temp folder: install over a folder that holds the user's own files, a new
# folder, an upgrade, an empty folder. Needs NSIS (makensis). No QEMU, no phone, no Apple files.
#   powershell -NoProfile -ExecutionPolicy Bypass -File installer\test-install.ps1 [-Makensis PATH]
# It writes to HKCU\Software\vphone-windows and the Start menu like the real installer does, and
# removes them again. It refuses to run when vphone-windows is already installed for this user.
param([string]$Makensis = 'C:\Program Files (x86)\NSIS\makensis.exe')
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$repo = Split-Path $here -Parent
if (-not (Test-Path -LiteralPath $Makensis)) { throw "NSIS not found: $Makensis" }
$uninstallKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\vphone-windows'
if ((Test-Path 'HKCU:\Software\vphone-windows') -or (Test-Path $uninstallKey)) {
    throw 'vphone-windows is installed for this user. Uninstall it first: this test would replace it.'
}
$t = Join-Path $env:TEMP ('vphone-install-test-' + [guid]::NewGuid().ToString('N'))
# The uninstaller deletes vm-folder.txt and phones.txt in %APPDATA%\vphone-windows. Someone who runs
# the app from a checkout has them without an install, so keep a copy and put it back at the end.
$appData = Join-Path $env:APPDATA 'vphone-windows'
$appDataCopy = Join-Path $env:TEMP ('vphone-install-test-appdata-' + [guid]::NewGuid().ToString('N'))
if (Test-Path -LiteralPath $appData) { Copy-Item -LiteralPath $appData $appDataCopy -Recurse }
$bad = $false
function Check($name, $ok) { if ($ok) { "ok   $name" } else { "FAIL $name"; $script:bad = $true } }
function Install($dir) { $p = Start-Process $script:setup -ArgumentList '/S', "/D=$dir" -Wait -PassThru; if ($p.ExitCode -ne 0) { throw "setup exit $($p.ExitCode)" } }
# _?= keeps the uninstaller from copying itself to a temp folder, so -Wait really waits.
function Uninstall($dir) { $p = Start-Process "$dir\uninstall.exe" -ArgumentList '/S', "_?=$dir" -Wait -PassThru; if ($p.ExitCode -ne 0) { throw "uninstall exit $($p.ExitCode)" } }
try {
    $src = "$t\src"; New-Item -ItemType Directory -Force "$src\bin", "$src\share", "$src\licenses", "$src\controls", "$src\frames\iphone-16" | Out-Null
    foreach ($n in 'vphone.cmd', 'vphone.ps1', 'vphone-make.ps1', 'vphone-devices.ps1', 'wsl-tools.txt', 'vphone-transfer.ps1', 'vphone-transfer-ui.ps1', 'vphone-ctl.ps1', 'vphone-window-control.cs', 'vphoned.py', 'VERSION', 'LICENSE', 'README.txt') { Set-Content "$src\$n" "fake $n" }
    Copy-Item (Join-Path $repo 'app\vphone.ico') "$src\vphone.ico"
    Set-Content "$src\bin\qemu.exe" fake; Set-Content "$src\share\s.bin" fake; Set-Content "$src\licenses\l.txt" fake
    Set-Content "$src\controls\Drive.txt" fake; Set-Content "$src\controls\Thumb stick and buttons.txt" fake
    foreach ($n in 'Black', 'Red', 'Pink', 'Teal', 'Ultramarine', 'White') { Set-Content "$src\frames\iphone-16\$n.png" fake }
    Set-Content "$src\frames\iphone-16\CC0.txt" fake; Set-Content "$src\frames\iphone-16\SOURCE.txt" fake
    $setup = "$t\vphone-windows-9.9.9-setup.exe"
    & $Makensis /V2 '/DVERSION=9.9.9' "/DSRC=$src" "/DOUT=$setup" (Join-Path $here 'vphone-windows.nsi')
    if ($LASTEXITCODE -ne 0) { throw 'makensis failed' }

    # A. A folder with the user's own files: nothing of theirs is touched; the program goes in a subfolder.
    $a = "$t\Tools"; New-Item -ItemType Directory -Force "$a\bin", "$a\docs" | Out-Null
    Set-Content "$a\bin\mytool.txt" 'mine'; Set-Content "$a\docs\mine.txt" 'mine'
    Install $a
    Check 'A user bin file kept' (Test-Path "$a\bin\mytool.txt")
    Check 'A user docs file kept' (Test-Path "$a\docs\mine.txt")
    Check 'A program installed in a subfolder' (Test-Path "$a\vphone-windows\bin\qemu.exe")
    Check 'A nothing of ours loose in the user folder' (-not (Test-Path "$a\vphone.ps1") -and -not (Test-Path "$a\uninstall.exe"))
    Check 'A registry points to the subfolder' ((Get-ItemProperty 'HKCU:\Software\vphone-windows').InstallDir -eq "$a\vphone-windows")
    Uninstall "$a\vphone-windows"
    Check 'A uninstall keeps user files' ((Test-Path "$a\bin\mytool.txt") -and (Test-Path "$a\docs\mine.txt"))
    Check 'A uninstall removed every packaged file' (-not (Test-Path "$a\vphone-windows\vphone.ps1") -and -not (Test-Path "$a\vphone-windows\wsl-tools.txt") -and -not (Test-Path "$a\vphone-windows\vphone-transfer.ps1"))
    Check 'A registry cleaned' (-not (Test-Path 'HKCU:\Software\vphone-windows'))

    # B. A new folder: installs right there.
    $b = "$t\Fresh"
    Install $b
    Check 'B installed in the chosen folder' (Test-Path "$b\bin\qemu.exe")
    Check 'B no extra subfolder' (-not (Test-Path "$b\vphone-windows"))

    # C. Upgrade over our own install: files of the old version are cleared, the user's own file is kept.
    Set-Content "$b\bin\old.dll" stale; Set-Content "$b\notes.txt" mine
    Install $b
    Check 'C stale bin file cleared' (-not (Test-Path "$b\bin\old.dll"))
    Check 'C new bin file present' (Test-Path "$b\bin\qemu.exe")
    Check 'C own file kept' (Test-Path "$b\notes.txt")
    Check 'C no subfolder' (-not (Test-Path "$b\vphone-windows"))
    Uninstall $b
    Check 'C uninstall left only notes.txt and uninstall.exe' ((@(Get-ChildItem $b -Force | ForEach-Object Name | Sort-Object) -join ',') -eq 'notes.txt,uninstall.exe')

    # E. What the uninstaller of 0.5.8 and earlier left behind (no uninstall.exe): still ours.
    $e = "$t\Old"; New-Item -ItemType Directory -Force $e | Out-Null
    foreach ($n in 'wsl-tools.txt', 'vphone-transfer.ps1', 'vphone-transfer-ui.ps1') { Set-Content "$e\$n" 'left over' }
    Install $e
    Check 'E installed in the folder an old uninstall left' ((Test-Path "$e\bin\qemu.exe") -and -not (Test-Path "$e\vphone-windows"))
    Uninstall $e

    # D. An empty existing folder: installs right there.
    $d = "$t\Empty"; New-Item -ItemType Directory -Force $d | Out-Null
    Install $d
    Check 'D installed in the empty folder' (Test-Path "$d\bin\qemu.exe")
    Uninstall $d
    Check 'D registry cleaned' (-not (Test-Path 'HKCU:\Software\vphone-windows') -and -not (Test-Path $uninstallKey))
} finally {
    # The check at the top refuses to run with vphone-windows installed, so anything left now is from this test.
    foreach ($key in 'HKCU:\Software\vphone-windows', $uninstallKey) { Remove-Item -LiteralPath $key -Recurse -Force -ErrorAction SilentlyContinue }
    Remove-Item -LiteralPath (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\vphone-windows') -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $t -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $appDataCopy) {
        New-Item -ItemType Directory -Force $appData | Out-Null
        Copy-Item -Path (Join-Path $appDataCopy '*') -Destination $appData -Recurse -Force
        Remove-Item -LiteralPath $appDataCopy -Recurse -Force -ErrorAction SilentlyContinue
    }
}
if ($bad) { 'FAILED'; exit 1 }
'All installer checks passed'
