# The phones this app can make, and what a phone folder holds. Used by the launcher, the maker and
# the window. Id is Apple's model, Name is the folder the maker uses in WSL. System is what Apple
# calls its system where that is not iOS. FirstPage $false keeps a model off the first page's
# one-click buttons: it is offered in the Make a phone window only.
$PhoneDevices = @(
    [pscustomobject]@{ Id = 'iPhone17,3'; Title = 'iPhone 16'; Ios = '27.0.1'; Scale = 2; Name = 'ios27'; Download = '13.5'; Foldable = $false
        Note = 'The phone this project is tested with.' }
    [pscustomobject]@{ Id = 'iPhone19,4'; Title = 'iPhone Duo'; Ios = '27.1'; Scale = 3; Name = 'iphone-duo'; Download = '14'; Foldable = $true
        Note = 'Folds. Draws almost twice as many pixels, so it needs more of the graphics card.' }
    [pscustomobject]@{ Id = 'iPad16,1'; Title = 'iPad mini'; System = 'iPadOS'; Ios = '27.0.1'; Scale = 2; Name = 'ipad-mini'; Download = '13'; Foldable = $false
        Note = 'New: made and started once on the test PC. Draws 1488 x 2266 pixels, 2.5 times as many as the iPhone 16, and scrolled at 30 frames a second on the test PC where the iPhone 16 reached 60.' }
)
$PhoneFiles = 'Disk.img', 'nvram.bin', 'ecid', 'config.plist'

# The value of a key of a property list's top dictionary (text values only).
function Get-PlistText([string]$Path, [string]$Key) {
    try {
        [xml]$plist = Get-Content -LiteralPath $Path -Raw
        $nodes = $plist.plist.dict.ChildNodes
        for ($i = 0; $i -lt $nodes.Count - 1; $i++) {
            if ($nodes[$i].Name -eq 'key' -and $nodes[$i].InnerText -eq $Key) { return $nodes[$i + 1].InnerText }
        }
    } catch { }
    return ''
}

# What a phone folder is: its model, title and iOS version. The version is the one it was made
# with, from the name of its firmware folder; it is empty when that folder is not there.
# "iOS 27.0.1" or "iPadOS 27.0.1" for an entry of $PhoneDevices.
function Get-PhoneSystem($Model) {
    $name = 'iOS'
    if ($Model.PSObject.Properties['System'] -and $Model.System) { $name = $Model.System }
    "$name $($Model.Ios)"
}

function Get-PhoneInfo([string]$Folder) {
    $id = Get-PlistText (Join-Path $Folder 'config.plist') 'guestProductType'
    if (-not $id) { $id = 'iPhone17,3' }
    $known = $null
    foreach ($d in $PhoneDevices) { if ($d.Id -eq $id) { $known = $d; break } }
    $ios = ''
    try {
        foreach ($dir in [IO.Directory]::EnumerateDirectories($Folder, '*_Restore')) {
            if ([IO.Path]::GetFileName($dir) -match '_(\d+(\.\d+)+)_') { $ios = $Matches[1] }
            break
        }
    } catch { }
    if (-not $ios -and $known) { $ios = $known.Ios }
    [pscustomobject]@{
        Folder = $Folder; Id = $id; Ios = $ios
        Title = $(if ($known) { $known.Title } else { $id })
        Foldable = [bool]($known -and $known.Foldable)
    }
}

function Test-PhoneFolder([string]$Folder) {
    if (-not $Folder) { return $false }
    foreach ($name in $PhoneFiles) {
        # Join-Path and Test-Path stop with an error when the drive is not there.
        if (-not [IO.File]::Exists([IO.Path]::Combine($Folder, $name))) { return $false }
    }
    return $true
}

