param(
    [string]$Destination = (Join-Path $env:LOCALAPPDATA 'vphone-windows\phone'),
    [string]$Log = (Join-Path $env:LOCALAPPDATA 'vphone-windows\make.log'),
    # Empty uses an isolated environment, never the user's default distro.
    [string]$Distro = '',
    [string]$WslFolder, [string]$Tools, [switch]$Build, [switch]$RemoveDistro,
    # A step that writes nothing to the log for this long is reported in the log (see Wait-QuietNotes).
    [ValidateRange(1, 600)][int]$QuietMinutes = 45,
    # CPUs of the phone while it is made. 0: eight, or fewer on a PC with fewer performance cores.
    [ValidateRange(0, 8)][int]$Smp = 0,
    # Which phone to make: an Id of vphone-devices.ps1.
    [string]$Device = 'iPhone17,3',
    # Install iOS again on a phone that was made but does not start. Needs an empty destination.
    [switch]$Reinstall
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'vphone-devices.ps1')
$model = $PhoneDevices | Where-Object { $_.Id -eq $Device }
if (-not $model) { throw "Unknown device: $Device. Known: $(($PhoneDevices | ForEach-Object { $_.Id }) -join ', ')" }
# wsl.exe does not understand a quoted distribution name.
if ($Distro -and $Distro -notmatch '^[A-Za-z0-9._-]+$') { throw "Unexpected WSL distribution name: $Distro" }
$ownDistro = -not $Distro
if ($ownDistro) { $Distro = 'vphone-make' }
$wslDistro = @('-d', $Distro)
$env:WSL_UTF8 = '1'
$QuietSeconds = $QuietMinutes * 60
$QuietPollMs = 30000
function Write-ProgressLine([string]$Text) {
    # While a step runs, WSL has the log open for appending. Add-Content then fails with "used by
    # another process" (it asks for a share mode the open file does not allow); a stream that shares
    # read and write does not, and WSL's own lines stay intact.
    $bytes = [Text.Encoding]::UTF8.GetBytes(($Text -replace '[\r\n]+', ' ') + "`r`n")
    $stream = New-Object IO.FileStream($Log, [IO.FileMode]::Append, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite)
    try { $stream.Write($bytes, 0, $bytes.Length) } finally { $stream.Dispose() }
}
function Quote-Bash([string]$Text) {
    return "'" + $Text.Replace("'", ("'" + [char]34 + "'" + [char]34 + "'")) + "'"
}
# A step in WSL can stop answering without ending: the guest of the SSH ramdisk can spin while the
# install waits for it (issue #28), and the log then stays as it is for hours with nothing to say
# why. Some steps are quiet for a long time on purpose (the restore writes nothing for about ten
# minutes at a time), so a step is never stopped for it. Instead, once the log has been silent for
# $QuietSeconds, the status line says so and what to do, and a report is saved while the run is still
# alive: Cancel may have to end this script by force, and then nothing after it runs. The note is
# repeated every $QuietSeconds for as long as nothing else is written.
function Wait-QuietNotes([Diagnostics.Process]$Process) {
    $silentStart = $null; $ownWrite = $null
    while (-not $Process.WaitForExit($QuietPollMs)) {
        try {
            if (-not [IO.File]::Exists($Log)) { continue }
            $mtime = [IO.File]::GetLastWriteTime($Log)
            if (([datetime]::Now - $mtime).TotalSeconds -lt $QuietSeconds) { continue }
            # Our own note is the last write while nothing else has been written since.
            if ($null -eq $silentStart -or $mtime -ne $ownWrite) { $silentStart = $mtime }
            $minutes = [int][math]::Floor(([datetime]::Now - $silentStart).TotalMinutes)
            Write-ProgressLine "PROGRESS This step has written nothing for $minutes minutes. Some steps are quiet for a long time, so it is not stopped. If it stays like this for much longer, click Cancel, run 'wsl --shutdown' in PowerShell and click Start again: the maker goes on from where it stopped."
            if (-not $script:quietReport) {
                $script:quietReport = Save-FailureReport "The log has had no new line for $minutes minutes (the run was still going)."
                Write-ProgressLine "PROGRESS A report for an issue was saved to $script:quietReport"
            }
            $ownWrite = [IO.File]::GetLastWriteTime($Log)
        } catch {}
    }
    $Process.WaitForExit()
}
function Invoke-Linux([string]$Command, [switch]$Live, [switch]$Root) {
    if ($Live) {
        $cleanup = ':'
        if ($Command.Contains('./setup/create-vm.sh --device')) {
            $cleanup = $script:toolPath + '; if [ -x "$VPL/tools/dfu-stop.sh" ] && [ -f "$HOME/vphone-setup-work/devices/VMNAME/Disk.img" ]; then "$VPL/tools/dfu-stop.sh" "$HOME/vphone-setup-work/devices/VMNAME"; fi'.Replace('VMNAME', $model.Name)
        }
        $body = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(("set -e`n$Command").Replace("`r", '')))
        $Command = @'
set -e
exec >> LOGPATH 2>&1
sudo() { command sudo -n "$@"; }
export -f sudo
setsid flock -n -o "$HOME/.vphone-windows-make.lock" bash -c 'echo BODY | base64 -d | bash -e' < /dev/null &
job=$!
(
    while kill -0 "$job" 2>/dev/null; do
        if [ -f CANCELPATH ]; then
            sudo -n kill -TERM -- "-$job" 2>/dev/null || true
            kill -TERM -- "-$job" 2>/dev/null || true
            sleep 3
            sudo -n kill -KILL -- "-$job" 2>/dev/null || true
            kill -KILL -- "-$job" 2>/dev/null || true
            CLEANUP
            exit
        fi
        sleep 1
    done
) &
watcher=$!
set +e
wait "$job"
result=$?
if [ ! -f CANCELPATH ]; then kill "$watcher" 2>/dev/null; fi
wait "$watcher" 2>/dev/null
exit "$result"
'@
        $Command = $Command.Replace('LOGPATH', (Quote-Bash $script:linuxLog)).Replace('CANCELPATH', (Quote-Bash $script:linuxCancel)).Replace('BODY', $body).Replace('CLEANUP', $cleanup)
    }
    $encoded = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Command.Replace("`r", '')))
    $info = New-Object Diagnostics.ProcessStartInfo
    $info.FileName = (Get-Command wsl.exe -ErrorAction Stop).Source
    $info.Arguments = '-d ' + $Distro + $(if ($Root) { ' -u root ' } else { ' ' }) + '-- bash -lc "echo ' + $encoded + ' | base64 -d | bash"'
    $info.UseShellExecute = $false; $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true; $info.RedirectStandardError = $true; $info.RedirectStandardInput = $true
    $info.StandardOutputEncoding = [Text.Encoding]::UTF8; $info.StandardErrorEncoding = [Text.Encoding]::UTF8
    $child = New-Object Diagnostics.Process; $child.StartInfo = $info
    try {
        [void]$child.Start(); $child.StandardInput.Close()
        $stdout = $child.StandardOutput.ReadToEndAsync(); $stderr = $child.StandardError.ReadToEndAsync()
        if ($Live) { Wait-QuietNotes $child } else { $child.WaitForExit() }
        $output = $stdout.Result; $errors = $stderr.Result
        if ($output) { Add-Content -LiteralPath $Log -Value $output -Encoding UTF8 }
        if ($errors) { Add-Content -LiteralPath $Log -Value $errors -Encoding UTF8 }
        if ($child.ExitCode -ne 0) {
            if (Test-Path -LiteralPath ($Log + '.cancel')) { throw 'Cancelled. Run again to resume.' }
            $reason = ($errors + $output).Trim()
            if (-not $reason) { $reason = 'See the preceding log output.' }
            throw "WSL step failed (exit $($child.ExitCode)): $reason"
        }
        return $output.Trim()
    } finally { $child.Dispose() }
}
# The restore attaches the phone over USB/IP with two helpers that keep running afterwards. All WSL
# distributions share one kernel, so helpers left in another one take the phone's USB device away
# and the restore fails. Stop this project's helpers (matched by their paths) wherever they run.
function Stop-UsbHelpers {
    $env:WSL_UTF8 = '1'
    foreach ($name in @(& wsl.exe -l -q --running 2>$null)) {
        $name = ($name -replace "`0", '').Trim()
        if ($name -notmatch '^[A-Za-z0-9._-]+$') { continue }
        & wsl.exe -d $name -u root -- sh -c "pkill -f '[u]sbip-autoattach.sh'; pkill -f '[u]sbmuxd-32k/usbmuxd'; true" 2>$null | Out-Null
    }
}
function Invoke-MakeStep([int]$Number, [string]$Name, [string]$Command) {
    Write-ProgressLine "STEP $Number/6 $Name"
    $watch = [Diagnostics.Stopwatch]::StartNew()
    if (Test-Path -LiteralPath ($Log + '.cancel')) { throw 'Cancelled. Run again to resume.' }
    [void](Invoke-Linux $Command -Live)
    Write-ProgressLine ("PROGRESS Step $Number finished in {0:h\:mm\:ss}." -f $watch.Elapsed)
}
# What a report about a failed run needs, gathered while WSL still has it: the end of the log, the
# memory Windows and WSL have, the kernel's out-of-memory lines and the helper system's logs. The
# user name is replaced, so the file can be attached to a public issue as it is.
function Save-FailureReport([string]$Reason) {
    $report = [IO.Path]::ChangeExtension($Log, '.report.txt')
    $lines = New-Object Collections.Generic.List[string]
    $lines.Add("vphone-windows $((Get-Content -LiteralPath (Join-Path $PSScriptRoot 'VERSION') -ErrorAction SilentlyContinue) -join '') phone maker failure report")
    $lines.Add("Device: $($model.Id)  Failed: $Reason")
    try {
        $os = Get-CimInstance Win32_OperatingSystem
        $lines.Add(("Windows: {0}, memory {1:N1} GB, free {2:N1} GB" -f $os.Version, ($os.TotalVisibleMemorySize / 1MB), ($os.FreePhysicalMemory / 1MB)))
        $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
        $lines.Add("CPU: $($cpu.Name.Trim())")
    } catch {}
    $config = Join-Path $env:USERPROFILE '.wslconfig'
    if (Test-Path -LiteralPath $config) {
        $lines.Add('.wslconfig: ' + ((Get-Content -LiteralPath $config | Where-Object { $_ -match '^\s*(\[|memory|swap|processors)' }) -join '; '))
    } else { $lines.Add('.wslconfig: none') }
    foreach ($drive in [IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady }) {
        $lines.Add(("Drive {0} {1}: {2:N0} GB free of {3:N0}" -f $drive.Name, $drive.DriveFormat, ($drive.AvailableFreeSpace / 1GB), ($drive.TotalSize / 1GB)))
    }
    $script = "VMNAME=$($model.Name)`n" + @'
vm="$HOME/vphone-setup-work/devices/$VMNAME"
echo "== WSL"; uname -r; . /etc/os-release 2>/dev/null && echo "$PRETTY_NAME"
echo "== memory"; free -h; df -h / /dev/shm "$HOME" 2>/dev/null
echo "== state"; cat "$vm/.create-state" 2>/dev/null
echo "== processes (pid state age cpu-time command)"; ps -eo pid,stat,etimes,time,args 2>/dev/null | grep -E 'qemu-system|vphone-cli|sshfs|sftp-server|usbip|usbmuxd' | grep -v grep | cut -c1-200
echo "== kernel: out of memory and kills"
{ sudo -n dmesg 2>/dev/null || dmesg 2>/dev/null; } | grep -iE 'out of memory|oom|killed process|sigbus|hung task' | tail -n 30
for f in "$vm"/.runs-sshrd/*.log; do [ -f "$f" ] || continue; echo "== $f (last 60 lines)"; tail -n 60 "$f"; done
'@
    try {
        $encoded = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($script.Replace("`r", '')))
        $out = & wsl.exe @wslDistro -- bash -c "echo $encoded | base64 -d | bash" 2>&1
        foreach ($line in $out) { $lines.Add([string]$line) }
    } catch { $lines.Add("WSL could not be asked: $($_.Exception.Message)") }
    $lines.Add('== make.log (last 150 lines)')
    try { foreach ($line in (Get-Content -LiteralPath $Log -Tail 150)) { $lines.Add($line) } } catch {}
    $text = ($lines -join "`r`n")
    if ($env:USERNAME) { $text = $text -replace [regex]::Escape($env:USERNAME), '<user>' }
    $text = $text -replace '(?i)(ECID:?\s*)(0x)?[0-9a-f]{6,}', '$1<ecid>'
    Set-Content -LiteralPath $report -Value $text -Encoding UTF8
    return $report
}
try {
    $Log = [IO.Path]::GetFullPath($Log)
    [void](New-Item -ItemType Directory -Force -Path (Split-Path $Log -Parent))
    Remove-Item -LiteralPath ([IO.Path]::ChangeExtension($Log, '.report.txt')) -Force -ErrorAction SilentlyContinue
    Set-Content -LiteralPath $Log -Value "PROGRESS Making $($model.Title) with $(Get-PhoneSystem $model) takes a few hours. Firmware downloads total about $($model.Download) GB; tools and sources need additional downloads." -Encoding UTF8
    $Destination = [IO.Path]::GetFullPath($Destination).TrimEnd('\')
    if ($Destination -notmatch '^[A-Za-z]:\\.+') { throw 'Choose a local Windows folder below a drive root (for example C:\vphone\phone).' }
    # The launcher cannot start a phone from such a folder (Start-Process reads [ and ] in the path of a log file as a wildcard); better to hear it now than after hours.
    if ($Destination.IndexOfAny([char[]]'[]') -ge 0) { throw "Choose a folder whose path has no [ ]: the phone could not be started from $Destination." }
    if (-not (Get-Command wsl.exe -ErrorAction SilentlyContinue)) { throw 'WSL2 is missing. Run wsl --install --no-distribution in an administrator PowerShell and restart.' }
    Write-ProgressLine 'STEP 1/6 Check prerequisites'
    # What this PC is, in the log and so in every report. It stops nothing: the rules below do.
    $pcFacts = $null
    try {
        $pcFacts = Get-PcFacts $Destination
        foreach ($line in (Get-PcCheck $pcFacts)) { Write-ProgressLine "PROGRESS PC: $($line.Text)" }
    } catch {}
    # Check the Windows drive even when the phone and WSL environment are elsewhere.
    if (-not $pcFacts) { $pcFacts = Get-PcFacts $null }
    Write-ProgressLine "PROGRESS PC: $(Get-SystemDriveSpaceText $pcFacts.SystemDrive $pcFacts.SystemFreeGB)"
    if (-not $WslFolder) { $WslFolder = Join-Path (Split-Path $Destination -Parent) 'vphone-make-wsl' }
    $WslFolder = [IO.Path]::GetFullPath($WslFolder).TrimEnd('\')
    if ($ownDistro -and $WslFolder -notmatch '^[A-Za-z]:\\.+') { throw 'Choose a local WSL folder below a drive root.' }
    $exists = $false
    if ($ownDistro) {
        try { $names = @(& wsl.exe -l -q 2>$null) } catch { $names = @() }
        $exists = @($names | ForEach-Object { ($_ -replace "`0", '').Trim() }) -contains $Distro
        if ($exists) {
            # An environment whose folder was deleted stays registered but cannot start
            # (Wsl/Service/CreateInstance/MountDisk/ERROR_PATH_NOT_FOUND). Its disk is gone, so
            # nothing is lost by removing the registration and making it again.
            $reg = Get-ChildItem HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss -ErrorAction SilentlyContinue |
                Get-ItemProperty | Where-Object { $_.DistributionName -eq $Distro } | Select-Object -First 1
            if ($reg -and $reg.BasePath) {
                $vhdName = 'ext4.vhdx'; if ($reg.VhdFileName) { $vhdName = $reg.VhdFileName }
                $vhd = Join-Path ($reg.BasePath -replace '^\\\\\?\\', '') $vhdName
                if (-not (Test-Path -LiteralPath $vhd)) {
                    Write-ProgressLine "PROGRESS The build environment's disk $vhd is missing (its folder was deleted or moved); making the environment again."
                    & wsl.exe --unregister $Distro | Out-Null
                    $exists = $false
                }
            }
        }
    }
    # Say what is wrong with the destination now, not after hours of work.
    $copyStarted = Test-Path -LiteralPath (Join-Path $Destination '.vphone-copy-started')
    $copyDone = Test-Path -LiteralPath (Join-Path $Destination '.vphone-copy-done')
    $used = (Test-Path -LiteralPath $Destination) -and [bool](Get-ChildItem -LiteralPath $Destination -Force | Select-Object -First 1)
    if ($used -and -not $copyStarted) { throw 'The folder is not empty. Choose an empty folder; existing phone data will not be overwritten.' }
    if ($copyDone) {
        $there = Get-PhoneInfo $Destination
        if ($Reinstall -or ($ownDistro -and -not $exists) -or $there.Id -ne $model.Id) {
            throw "The folder already holds a finished phone ($($there.Title)). Choose an empty folder for the new one."
        }
    }
    $needs = @{}
    if (-not $copyStarted) { $needs[[IO.Path]::GetPathRoot($Destination)] = 70GB }
    if ($ownDistro -and -not $exists) { $root = [IO.Path]::GetPathRoot($WslFolder); $needs[$root] += 80GB }
    elseif ($ownDistro) {
        # A second phone in the existing environment: its firmware, restore files and disk.
        $base = Get-ChildItem HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss -ErrorAction SilentlyContinue |
            Get-ItemProperty | Where-Object { $_.DistributionName -eq $Distro } | Select-Object -First 1
        $state = ''
        try { $state = (& wsl.exe -d $Distro -- sh -c "cat ~/vphone-setup-work/devices/$($model.Name)/.create-state 2>/dev/null; true") -join ' ' } catch {}
        if ($base -and $state -notmatch '\brestore\b') {
            $root = [IO.Path]::GetPathRoot(($base.BasePath -replace '^\\\\\?\\', '')); $needs[$root] += 60GB
        }
    }
    foreach ($root in $needs.Keys) {
        $drive = New-Object IO.DriveInfo($root)
        if ($drive.AvailableFreeSpace -lt $needs[$root]) { throw ("Drive {0} needs {1} GiB free for the phone and build environment." -f $root, ($needs[$root] / 1GB)) }
    }
    if ($ownDistro) {
        if (-not $exists) {
            Write-ProgressLine 'PROGRESS Installing the isolated Ubuntu build environment.'
            # Native invocation passes --location as one argument even when the path has spaces.
            # --version 2: on a PC whose WSL default is version 1 the environment would otherwise be WSL 1.
            try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}   # wsl.exe writes UTF-8 here
            $said = New-Object Collections.Generic.List[string]; $code = 1
            try {
                & wsl.exe --install Ubuntu-26.04 --name vphone-make --location $WslFolder --version 2 --no-launch | ForEach-Object {
                    $line = ($_ -replace "`0", '').Trim()
                    if ($line -and $line -notmatch '%') { $said.Add($line) }
                }
                $code = $LASTEXITCODE
            } catch { $said.Add($_.Exception.Message) }
            if ($said.Count) { Add-Content -LiteralPath $Log -Value $said -Encoding UTF8 }
            # While a Windows feature is missing or waits for a restart, wsl.exe can report success
            # without creating anything, so look for the environment itself.
            $names = @()
            try { $names = @(& wsl.exe -l -q 2>$null | ForEach-Object { ($_ -replace "`0", '').Trim() }) } catch {}
            if ($names -notcontains $Distro) {
                throw ("WSL did not create the Ubuntu environment vphone-make (wsl.exe ended with $code). " +
                    'If WSL was installed or updated just now, restart Windows and run this again. Otherwise run these in an administrator PowerShell, restart, and run this again: ' +
                    'wsl --install --no-distribution, then wsl --update. WSL 2 and WSL 3 both work.' +
                    $(if ($said.Count) { ' WSL said: ' + (@($said | Select-Object -Last 4) -join ' ') }))
            }
            if ($code -ne 0) { throw "WSL created vphone-make but reported an error ($code). Remove it with wsl --unregister vphone-make and run this again." }
        }
        [void](Invoke-Linux @'
set -e
missing=
for tool in git sudo awk setsid flock; do command -v "$tool" >/dev/null || missing=1; done
if [ -n "$missing" ]; then apt-get update; DEBIAN_FRONTEND=noninteractive apt-get install -y git sudo gawk util-linux; fi
id vphone >/dev/null 2>&1 || useradd -m -s /bin/bash vphone
usermod -s /bin/bash vphone
awk 'BEGIN {user=0; found=0} /^\[/ {user=($0 ~ /^\[user\]/); if(user) {found=1; print; print "default=vphone"; next}} user && /^[[:space:]]*default[[:space:]]*=/ {next} {print} END {if(!found) print "\n[user]\ndefault=vphone"}' /etc/wsl.conf 2>/dev/null > /etc/wsl.conf.vphone || printf '[user]\ndefault=vphone\n' > /etc/wsl.conf.vphone
mv /etc/wsl.conf.vphone /etc/wsl.conf
mkdir -p /etc/sudoers.d
printf 'vphone ALL=(ALL) NOPASSWD:ALL\n' > /etc/sudoers.d/vphone
chmod 440 /etc/sudoers.d/vphone
'@ -Root)
        & wsl.exe --terminate vphone-make | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'Could not restart vphone-make.' }
    }
    try { $probe = Invoke-Linux @'
set -e
grep -qi 'microsoft.*WSL2' /proc/sys/kernel/osrelease || { echo 'The selected distro must use WSL2. Check wsl.exe -l -v and convert it with wsl --set-version DISTRO 2.' >&2; exit 1; }
. /etc/os-release
[ "$ID" = ubuntu ] && [ "$(printf '%s\n' 25.04 "$VERSION_ID" | sort -V | head -1)" = 25.04 ] || { echo 'The selected WSL distro must be Ubuntu 25.04 or later.' >&2; exit 1; }
[ "$(id -u)" != 0 ] || { echo 'Set a non-root default WSL user; setup.sh must run as your Linux user.' >&2; exit 1; }
missing=
for tool in git bash sudo df awk cp base64 setsid flock wslpath; do command -v "$tool" >/dev/null || missing="$missing $tool"; done
[ -z "$missing" ] || { echo "Missing WSL tools:$missing. Install them in Ubuntu first (git, sudo, coreutils, util-linux and gawk). setup.sh installs and builds the remaining tools." >&2; exit 1; }
echo 'Selected WSL2 distro is ready.'
'@ } catch { throw "No usable WSL2 distro ($Distro). $($_.Exception.Message)" }
    Write-ProgressLine "PROGRESS $probe"
    $script:linuxLog = Invoke-Linux ('wslpath -u ' + (Quote-Bash $Log))
    $script:linuxCancel = $script:linuxLog + '.cancel'
    $linuxDestination = Invoke-Linux ('wslpath -u ' + (Quote-Bash $Destination))
    [void](New-Item -ItemType Directory -Force -Path $Destination)
    # The upstream scripts call sudo many times over hours. WSL already gives root without a password
    # (wsl -u root), so lend the Linux user password-free sudo for the length of this run only.
    if (-not $ownDistro) {
        $linuxUser = Invoke-Linux 'id -un'
        if ($linuxUser -notmatch '^[a-z_][a-z0-9_-]*$') { throw "Unexpected Linux user name: $linuxUser" }
        & wsl.exe @wslDistro -u root -- sh -c "sudo -n -u $linuxUser sudo -n true 2>/dev/null || { echo '$linuxUser ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/vphone-windows-make && chmod 440 /etc/sudoers.d/vphone-windows-make; }" | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'Could not configure temporary sudo permission.' }
        Write-ProgressLine 'PROGRESS sudo will not ask for a password during this run; that is undone at the end.'
    }
    $prebuilt = -not $Build -and (Invoke-Linux '. /etc/os-release; echo "$VERSION_ID-$(uname -m)"') -eq '26.04-x86_64'
    # Without prebuilt tools, they are built from this project's sources in ~/vphone-windows-src.
    $script:toolPath = if ($prebuilt) { 'VPL="$HOME/vphone-wsl-tools"' } else { 'VPL="$HOME/vphone-windows-src/vphone-linux"' }
    $vmName = "VMNAME=$($model.Name)`n"
    # The phone being made runs in WSL with 8 GB of memory in /dev/shm. WSL gets half of Windows'
    # memory by default, so a 16 GB PC gives it too little.
    $memoryCheck = $vmName + @'
if ! grep -qxs cfw "$HOME/vphone-setup-work/devices/$VMNAME/.create-state" 2>/dev/null; then
    mem=$(awk '/^MemTotal:/ {printf "%d", $2 / 1048576 + 0.5}' /proc/meminfo)
    if [ "$mem" -lt 10 ]; then
        echo "WSL has $mem GB of memory; making a phone needs 10 GB or more, because the phone being made uses 8 GB. In the file .wslconfig in your Windows user folder, put memory=12GB under a line [wsl2] (Windows needs 16 GB or more), run wsl --shutdown, and run this again."
        exit 1
    fi
    echo "PROGRESS WSL has $mem GB of memory."
fi
'@
    $spaceCheck = if ($ownDistro) { $memoryCheck + "`nsudo -n true" } else { $memoryCheck + "`n" + $vmName + $script:toolPath + "`n" + @'
free=$(df -Pk "$HOME" | awk 'NR==2 {print $4}')
if [ -f "$VPL/.windows-setup-done" ] && grep -qxs cfw "$HOME/vphone-setup-work/devices/$VMNAME/.create-state" 2>/dev/null; then
    echo 'PROGRESS WSL tools and phone are complete; no build space needed.'
else
    [ "$free" -ge 104857600 ] || { echo 'WSL needs at least 100 GiB free under your Linux home for sources, firmware and restore files.'; exit 1; }
fi
sudo -n true || { echo 'sudo still asks for a password in WSL. Run the three commands of the guide by hand instead.'; exit 1; }
'@ }
    Invoke-MakeStep 2 'Check space and sudo' $spaceCheck
    $prefix = $vmName + $script:toolPath + "`n" + @'
export VSETUP_SRC="$VPL" VSETUP_DEVICES="$HOME/vphone-setup-work/devices" VSETUP_CACHE="$HOME/.cache/vphone"
export VSETUP_ASSUME_YES=1 SUDO_ASKPASS=/bin/false
sudo() { command sudo -n "$@"; }
export -f sudo
'@
    if ($prebuilt) {
        $metadata = ConvertFrom-StringData (Get-Content -LiteralPath (Join-Path $PSScriptRoot 'wsl-tools.txt') -Raw)
        if (-not $Tools -and ($metadata.sha256 -notmatch '^[a-fA-F0-9]{64}$' -or $metadata.commit -eq 'PLACEHOLDER')) { throw 'Prebuilt tools are not published yet. Supply -Tools with a local archive or use -Build.' }
        $localTools = if ($Tools) { Invoke-Linux ('wslpath -u ' + (Quote-Bash (Resolve-Path -LiteralPath $Tools).Path)) } else { '' }
        $getTools = 'url=' + (Quote-Bash $metadata.url) + "`nexpected=" + (Quote-Bash $metadata.sha256) + "`ncommit=" + (Quote-Bash $metadata.commit) + "`nlocal_tools=" + (Quote-Bash $localTools)
        Invoke-MakeStep 3 'Get the tools' ($prefix + "`n" + $getTools + @'

# A local archive (-Tools) that is already the installed one is not unpacked again: that would
# throw away what the tools folder has fetched and staged since (issue 39).
if [ -n "$local_tools" ] && [ -f "$VPL/PREBUILT" ] && [ -f "$VPL/.local-tools-sha256" ] &&
   [ "$(cat "$VPL/.local-tools-sha256")" = "$(sha256sum "$local_tools" | cut -d ' ' -f1)" ]; then
    echo 'PROGRESS Reusing the tools of the local archive.'; exit 0
fi
if [ -z "$local_tools" ] && [ -f "$VPL/PREBUILT" ] && grep -qFx -- "commit=$commit" "$VPL/PREBUILT"; then
    echo 'PROGRESS Reusing prebuilt tools.'; exit 0
fi
sudo apt-get update
sudo apt-get install -y zstd curl ca-certificates
mkdir -p "$VSETUP_CACHE"
archive="$local_tools"
if [ -z "$archive" ]; then
    archive="$VSETUP_CACHE/wsl-tools-$commit.tar.zst"
    # A whole file from an earlier run is not asked for again (the server would refuse to resume it).
    { [ -f "$archive" ] && echo "$expected  $archive" | sha256sum -c --status 2>/dev/null; } ||
        curl --fail -L -C - --retry 8 --retry-all-errors --connect-timeout 20 -o "$archive" "$url"
    actual=$(sha256sum "$archive" | cut -d ' ' -f1)
    if [ "$actual" != "$expected" ]; then rm -f "$archive"; echo 'Tools archive SHA256 mismatch; deleted it. Try again.'; exit 1; fi
else
    echo "PROGRESS Local tools SHA256: $(sha256sum "$archive" | cut -d ' ' -f1)"
fi
stage=$(mktemp -d "$HOME/.vphone-tools.XXXXXX")
trap 'rm -rf -- "$stage"' EXIT
tar --zstd -xf "$archive" -C "$stage"
new="$stage"
if [ ! -f "$new/setup/setup.sh" ] && [ -f "$stage/vphone-wsl-tools/setup/setup.sh" ]; then new="$stage/vphone-wsl-tools"; fi
[ -f "$new/PREBUILT" ] && [ -f "$new/setup/setup.sh" ] && [ -f "$new/setup/create-vm.sh" ] || { echo 'Invalid tools archive.'; exit 1; }
if [ -z "$local_tools" ]; then grep -qFx -- "commit=$commit" "$new/PREBUILT" || { echo 'Tools commit mismatch.'; exit 1; }; fi
rm -f "$new/.windows-setup-done" "$new/.local-tools-sha256"
if [ -n "$local_tools" ]; then sha256sum "$local_tools" | cut -d ' ' -f1 > "$new/.local-tools-sha256"; fi
old="$VPL.old-$$"
if [ -e "$VPL" ]; then mv "$VPL" "$old"; fi
if mv "$new" "$VPL"; then rm -rf -- "$old"; else [ ! -e "$old" ] || mv "$old" "$VPL"; exit 1; fi
'@)
    } else {
    Invoke-MakeStep 3 'Get the tools' ($prefix + @'

# The sources are a shallow clone of this project; vphone-linux is a folder in it.
src="${VPL%/vphone-linux}"
if [ -f "$VPL/setup/setup.sh" ] && [ -f "$VPL/setup/create-vm.sh" ]; then
    before=$(git -C "$src" rev-parse HEAD 2>/dev/null || true)
    if git -C "$src" pull --ff-only -q 2>/dev/null; then
        after=$(git -C "$src" rev-parse HEAD)
        if [ "$before" != "$after" ]; then echo "PROGRESS Updated $src to $(git -C "$src" rev-parse --short HEAD); tools will be checked again."; rm -f "$VPL/.windows-setup-done"; fi
    else
        echo "PROGRESS Could not update $src (offline or local changes); using it as it is."
    fi
    echo "PROGRESS Using $src at $(git -C "$src" rev-parse --short HEAD 2>/dev/null || echo 'unknown revision')."
elif [ -e "$src" ]; then
    echo "Incomplete checkout at $src. Move it away and try again."; exit 1
else
    echo "PROGRESS Getting atomsprout/vphone-windows into $src."
    git clone --depth 1 https://github.com/atomsprout/vphone-windows.git "$src"
fi
'@)
    }
    # The parts vphone-cli puts inside the phone (vphoned, the launchd hook, SystemHook and the
    # libraries beside them) come from vphone-cli 2.20.0's release package; the boot ROMs stay
    # 2.17.1's, which the tools archive and the emulator were checked with. 2.20.0's hooks give
    # tweak libraries signed with ldid the CS_ADHOC flag themselves, so a phone made with them needs
    # no Phone > Jailbreak > Fix tweak signatures. The package is downloaded once and its hash is
    # checked; the 2.17.1 parts are kept beside the new ones.
    $guestParts = @'
want=2.20.0
want_sha=ba906cc7c3cc2aa1527a3102e06ea8a9f5251b356f64230cba15dd33c8f7419f
rel="$HOME/vphone-setup-work/vphone-release"
res="$rel/app/VPhone.bundle/Contents/Resources"
[ -d "$res/guest-resources" ] || { echo "No vphone-cli release package under $rel; run this again."; exit 1; }
if [ -f "$res/guest-resources/.vphone-cli-$want" ]; then
    echo "PROGRESS The phone's vphone-cli parts are $want's."
else
    zip="$rel/VPhone-$want.zip"
    if [ ! -f "$zip" ] || [ "$(sha256sum "$zip" | cut -d' ' -f1)" != "$want_sha" ]; then
        echo "PROGRESS Downloading vphone-cli $want's release package (47 MB) for the parts inside the phone."
        rm -f "$zip.part"
        curl -fL --connect-timeout 20 --retry 8 --retry-all-errors -o "$zip.part" \
            "https://github.com/Lakr233/vphone-cli/releases/download/$want/VPhone-$want.zip" || { echo "Could not download vphone-cli $want's release package."; exit 1; }
        [ "$(sha256sum "$zip.part" | cut -d' ' -f1)" = "$want_sha" ] || { rm -f "$zip.part"; echo "vphone-cli $want's release package does not have the expected SHA-256; it was deleted."; exit 1; }
        mv "$zip.part" "$zip"
    fi
    stage=$(mktemp -d "$rel/.guest-$want.XXXXXXXX")
    unzip -q "$zip" 'VPhone.bundle/Contents/Resources/guest-resources/*' -d "$stage" || { rm -rf "$stage"; echo "Could not unpack $zip."; exit 1; }
    new="$stage/VPhone.bundle/Contents/Resources/guest-resources"
    for f in vphoned vphoned.plist launchdhook-vphone.dylib SystemHook-vphone.dylib; do
        [ -s "$new/$f" ] || { rm -rf "$stage"; echo "vphone-cli $want's package has no $f."; exit 1; }
    done
    touch "$new/.vphone-cli-$want"
    old="$res/guest-resources.before-$want"
    rm -rf "$old"
    mv "$res/guest-resources" "$old"
    mv "$new" "$res/guest-resources"
    rm -rf "$stage"
    echo "PROGRESS The phone's vphone-cli parts are now $want's (the earlier ones are in $old)."
fi
'@
    Invoke-MakeStep 4 'Install packages and prepare tools' ($prefix + @'

cd "$VPL"
if [ -f .windows-setup-done ] && [ "$(cat .windows-setup-done)" = "$(uname -r)" ]; then echo 'PROGRESS Tools already prepared for this kernel; skipping setup.'
else ./setup/setup.sh -y && uname -r > .windows-setup-done; fi
'@ + "`n" + $guestParts)
    try { Stop-UsbHelpers } catch {}
    # More guest CPUs than performance cores make iOS wait on locks whose holders are not running: a
    # start took over 15 minutes instead of 73 s (see vphone.ps1), and issue 28 is a creation that
    # hung on six performance cores with eight guest CPUs busy. So the phone is made with no more
    # CPUs than the PC has performance cores, nor than WSL has processors. -Smp sets it by hand.
    $makeSmp = 8
    if ($Smp -gt 0) { $makeSmp = [Math]::Max(2, $Smp) }
    elseif ($env:VPHONE_SMP_CORES -ne '0') {
        try {
            Initialize-VPhoneCores; [void][VPhoneCores2]::Performance()
            $cores = [VPhoneCores2]::Cores
            if ($cores -gt 0 -and $cores -lt 8) { $makeSmp = [Math]::Max(2, $cores) }
        } catch {}
    }
    # The restore tools wait for the phone's USB device at each boot stage for ten times the time a
    # real device needs (VPHONE_RESTORE_TIMEOUT_SCALE in WSL, default 10). On a slow PC the
    # emulated iBSS can take longer than that, and the gpu-driver step ends with "Device did not
    # reconnect in DFU or recovery mode" (issue 58). Setting the variable on Windows passes it on.
    $restoreScale = ''
    if ($env:VPHONE_RESTORE_TIMEOUT_SCALE) {
        $n = 0
        if ([int]::TryParse($env:VPHONE_RESTORE_TIMEOUT_SCALE.Trim(), [ref]$n) -and $n -ge 1 -and $n -le 100) {
            $restoreScale = "export VPHONE_RESTORE_TIMEOUT_SCALE=$n`necho 'PROGRESS The restore tools wait $n times as long as a real device needs (VPHONE_RESTORE_TIMEOUT_SCALE).'`n"
        } else {
            Write-ProgressLine "PROGRESS VPHONE_RESTORE_TIMEOUT_SCALE='$($env:VPHONE_RESTORE_TIMEOUT_SCALE)' is not a whole number from 1 to 100; the default (10) is used."
        }
    }
    $make = "SMP=`$make_smp ./setup/create-vm.sh --device $($model.Id) --ios $($model.Ios) --scale $($model.Scale) --name $($model.Name) --no-first-boot -y"
    $again = "reinstall=$(if ($Reinstall) { 1 } else { 0 })`nmake_smp=$makeSmp`n" + @'
n=$(nproc 2>/dev/null || echo 8)
if [ "$make_smp" -gt "$n" ]; then make_smp=$n; fi
if [ "$make_smp" -lt 2 ]; then make_smp=2; fi
if [ "$make_smp" -lt 8 ]; then echo "PROGRESS The phone is made with $make_smp processors, not eight: no more than the performance cores of this PC, the processors of WSL, or -Smp."; fi
export SMP=$make_smp
'@ + "`n" + $restoreScale
    Invoke-MakeStep 5 'Download firmware and make phone (a few hours)' ($prefix + "`n" + $again + @'
cd "$VPL"
vm="$VSETUP_DEVICES/$VMNAME"
state="$vm/.create-state"
# Changing the installed system (the cfw step) starts the phone's disk in a helper system. If that
# stopped part way, or the finished phone does not start, the disk is in an unknown state: install
# iOS again on a blank one, from the firmware that is already prepared, and change that.
if grep -qxs restore "$state" && { [ "$reinstall" = 1 ] || { ! grep -qxs cfw "$state" && [ -d "$vm/.runs-sshrd" ]; }; }; then
    echo 'PROGRESS Installing iOS again on a blank disk.'
    "$VPL/tools/dfu-stop.sh" "$vm" || true
    if ls "$vm"/*_Restore/BuildManifest.plist.full-restore >/dev/null 2>&1; then
        "$VPL/tools/restore-tree-mode.sh" "$VSETUP_DEVICES" "$VMNAME" full
    fi
    grep -vxE 'restore|cfw|booted' "$state" > "$state.new" || true
    mv "$state.new" "$state"
    rm -rf "$vm/.runs-sshrd"
elif [ "$reinstall" = 1 ]; then
    echo 'PROGRESS There is no installed phone to repeat; making it from where it stopped.'
fi
if grep -qxs cfw "$state" 2>/dev/null; then
    # Said with its date: someone who expects a new phone should know this one is older.
    echo "PROGRESS REUSED A phone of this model was made here on $(date -r "$state" '+%Y-%m-%d %H:%M'); it is copied, not made again."
else
    # The phone's RAM (8 GB) lives in /dev/shm, which WSL makes half its memory: on 10 to 16 GB
    # that is too small, and QEMU would stop.
    shm=$(df -Pk /dev/shm | awk 'NR==2 {print $2}')
    if [ "$shm" -lt 9437184 ]; then echo 'PROGRESS Enlarging /dev/shm to 9 GB for the phone being made.'; sudo mount -o remount,size=9G /dev/shm; fi
    # The phone's first start is left to Windows: WSL has only a software Vulkan driver, which
    # stopped it every time, and the Windows graphics driver is faster anyway.
    MAKECOMMAND
fi
./setup/start-vm.sh --stop "$VMNAME"
# iOS starts by itself only with auto-boot set; without it the phone stops in recovery mode.
{ grep -aq 'auto-boot=true' "$vm/nvram.bin" && ! grep -aq 'auto-boot=false' "$vm/nvram.bin"; } || { echo 'The phone was made but would stop in recovery mode (auto-boot is off). Run again with "Install iOS again".'; exit 1; }
'@.Replace('MAKECOMMAND', $make))
    try { Stop-UsbHelpers } catch {}
    # A copy that was interrupted starts over; a finished or foreign one is left to the step below.
    $disk = Join-Path $Destination 'Disk.img'
    if (-not (Test-Path -LiteralPath (Join-Path $Destination '.vphone-copy-done')) -and
        ((Test-Path -LiteralPath (Join-Path $Destination '.vphone-copy-started')) -or -not (Get-ChildItem -LiteralPath $Destination -Force | Select-Object -First 1))) {
        [IO.File]::Create((Join-Path $Destination '.vphone-copy-started')).Close()
        [IO.File]::Create($disk).Close()
        & fsutil.exe sparse setflag $disk | Out-Null
        if ($LASTEXITCODE -ne 0) { Write-ProgressLine 'PROGRESS This drive has no sparse files: the phone will take its full 64 GB.' }
    }
    Invoke-MakeStep 6 'Copy phone to Windows and verify' ($prefix + "`n" + 'dest=' + (Quote-Bash $linuxDestination) + @'

src="$VSETUP_DEVICES/$VMNAME"
for f in Disk.img nvram.bin ecid config.plist; do [ -s "$src/$f" ] || { echo "Missing source file: $f"; exit 1; }; done
if [ -f "$dest/.vphone-copy-done" ] && cmp -s "$src/.create-state" "$dest/.create-state" && cmp -s "$src/ecid" "$dest/ecid"; then
    valid=1
    for f in Disk.img nvram.bin ecid config.plist; do [ -s "$dest/$f" ] && [ "$(stat -c %s "$src/$f")" = "$(stat -c %s "$dest/$f")" ] || valid=0; done
    [ "$valid" = 0 ] || { echo 'PROGRESS Windows copy already complete; skipping copy.'; exit 0; }
fi
if [ -n "$(ls -A "$dest")" ] && [ ! -f "$dest/.vphone-copy-started" ]; then
    echo 'Destination is not empty. Choose an empty folder; existing phone data will not be overwritten.'; exit 1
fi
touch "$dest/.vphone-copy-started"
free=$(df -Pk "$dest" | awk 'NR==2 {print $4}')
used=$(du -sk "$dest" | awk '{print $1}')
needed=$(du -sk "$src" | awk '{print $1}')
[ "$((free + used))" -ge "$needed" ] || { echo 'Not enough free space at the Windows destination to finish the phone copy.'; exit 1; }
echo "PROGRESS Copying $((needed / 1048576)) GB to Windows."
# Disk.img was created by Windows as an empty sparse file; writing only its used blocks keeps it
# as small as it is in WSL. Everything else is copied normally.
size=$(stat -c %s "$src/Disk.img")
[ "$(stat -c %s "$dest/Disk.img" 2>/dev/null || echo 0)" = 0 ] || { echo 'The Windows disk file is not new.'; exit 1; }
truncate -s "$size" "$dest/Disk.img"
dd if="$src/Disk.img" of="$dest/Disk.img" bs=4M conv=sparse,notrunc status=none
# A socket or pipe that a stopped helper left behind (seen: .runs-dfu/vusb.sock after -Reinstall)
# cannot be made on a Windows drive and would stop the copy. Nothing runs at this point.
find "$src" \( -type s -o -type p \) -delete
(cd "$src" && find . -mindepth 1 -maxdepth 1 ! -name Disk.img -exec cp -r -t "$dest/" {} +)
# A full comparison reads 64 GB back through WSL and takes over an hour. Compare every size, the
# contents of the small files, and 256 places spread over the disk.
echo 'PROGRESS Checking the copy.'
[ "$(stat -c %s "$dest/Disk.img")" = "$size" ] || { echo 'Copy verification failed: Disk.img size'; exit 1; }
for f in nvram.bin ecid config.plist; do cmp -s "$src/$f" "$dest/$f" || { echo "Copy verification failed: $f"; exit 1; }; done
i=0
while [ "$i" -lt 256 ]; do
    at=$((i * (size / 256)))
    cmp -s -n 1048576 -i "$at" "$src/Disk.img" "$dest/Disk.img" || { echo "Copy verification failed: Disk.img at $at"; exit 1; }
    i=$((i + 1))
done
touch "$dest/.vphone-copy-done"
'@)
    foreach ($name in 'Disk.img', 'nvram.bin', 'ecid', 'config.plist') {
        if (-not (Test-Path -LiteralPath (Join-Path $Destination $name) -PathType Leaf)) { throw "Windows copy has no $name." }
    }
    # The copy leaves Windows' memory full of WSL's file cache; the phone cannot start until it is back.
    try { & wsl.exe @wslDistro -u root -- sh -c 'sync; echo 3 > /proc/sys/vm/drop_caches' 2>$null | Out-Null } catch {}
    if ($ownDistro) {
        if ($RemoveDistro) {
            Write-ProgressLine 'PROGRESS Removing the build environment.'
            & wsl.exe --unregister vphone-make | Out-Null
            if ($LASTEXITCODE -ne 0) { throw 'The phone is complete, but removing vphone-make failed.' }
        } else {
            $used = Invoke-Linux 'df -h / | awk ''NR==2 {print $3}'''
            Write-ProgressLine "PROGRESS Build environment usage: $used. Remove it with: wsl --unregister vphone-make"
            & wsl.exe --terminate vphone-make | Out-Null
        }
    }
    for ($i = 0; $i -lt 24; $i++) {
        # FreeVirtualMemory is in KB. The phone has 8 GB; the emulator needs more on top.
        if ((Get-CimInstance Win32_OperatingSystem).FreeVirtualMemory -gt 14MB) { break }
        if ($i -eq 0) { Write-ProgressLine 'PROGRESS Waiting for WSL to give back memory (up to 2 minutes).' }
        Start-Sleep -Seconds 5
    }
    # A run that was quiet for a while and then finished needs no report.
    if ($script:quietReport) { Remove-Item -LiteralPath $script:quietReport -Force -ErrorAction SilentlyContinue }
    Write-ProgressLine "DONE $Destination"
} catch {
    $reason = $_.Exception.Message
    if ($reason -notmatch '^Cancelled') {
        try { $reason += " Details for a problem report: $(Save-FailureReport $reason)" } catch {}
    }
    try { Write-ProgressLine "FAILED $reason" } catch {}
    exit 1
} finally {
    if (-not $ownDistro) { try { & wsl.exe @wslDistro -u root -- rm -f /etc/sudoers.d/vphone-windows-make 2>$null | Out-Null } catch {} }
}