# The C# class VPhoneCores2: Performance() gives the affinity mask of the performance-core threads of
# a hybrid CPU (0 where that does not apply), and Cores the physical cores guest CPUs run on. Used by
# the launcher and by the maker, which both give a phone no more CPUs than that. TotalMemory() and
# VideoControllers() read RAM and display adapters via Win32 without loading WMI/CimCmdlets.
function Initialize-VPhoneCores {
    if (-not ('VPhoneCores2' -as [type])) {
            Add-Type @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
public static class VPhoneCores2 {
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern bool GetLogicalProcessorInformationEx(int rel, IntPtr buf, ref int len);
    [DllImport("kernel32.dll")]
    static extern ushort GetActiveProcessorGroupCount();
    [StructLayout(LayoutKind.Sequential)]
    struct MEMORYSTATUSEX {
        public uint dwLength, dwMemoryLoad;
        public ulong ullTotalPhys, ullAvailPhys, ullTotalPageFile, ullAvailPageFile, ullTotalVirtual, ullAvailVirtual, ullAvailExtendedVirtual;
    }
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern bool GlobalMemoryStatusEx(ref MEMORYSTATUSEX s);
    [StructLayout(LayoutKind.Sequential)]
    struct SP_DEVINFO_DATA { public uint cbSize; public Guid ClassGuid; public uint DevInst; public IntPtr Reserved; }
    [DllImport("setupapi.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    static extern IntPtr SetupDiGetClassDevsW(ref Guid classGuid, string enumerator, IntPtr hwndParent, uint flags);
    [DllImport("setupapi.dll", SetLastError=true)]
    static extern bool SetupDiEnumDeviceInfo(IntPtr set, uint index, ref SP_DEVINFO_DATA data);
    [DllImport("setupapi.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    static extern bool SetupDiGetDeviceRegistryPropertyW(IntPtr set, ref SP_DEVINFO_DATA data, uint prop, out uint regType, byte[] buf, uint size, out uint reqSize);
    [DllImport("setupapi.dll", SetLastError=true)]
    static extern bool SetupDiDestroyDeviceInfoList(IntPtr set);
    // Physical cores that guest CPUs run on: the performance cores of a hybrid CPU, else all. 0 if unknown.
    public static int Cores;
    public static long Performance() {
        Cores = 0;
        if (IntPtr.Size != 8 || GetActiveProcessorGroupCount() != 1) return 0;
        int len = 0;
        GetLogicalProcessorInformationEx(0, IntPtr.Zero, ref len);
        if (len <= 0) return 0;
        IntPtr buf = Marshal.AllocHGlobal(len);
        try {
            if (!GetLogicalProcessorInformationEx(0, buf, ref len)) return 0;
            long best = 0; int top = -1, off = 0, cores = 0; bool mixed = false;
            while (off < len) {
                if (len - off < 48) return 0;
                int size = Marshal.ReadInt32(buf, off + 4);
                if (size < 48 || size > len - off || Marshal.ReadInt32(buf, off) != 0) return 0;
                byte cls = Marshal.ReadByte(buf, off + 9);
                short groups = Marshal.ReadInt16(buf, off + 30);
                long mask = Marshal.ReadInt64(buf, off + 32);
                short group = Marshal.ReadInt16(buf, off + 40);
                if (groups != 1 || group != 0) return 0;
                if (top >= 0 && cls != top) mixed = true;
                if (cls > top) { top = cls; best = mask; cores = 1; }
                else if (cls == top) { best |= mask; cores++; }
                off += size;
            }
            Cores = cores;
            return mixed ? best : 0;
        } finally { Marshal.FreeHGlobal(buf); }
    }
    public static ulong TotalMemory() {
        var s = new MEMORYSTATUSEX { dwLength = (uint)Marshal.SizeOf(typeof(MEMORYSTATUSEX)) };
        return GlobalMemoryStatusEx(ref s) ? s.ullTotalPhys : 0UL;
    }
    static string ReadDevProp(IntPtr set, ref SP_DEVINFO_DATA data, uint prop, ref byte[] buf) {
        uint type, req;
        if (!SetupDiGetDeviceRegistryPropertyW(set, ref data, prop, out type, buf, (uint)buf.Length, out req)) {
            if (Marshal.GetLastWin32Error() != 122 || req <= (uint)buf.Length || req > 65536) return null;
            buf = new byte[req];
            if (!SetupDiGetDeviceRegistryPropertyW(set, ref data, prop, out type, buf, (uint)buf.Length, out req)) return null;
        }
        if (req < 2) return null;
        string s = Encoding.Unicode.GetString(buf, 0, (int)req).TrimEnd('\0');
        return s.Length > 0 ? s : null;
    }
    public static string[] VideoControllers() {
        var guid = new Guid("4d36e968-e325-11ce-bfc1-08002be10318");
        IntPtr h = SetupDiGetClassDevsW(ref guid, null, IntPtr.Zero, 2); // DIGCF_PRESENT
        if (h == new IntPtr(-1)) return new string[0];
        var list = new List<string>();
        try {
            var data = new SP_DEVINFO_DATA { cbSize = (uint)Marshal.SizeOf(typeof(SP_DEVINFO_DATA)) };
            var buf = new byte[1024];
            for (uint i = 0; SetupDiEnumDeviceInfo(h, i, ref data); i++) {
                string name = ReadDevProp(h, ref data, 0x0C, ref buf); // SPDRP_FRIENDLYNAME
                if (name == null) name = ReadDevProp(h, ref data, 0x00, ref buf); // SPDRP_DEVICEDESC
                if (name != null) list.Add(name);
            }
        } finally { SetupDiDestroyDeviceInfoList(h); }
        return list.ToArray();
    }
}
'@ -ErrorAction Stop
    }
}

# What this PC has, for Get-PcCheck: apart from it, so that the check can be run on made-up PCs.
# Folder is where the phone will be (its drive's free space is read); empty leaves that out.
function Get-PcFacts([string]$Folder) {
    $facts = [pscustomobject]@{ Cores = 0; MemoryGB = 0; Cards = @(); Drive = ''; FreeGB = -1; SystemDrive = $env:SystemDrive; SystemFreeGB = -1; Wsl = $false }
    try { Initialize-VPhoneCores; [void][VPhoneCores2]::Performance(); $facts.Cores = [VPhoneCores2]::Cores } catch { }
    try {
        $mem = if ('VPhoneCores2' -as [type]) { [VPhoneCores2]::TotalMemory() } else { [uint64]0 }
        if ($mem -gt 0) { $facts.MemoryGB = [int][Math]::Round($mem / 1GB) }
        else { $facts.MemoryGB = [int][Math]::Round((Get-CimInstance Win32_ComputerSystem -ErrorAction Stop).TotalPhysicalMemory / 1GB) }
    } catch { }
    try {
        $cards = if ('VPhoneCores2' -as [type]) { @([VPhoneCores2]::VideoControllers()) } else { @() }
        if ($cards.Count) { $facts.Cards = @($cards) }
        else { $facts.Cards = @(Get-CimInstance Win32_VideoController -ErrorAction Stop | ForEach-Object { [string]$_.Name } | Where-Object { $_ }) }
    } catch { }
    if ($Folder) {
        try {
            $root = [IO.Path]::GetPathRoot([IO.Path]::GetFullPath($Folder))
            $drive = New-Object IO.DriveInfo($root)
            $facts.Drive = $root; $facts.FreeGB = [int][Math]::Floor($drive.AvailableFreeSpace / 1GB)
        } catch { }
    }
    try {
        $system = New-Object IO.DriveInfo($facts.SystemDrive)
        $facts.SystemFreeGB = [int][Math]::Floor($system.AvailableFreeSpace / 1GB)
    } catch { }
    $facts.Wsl = [bool](Get-Command wsl.exe -ErrorAction SilentlyContinue)
    $facts
}

# What to tell the user about this PC before a phone is made or started: lines with a Level
# ('ok', 'note', 'problem') and a Text. It decides nothing: the maker and the launcher keep their own
# rules and stop where they must. NeedGB is the free space a creation needs on the drive (0: none
# is made). Every sentence says only what was run: NVIDIA and eight performance cores are the test
# machine; six cores and AMD come from reports.
function Get-PcCheck($Facts, [int]$NeedGB = 0) {
    $lines = New-Object Collections.Generic.List[object]
    $say = { param($level, $text) $lines.Add([pscustomobject]@{ Level = $level; Text = $text }) }
    if ($Facts.Cores -ge 8) { & $say 'ok' "Processor: $($Facts.Cores) performance cores. The phone gets 8 processors." }
    elseif ($Facts.Cores -ge 4) { & $say 'note' "Processor: $($Facts.Cores) performance cores, so the phone gets $($Facts.Cores) processors, not 8. Making a phone and starting it take longer than the times given; that is expected." }
    elseif ($Facts.Cores -gt 0) { & $say 'problem' "Processor: $($Facts.Cores) performance cores, so the phone gets $([Math]::Max(2, $Facts.Cores)) processors, not 8. Nothing this small was tried; expect it to be very slow." }
    else { & $say 'note' 'Processor: the number of performance cores could not be read.' }
    if ($Facts.MemoryGB -ge 24) { & $say 'ok' "Memory: $($Facts.MemoryGB) GB." }
    elseif ($Facts.MemoryGB -ge 16) {
        $more = if ($NeedGB) { ' WSL takes half of it unless told otherwise, and making a phone needs 10 GB there: the maker says how to raise it if it stops for that.' } else { '' }
        & $say 'note' "Memory: $($Facts.MemoryGB) GB. The phone takes 8 GB of it.$more"
    }
    elseif ($Facts.MemoryGB -gt 0) { & $say 'problem' "Memory: $($Facts.MemoryGB) GB. The phone alone takes 8 GB, and this project asks for 16 GB or more." }
    else { & $say 'note' 'Memory: could not be read.' }
    $cards = @($Facts.Cards)
    $named = $cards -join ', '
    if ($cards -match 'NVIDIA') { & $say 'ok' "Graphics: $named. NVIDIA cards are the tested ones." }
    elseif ($cards -match 'AMD|Radeon') { & $say 'note' "Graphics: $named. AMD cards start the phone, but the picture has blocks of noise that are not fixed yet." }
    elseif ($cards -match 'Intel') { & $say 'note' "Graphics: $named. Intel graphics were not tried; a report of what happens is welcome." }
    elseif ($cards.Count) { & $say 'note' "Graphics: $named. Not tried." }
    else { & $say 'note' 'Graphics: no card could be read.' }
    if ($NeedGB) {
        if ($Facts.FreeGB -lt 0) { & $say 'note' "Free space: could not be read. A creation needs about $NeedGB GiB." }
        elseif ($Facts.FreeGB -ge $NeedGB) { & $say 'ok' "Free space on $($Facts.Drive) $($Facts.FreeGB) GiB; a creation needs about $NeedGB." }
        else { & $say 'problem' "Free space on $($Facts.Drive) $($Facts.FreeGB) GiB; a creation needs about $NeedGB there (less when the build environment is on another drive). The maker stops at once when there is too little." }
        & $say (Get-SystemDriveSpaceLevel $Facts.SystemFreeGB) (Get-SystemDriveSpaceText $Facts.SystemDrive $Facts.SystemFreeGB)
        if ($Facts.Wsl) { & $say 'ok' 'WSL: found.' }
        else { & $say 'problem' 'WSL: missing. Run wsl --install --no-distribution in an administrator PowerShell and restart Windows.' }
    }
    , $lines.ToArray()
}

# Keep this advisory: swap and paging locations and sizes can be customised.
function Get-SystemDriveSpaceLevel($FreeGB) {
    if ($null -eq $FreeGB -or $FreeGB -lt 20) { return 'note' }
    'ok'
}
function Get-SystemDriveSpaceText([string]$Drive, $FreeGB) {
    if ($null -eq $FreeGB -or $FreeGB -lt 0) { return 'Windows system drive: free space could not be read.' }
    if ($FreeGB -lt 20) { return "Windows system drive ${Drive}: $FreeGB GiB free. Free at least 20 GiB before making a phone; Windows paging and WSL swap may need space here even when the phone is on another drive." }
    "Windows system drive ${Drive}: $FreeGB GiB free (20 GiB recommended for Windows paging and WSL swap)."
}

# The check as text, one line each.
function Format-PcCheck($Check) {
    $mark = @{ ok = 'OK      '; note = 'Note    '; problem = 'Problem ' }
    (@($Check) | ForEach-Object { $mark[$_.Level] + $_.Text }) -join "`r`n"
}

# The parts of making a phone, in order, with how long each took on the test machine (seconds,
# iPhone 16, firmware already downloaded. Installing: the mean of two creations of 2026-12-10, one
# with 8 processors and one with 6, 19 and 37 minutes. Setting up: one creation of 2026-12-11 with
# the tools of 0.5.18, 8 processors, 30 minutes; it was 46 and 40 before). Key is the name
# create-vm.sh gives its step in the log; 'copy' is the maker's own sixth step. Seconds 0: too short
# to count, or (the download) not this PC's speed but the connection's.
$MakeParts = @(
    [pscustomobject]@{ Key = 'sanity'; Title = 'Check the tools'; ShortTitle = 'Check the tools'; Seconds = 0 }
    [pscustomobject]@{ Key = 'bundle'; Title = 'Lay out the phone folder'; ShortTitle = 'Lay out the phone folder'; Seconds = 0 }
    [pscustomobject]@{ Key = 'firmware'; Title = 'Download the firmware (as fast as the connection)'; ShortTitle = 'Download the firmware'; Seconds = 0 }
    [pscustomobject]@{ Key = 'gpu-driver'; Title = 'Get the graphics driver'; ShortTitle = 'Get the graphics driver'; Seconds = 0 }
    [pscustomobject]@{ Key = 'prepare'; Title = 'Unpack the firmware'; ShortTitle = 'Unpack the firmware'; Seconds = 19 }
    [pscustomobject]@{ Key = 'patch'; Title = 'Change the boot files for the emulator'; ShortTitle = 'Change the boot files for the emulator'; Seconds = 52 }
    [pscustomobject]@{ Key = 'restore'; Title = 'Install iOS'; ShortTitle = 'Install iOS'; Seconds = 1685 }
    [pscustomobject]@{ Key = 'cfw'; Title = 'Set iOS up (the longest part; quiet for long stretches)'; ShortTitle = 'Set iOS up'; Seconds = 1777 }
    [pscustomobject]@{ Key = 'copy'; Title = 'Copy the phone to Windows'; ShortTitle = 'Copy the phone to Windows'; Seconds = 145 }
)

# Follows a maker's log. State is a hashtable that starts empty; Lines are the log's new lines; Now
# is when they were read. It keeps the maker's step (Step, StepText), the part being worked on
# (Part, Since) and how long the finished parts took (Took: seconds by key).
function Update-MakeState([hashtable]$State, [string[]]$Lines, [datetime]$Now) {
    if (-not $State.ContainsKey('Took')) { $State.Took = @{}; $State.Step = 0; $State.StepText = ''; $State.Part = ''; $State.Since = $Now }
    $start = [string][char]0x25B6; $skipped = [string][char]0x2022
    $esc = [char]27; $ord = [StringComparison]::Ordinal
    foreach ($raw in $Lines) {
        if (-not $raw -or $raw.Length -lt 4) { continue }
        $line = if ($raw.IndexOf($esc) -ge 0) { $raw -replace "$([char]27)\[[0-9;]*m", '' } else { $raw }
        if ($line.StartsWith('==>', $ord)) {
            if ($line -match "^==> $start (\S+)\s*$") { $State.Part = $Matches[1]; $State.Since = $Now }
            elseif ($line -match '^==>\s+(\S+) took (\d+) min (\d+) s\s*$') { $State.Took[$Matches[1]] = [int]$Matches[2] * 60 + [int]$Matches[3] }
            elseif ($line -match "^==>\s+$skipped (\S+)\s+\(already done\)") { $State.Took[$Matches[1]] = 0 }
        }
        elseif ($line.StartsWith('STEP ', $ord) -and $line -cmatch '^STEP (\d+)/6 (.+)$') {
            $State.Step = [int]$Matches[1]; $State.StepText = $Matches[2]
            if ($State.Step -eq 6) { $State.Part = 'copy'; $State.Since = $Now } elseif ($State.Step -lt 5) { $State.Part = '' }
        }
        elseif ($line.StartsWith('PROGRESS ', $ord) -and $line -cmatch '^PROGRESS Step 6 finished in (\d+):(\d+):(\d+)') {
            $State.Took['copy'] = [int]$Matches[1] * 3600 + [int]$Matches[2] * 60 + [int]$Matches[3]
        }
    }
}

# One line for the window: which part of the creation this is and about how long is left. The time
# is the test machine's for the parts to come, times 1.35 for an iPhone Duo (its whole creation took
# that much longer there). It is not fitted to this PC: in the two creations measured, the one whose
# installing took twice as long was the faster one at setting up, so one part's time says nothing
# about the next. An estimate: it says "about", names the test PC and rounds to five minutes.
function Get-MakeProgress([hashtable]$State, [string]$DeviceId, [datetime]$Now) {
    if (-not $State.Step) { return '' }
    $head = "Step $($State.Step) of 6"
    $model = if ($DeviceId -eq 'iPhone19,4') { 1.35 } else { 1.0 }
    $at = -1
    for ($i = 0; $i -lt $MakeParts.Count; $i++) { if ($MakeParts[$i].Key -eq $State.Part) { $at = $i } }
    $left = 0.0; $spent = [Math]::Max(0.0, ($Now - $State.Since).TotalSeconds); $over = $false
    for ($i = 0; $i -lt $MakeParts.Count; $i++) {
        $part = $MakeParts[$i]
        if ($State.Took.ContainsKey($part.Key) -and $i -ne $at) { continue }
        $whole = $part.Seconds * $model
        if ($i -eq $at) {
            if ($whole -gt 0 -and $spent -gt $whole * 1.25) { $over = $true }
            $left += [Math]::Max($whole - $spent, $whole * 0.1)
        } elseif ($i -gt $at) { $left += $whole }
    }
    $time = {
        param([double]$seconds)
        $minutes = [int]([Math]::Ceiling($seconds / 300.0) * 5)
        if ($minutes -lt 60) { "$minutes min" } else { '{0} h {1:00} min' -f [Math]::Floor($minutes / 60), ($minutes % 60) }
    }
    $rest = if ($left -lt 150) { 'A few minutes left.' } else { "About $(& $time $left) left on a PC like the test PC." }
    if ($at -lt 0) { return "${head}: $($State.StepText). The phone itself takes about $(& $time $left) after this on a PC like the test PC, plus the firmware download." }
    $part = $MakeParts[$at]
    $text = "$head, part $($at + 1) of $($MakeParts.Count): $($part.Title). $([int][Math]::Floor($spent / 60)) min so far."
    if ($part.Key -eq 'firmware') { return "$text About $(& $time $left) after the download." }
    if ($over) { return "$text This part is taking longer than on the test PC. $rest" }
    "$text $rest"
}

# The creation as a list for the window: every part with what it took, how long it has run, or
# about how long it takes on the test PC (the times of Get-MakeProgress, with the same limits).
# Fraction is the share of the estimated time that is behind; it stays 0 through the preparing
# steps and the download, which have no estimate.
function Get-MakeSteps([hashtable]$State, [string]$DeviceId, [datetime]$Now) {
    $model = if ($DeviceId -eq 'iPhone19,4') { 1.35 } else { 1.0 }
    $about = { param([double]$s) if ($s -lt 90) { 'about a minute on the test PC' } else { "about $([int][Math]::Round($s / 60)) min on the test PC" } }
    $took = { param([double]$s) if ($s -le 0) { 'already done' } elseif ($s -lt 60) { "$([int]$s) s" } else { "$([int][Math]::Floor($s / 60)) min" } }
    $lines = New-Object Collections.Generic.List[string]
    $step = [int]$State.Step
    if ($step -lt 5) {
        $lines.Add("Now`tPrepare WSL and the tools" + $(if ($step) { " (step $step of 6: $($State.StepText))" } else { '' }))
    } else { $lines.Add("Done`tPrepare WSL and the tools") }
    $at = -1
    for ($i = 0; $i -lt $MakeParts.Count; $i++) { if ($State.Part -and $MakeParts[$i].Key -eq $State.Part) { $at = $i } }
    $spent = if ($State.ContainsKey('Since')) { [Math]::Max(0.0, ($Now - $State.Since).TotalSeconds) } else { 0.0 }
    $total = 0.0; $behind = 0.0
    for ($i = 0; $i -lt $MakeParts.Count; $i++) {
        $part = $MakeParts[$i]; $whole = $part.Seconds * $model; $total += $whole
        $title = $part.ShortTitle
        if ($i -eq $at) {
            $behind += [Math]::Min($spent, $whole)
            $lines.Add("Now`t${title}: $([int][Math]::Floor($spent / 60)) min so far" + $(if ($whole -gt 0) { '; ' + (& $about $whole) } else { '' }))
        } elseif ($State.ContainsKey('Took') -and $State.Took.ContainsKey($part.Key)) {
            $behind += $whole
            $lines.Add("Done`t${title}: $(& $took $State.Took[$part.Key])")
        } elseif ($i -lt $at -or $step -gt 5) {
            $behind += $whole; $lines.Add("Done`t$title")
        } else {
            $lines.Add("`t$title" + $(if ($whole -gt 0) { ': ' + (& $about $whole) } else { '' }))
        }
    }
    [pscustomobject]@{ Lines = $lines.ToArray(); Fraction = $(if ($total -gt 0) { [Math]::Min(1.0, $behind / $total) } else { 0.0 }) }
}
