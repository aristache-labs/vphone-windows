# vphone-ctl: talk to vphoned (the control daemon inside iOS) from Windows.
#
#   vphone-ctl.ps1 -Button home|power|wake|volume-up|volume-down|mute
#   vphone-ctl.ps1 -Unlock
#   vphone-ctl.ps1 -Clock            set the guest clock from this PC
#   vphone-ctl.ps1 -Stop             shut iOS down cleanly; QEMU exits by itself
#   vphone-ctl.ps1 -Install App.ipa [-Launch bundle.id]
#   vphone-ctl.ps1 -Screenshot out.jpg
#   vphone-ctl.ps1 -Rpc method -Params '{"k":"v"}'
#   vphone-ctl.ps1 -OpenGLES         turn OpenGL ES on in a phone made before 0.5.32
#   vphone-ctl.ps1 -FixTweaks        give a jailbreak's tweak libraries CS_ADHOC, so tweaks load
#   vphone-ctl.ps1 -Attend           the phone's window: menu bar, picture, status bar; waits for
#                                    boot, then syncs the clock and unlocks
#   vphone-ctl.ps1 -Bar              the same window for a phone that is already running
#
# QEMU's virtio-vsock-user-pci listens on 127.0.0.1:<Port>; a connection starts
# with "CONNECT 1339`n" and then carries plain HTTP to vphoned.
param(
    [int]$Port = 4456,
    [string]$Button, [switch]$Unlock, [switch]$Clock, [switch]$Stop,
    [string]$Install, [string]$Launch, [string]$Screenshot, [string]$Rpc, [string]$Params = '{}', [switch]$OpenGLES, [switch]$FixTweaks,
    [switch]$Attend, [switch]$Bar, [int]$QemuPid = 0, [string]$DropFile, [string]$VM, [int]$Qmp = 4455, [int]$Control = 0
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'vphone-transfer-ui.ps1')
. (Join-Path $PSScriptRoot 'vphone-devices.ps1')

function Format-VphonedError([string]$Message) {
    if ($Message -match 'force_required') {
        return "$Message`nThis action requires confirmation. Confirm the action before repeating the RPC with force: true; it has not been retried automatically."
    }
    return $Message
}

function Get-InstallFailure([string]$Text) {
    $Text = ($Text -replace '(?m)^Uploaded \d+ / \d+ bytes\s*', '').Trim()
    $plain = $Text
    $first = $Text.IndexOf('{'); $last = $Text.LastIndexOf('}')
    if ($first -ge 0 -and $last -gt $first) {
        try {
            $errorObject = $Text.Substring($first, $last - $first + 1) | ConvertFrom-Json
            if ($errorObject.error) { $errorObject = $errorObject.error }
            if ($errorObject.code -or $errorObject.message) {
                $plain = "$($errorObject.code): $($errorObject.message)".Trim(':', ' ')
            }
        } catch {}
    }
    if ($plain -match 'encrypt|FairPlay|DRM') { return 'This app is encrypted and cannot be installed.' }
    if ($plain -match 'not.*\.ipa|expected.*\.ipa|invalid.ipa|invalid.*archive') { return 'Choose a valid .ipa app file.' }
    if ($plain -match 'timed? ?out|timeout') { return 'The phone took too long to respond; try again.' }
    if ($plain -match 'refused|not.ready|not up yet|did not accept|unreachable|not connected|no connection') { return 'The phone is not ready; wait for iOS to start and try again.' }
    if (-not $plain) { return 'The installer exited without a result.' }
    $line = ($plain -split '\r?\n')[0].Trim()
    if ($line.Length -gt 160) { $line = $line.Substring(0, 157) + '...' }
    return $line
}

function Invoke-VphonedHttp([string]$Method, [string]$Path, [string]$Body, [int]$TimeoutMs = 40000, [string]$Upload, [string]$Download) {
    $c = New-Object Net.Sockets.TcpClient
    $file = $null; $ms = $null; $target = $null
    try {
        $c.NoDelay = $true
        $pending = $c.BeginConnect([Net.IPAddress]::Loopback, $Port, $null, $null)
        try {
            if (-not $pending.AsyncWaitHandle.WaitOne($TimeoutMs)) { throw 'connection timed out' }
            $c.EndConnect($pending)
        } finally { $pending.AsyncWaitHandle.Close() }
        $s = $c.GetStream(); $s.ReadTimeout = $TimeoutMs; $s.WriteTimeout = $TimeoutMs
        $hello = [Text.Encoding]::ASCII.GetBytes("CONNECT 1339`n")
        $s.Write($hello, 0, $hello.Length)
        $rbuf = New-Object byte[] $(if ($Download) { 65536 } else { 8192 })
        $hbuf = $rbuf; $hlen = 0; $nlPos = -1
        while ($true) {
            $n = $s.Read($hbuf, $hlen, $hbuf.Length - $hlen)
            if ($n -le 0) { throw 'the guest did not accept the connection (vphoned not up yet?)' }
            $nlPos = [Array]::IndexOf($hbuf, [byte]10, $hlen, $n)
            $hlen += $n
            if ($nlPos -ge 0) { break }
            if ($hlen -gt 65536) { throw 'bridge reply too large' }
            if ($hlen -eq $hbuf.Length) {
                $grown = New-Object byte[] ([Math]::Min(65540, $hbuf.Length * 2))
                [Buffer]::BlockCopy($hbuf, 0, $grown, 0, $hlen)
                $hbuf = $grown
            }
        }
        if ($nlPos -gt 65536) { throw 'bridge reply too large' }
        $bridgeReply = [Text.Encoding]::ASCII.GetString($hbuf, 0, $nlPos)
        if (-not $bridgeReply.StartsWith('OK', [StringComparison]::Ordinal)) { throw "bridge said: $bridgeReply" }
        $carryLen = $hlen - ($nlPos + 1)
        if ($carryLen -gt 0) { [Buffer]::BlockCopy($hbuf, $nlPos + 1, $rbuf, 0, $carryLen) }
        $head = "$Method $Path HTTP/1.1`r`nHost: localhost`r`nConnection: close`r`n"
        $data = $null
        if ($Upload) {
            $file = [IO.File]::OpenRead($Upload)
            $head += "Content-Type: application/octet-stream`r`nContent-Length: $($file.Length)`r`n"
        } elseif ($Body) {
            $data = [Text.Encoding]::UTF8.GetBytes($Body)
            $head += "Content-Type: application/json`r`nContent-Length: $($data.Length)`r`n"
        }
        $req = [Text.Encoding]::ASCII.GetBytes($head + "`r`n")
        # Never half-close: vphoned drops a connection whose write side is shut.
        if ($file) {
            $s.Write($req, 0, $req.Length)
            $buf = New-Object byte[] ([int][Math]::Min(1048576, [Math]::Max(4096, $file.Length)))
            $sent = [long]0; $last = [Diagnostics.Stopwatch]::StartNew()
            while ($sent -lt $file.Length) {
                $n = $file.Read($buf, 0, [int][math]::Min($buf.Length, $file.Length - $sent))
                if ($n -le 0) { throw 'upload file changed while reading' }
                $s.Write($buf, 0, $n); $sent += $n
                if ($last.ElapsedMilliseconds -ge 1000) {
                    [Console]::Error.WriteLine("Uploaded $sent / $($file.Length) bytes"); $last.Restart()
                }
            }
            [Console]::Error.WriteLine("Uploaded $sent / $($file.Length) bytes")
        } elseif ($data -and $data.Length) {
            $packet = New-Object byte[] ($req.Length + $data.Length)
            [Buffer]::BlockCopy($req, 0, $packet, 0, $req.Length)
            [Buffer]::BlockCopy($data, 0, $packet, $req.Length, $data.Length)
            $s.Write($packet, 0, $packet.Length)
        } else {
            $s.Write($req, 0, $req.Length)
        }
        $hbuf = $rbuf; $hlen = $carryLen; $hdrEnd = -1; $scanFrom = 3
        while ($true) {
            if ($hlen -ge 4) {
                $idx = $scanFrom
                while ($idx -lt $hlen) {
                    $pos = [Array]::IndexOf($hbuf, [byte]10, $idx, $hlen - $idx)
                    if ($pos -lt 0) { break }
                    if ($pos -ge 3 -and $hbuf[$pos - 3] -eq 13 -and $hbuf[$pos - 2] -eq 10 -and $hbuf[$pos - 1] -eq 13) {
                        $hdrEnd = $pos + 1; break
                    }
                    $idx = $pos + 1
                }
                if ($hdrEnd -ge 0) { break }
                if ($hlen -gt 65536) { throw 'HTTP headers too large' }
                $scanFrom = [Math]::Max(3, $hlen - 3)
            }
            if ($hlen -eq $hbuf.Length) {
                $grown = New-Object byte[] ([Math]::Min(65540, $hbuf.Length * 2))
                [Buffer]::BlockCopy($hbuf, 0, $grown, 0, $hlen)
                $hbuf = $grown
            }
            $n = $s.Read($hbuf, $hlen, $hbuf.Length - $hlen)
            if ($n -le 0) { throw 'incomplete HTTP headers' }
            $hlen += $n
        }
        if ($hdrEnd -gt 65536) { throw 'HTTP headers too large' }
        $headers = [Text.Encoding]::ASCII.GetString($hbuf, 0, $hdrEnd)
        if ($headers -notmatch '^HTTP/1\.[01] (\d{3})') { throw 'invalid HTTP reply' }
        $status = [int]$Matches[1]
        $lengths = [regex]::Matches($headers, '(?im)^Content-Length:\s*(\d+)\s*\r$')
        if ($lengths.Count -ne 1) { throw 'missing or invalid Content-Length' }
        $left = [long]$lengths[0].Groups[1].Value
        $ok = $status -ge 200 -and $status -lt 300
        $extra = $hlen - $hdrEnd
        $take = [int][Math]::Min([long]$extra, $left)
        # A file asked for goes to disk as it arrives; an error's text is kept in memory as usual.
        if ($Download -and $ok) {
            $target = [IO.File]::Create($Download)
            if ($take -gt 0) { $target.Write($hbuf, $hdrEnd, $take); $left -= $take }
            while ($left -gt 0) {
                $n = $s.Read($rbuf, 0, [int][math]::Min([long]$rbuf.Length, $left))
                if ($n -le 0) { throw 'incomplete HTTP body' }
                $target.Write($rbuf, 0, $n); $left -= $n
            }
            return ''
        }
        if ($left -eq $take) {
            $text = if ($take -gt 0) { [Text.Encoding]::UTF8.GetString($hbuf, $hdrEnd, $take) } else { '' }
        } elseif ($left -le 16777216) {
            $bodyBuf = New-Object byte[] ([int]$left)
            $pos = 0
            if ($take -gt 0) { [Buffer]::BlockCopy($hbuf, $hdrEnd, $bodyBuf, 0, $take); $pos = $take; $left -= $take }
            while ($left -gt 0) {
                $n = $s.Read($bodyBuf, $pos, [int]$left)
                if ($n -le 0) { throw 'incomplete HTTP body' }
                $pos += $n; $left -= $n
            }
            $text = [Text.Encoding]::UTF8.GetString($bodyBuf, 0, $pos)
        } else {
            $ms = New-Object IO.MemoryStream
            if ($take -gt 0) { $ms.Write($hbuf, $hdrEnd, $take); $left -= $take }
            while ($left -gt 0) {
                $n = $s.Read($rbuf, 0, [int][math]::Min([long]$rbuf.Length, $left))
                if ($n -le 0) { throw 'incomplete HTTP body' }
                $ms.Write($rbuf, 0, $n); $left -= $n
            }
            $text = [Text.Encoding]::UTF8.GetString($ms.GetBuffer(), 0, [int]$ms.Length)
        }
        if (-not $ok) { throw (Format-VphonedError "HTTP ${status}: $text") }
        return $text
    } finally {
        if ($file) { $file.Dispose() }
        if ($target) { $target.Dispose() }
        if ($ms) { $ms.Dispose() }
        $c.Close()
    }
}
function Invoke-Vphoned([string]$Name, $Arguments = @{}, [int]$TimeoutMs = 40000) {
    $body = @{ method = $Name; params = $Arguments; id = 1 } | ConvertTo-Json -Depth 8 -Compress
    $r = Invoke-VphonedHttp 'POST' '/v1/rpc' $body $TimeoutMs | ConvertFrom-Json
    if ($r.PSObject.Properties['error']) { throw (Format-VphonedError "${Name}: $($r.error | ConvertTo-Json -Depth 20 -Compress)") }
    if ($r.PSObject.Properties['result']) { return $r.result }
    return $r
}
# The phone's ring/silent switch (an iPhone 16's Action button set to Silent Mode): HID telephony
# page 11, usage 45. Each press switches Silent Mode, as on the phone. iOS refuses vphoned's own
# "mute" button, which mutes the media volume instead.
function Switch-SilentMode {
    [void](Invoke-Vphoned 'input.hid' @{ page = 11; usage = 45; down = $true })
    Start-Sleep -Milliseconds 100
    [void](Invoke-Vphoned 'input.hid' @{ page = 11; usage = 45; down = $false })
}

function Install-VphoneApp([string]$Path, [string]$Launch) {
    $full = (Get-Item -LiteralPath $Path).FullName
    if ([IO.Path]::GetExtension($full) -ine '.ipa') { throw 'expected an .ipa file' }
    $guest = '/var/root/Library/Caches/' + [IO.Path]::GetFileName($full)
    $url = '/v1/files/content?path=' + [Uri]::EscapeDataString($guest)
    [void](Invoke-VphonedHttp 'PUT' $url $null 120000 $full)
    Invoke-Vphoned 'apps.install' @{ path = $guest } 600000
    if ($Launch) {
        # iOS refuses to open an app while the phone is locked, and it locks itself when idle.
        try { [void](Invoke-Vphoned 'screen.unlock' @{} 8000); Start-Sleep -Seconds 2 } catch {}
        try { Invoke-Vphoned 'apps.launch' @{ bundle_id = $Launch } }
        catch { "Installed, but could not open it: $($_.Exception.Message)" }
    }
}
function Test-VphonedReady {
    try { return ((Invoke-VphonedHttp 'GET' '/v1/health' $null 8000 | ConvertFrom-Json).status -eq 'ok') } catch { return $false }
}

function Save-VphoneScreenshot([string]$Path) {
    $r = Invoke-Vphoned 'screen.screenshot'
    [IO.File]::WriteAllBytes($Path, [Convert]::FromBase64String($r.data))
}

# OpenGL ES in a phone made before 0.5.32.
#
# iOS finds its OpenGL ES renderer through a property of the graphics driver, "IOGLESBundleName",
# which comes from the driver's entry in the kernel file. The paravirtual GPU's entry has no such
# property, so every OpenGL ES app gets no context and shows a black screen. Phones made with
# 0.5.32 or later get the property when they are made (vphone-linux's kernel patch); in the
# versions before, that patch failed without saying so.
#
# Add-VphoneGLESKey does to a kernel file what that patch does: it adds the key and its value
# "AppleMetalGLRenderer" (Apple's OpenGL ES on Metal, which is on the phone) after the IOClass
# line of the AppleParavirtGPU entry, and takes the same number of bytes out of the indentation
# of the lines that follow, so the file keeps its size and every other byte its place. It returns
# $false, and writes nothing, when the key is already there.
function Add-VphoneGLESKey([string]$Path, [string]$Out) {
    $latin = [Text.Encoding]::GetEncoding(28591)
    $o = [StringComparison]::Ordinal
    $key = '<key>IOClass</key>'; $value = '<string>AppleParavirtGPU</string>'
    $keyBytes = [Text.Encoding]::ASCII.GetBytes($key)
    $valBytes = [Text.Encoding]::ASCII.GetBytes($value)
    $valLen = $valBytes.Length; $keyLen = $keyBytes.Length
    $hits = New-Object Collections.ArrayList
    $fs = New-Object IO.FileStream($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read, 1048576, [IO.FileOptions]::SequentialScan)
    try {
        $fileLen = $fs.Length
        $chunkSize = 1048576
        $overlap = $valLen - 1
        $buf = New-Object byte[] ($chunkSize + $overlap)
        $carry = 0; $fileOffset = [long]0
        while ($true) {
            $n = $fs.Read($buf, $carry, $chunkSize)
            if ($n -le 0) { break }
            $total = $carry + $n
            $scanEnd = $total - $valLen
            $idx = 0
            while ($idx -le $scanEnd) {
                $pos = [Array]::IndexOf($buf, [byte]60, $idx, $scanEnd - $idx + 1)
                if ($pos -lt 0) { break }
                if ($buf[$pos + 8] -eq 65 -and $buf[$pos + 21] -eq 71) {
                    $same = $true
                    for ($m = 1; $m -lt $valLen; $m++) {
                        if ($buf[$pos + $m] -ne $valBytes[$m]) { $same = $false; break }
                    }
                    if ($same) {
                        $absVal = $fileOffset - $carry + $pos
                        $k = $pos
                        if ($k -ge $keyLen + 64) {
                            while ($k -gt 0 -and ($buf[$k - 1] -eq 32 -or $buf[$k - 1] -eq 9 -or $buf[$k - 1] -eq 13 -or $buf[$k - 1] -eq 10)) { $k-- }
                            if ($k -ge $keyLen) {
                                $km = $true
                                for ($m = 0; $m -lt $keyLen; $m++) { if ($buf[$k - $keyLen + $m] -ne $keyBytes[$m]) { $km = $false; break } }
                                if ($km) { [void]$hits.Add(@(($fileOffset - $carry + $k - $keyLen), $absVal)) }
                            }
                        } else {
                            # Near chunk start: inspect bytes directly before $absVal from file.
                            $savedPos = $fs.Position
                            $preStart = [Math]::Max([long]0, $absVal - 4096)
                            $preLen = [int]($absVal - $preStart)
                            $pre = New-Object byte[] $preLen
                            [void]$fs.Seek($preStart, 'Begin')
                            $gotPre = 0
                            while ($gotPre -lt $preLen) {
                                $rn = $fs.Read($pre, $gotPre, $preLen - $gotPre)
                                if ($rn -le 0) { break }
                                $gotPre += $rn
                            }
                            [void]$fs.Seek($savedPos, 'Begin')
                            $pk = $gotPre
                            while ($pk -gt 0 -and ($pre[$pk - 1] -eq 32 -or $pre[$pk - 1] -eq 9 -or $pre[$pk - 1] -eq 13 -or $pre[$pk - 1] -eq 10)) { $pk-- }
                            if ($pk -ge $keyLen) {
                                $km = $true
                                for ($m = 0; $m -lt $keyLen; $m++) { if ($pre[$pk - $keyLen + $m] -ne $keyBytes[$m]) { $km = $false; break } }
                                if ($km) { [void]$hits.Add(@(($preStart + $pk - $keyLen), $absVal)) }
                            }
                        }
                    }
                }
                $idx = $pos + 1
            }
            $fileOffset += $n
            if ($total -gt $overlap) {
                [Buffer]::BlockCopy($buf, $total - $overlap, $buf, 0, $overlap)
                $carry = $overlap
            } else {
                $carry = $total
            }
        }
        if ($hits.Count -ne 1) { throw "the kernel file has $($hits.Count) driver entries for the paravirtual GPU, not one" }
        $absKeyAt = [long]$hits[0][0]; $absValueEnd = [long]$hits[0][1] + $valLen
        $winPad = [long]65536
        $t = ''; $winStart = [long]0; $keyAt = 0; $valueEnd = 0; $open = -1; $close = -1; $end = -1
        while ($true) {
            $winStart = [Math]::Max([long]0, $absKeyAt - $winPad)
            $winEnd = [Math]::Min($fileLen, $absValueEnd + $winPad)
            $winLen = [int]($winEnd - $winStart)
            $winBytes = New-Object byte[] $winLen
            [void]$fs.Seek($winStart, 'Begin')
            $gotWin = 0
            while ($gotWin -lt $winLen) {
                $rn = $fs.Read($winBytes, $gotWin, $winLen - $gotWin)
                if ($rn -le 0) { break }
                $gotWin += $rn
            }
            $t = $latin.GetString($winBytes, 0, $gotWin)
            $keyAt = [int]($absKeyAt - $winStart); $valueEnd = [int]($absValueEnd - $winStart)
            $open = $t.LastIndexOf('<dict>', $keyAt, $o); $close = $t.IndexOf('</dict>', $valueEnd, $o)
            $end = $t.IndexOf('</plist>', $valueEnd, $o)
            if (($open -ge 0 -and $close -ge 0 -and $end -ge 0) -or ($winStart -eq 0 -and $winEnd -eq $fileLen)) { break }
            $winPad *= 4
        }
    } finally { $fs.Dispose() }
    if ($open -lt 0 -or $close -lt 0) { throw 'the paravirtual GPU entry is not inside a dictionary' }
    $entry = $t.Substring($open, $close - $open)
    if ($entry.IndexOf('<dict>', 6, $o) -ge 0) { throw 'the paravirtual GPU entry is not a plain list of keys' }
    if ($entry -notmatch '<key>IOMatchCategory</key>\s*<string>IOAcceleratorES</string>') { throw 'the paravirtual GPU entry is not the OpenGL ES accelerator' }
    if ($entry.IndexOf('<key>IOGLESBundleName</key>', $o) -ge 0) { return $false }
    $lineStart = $keyAt
    while ($lineStart -gt $open -and "`t ".IndexOf($t[$lineStart - 1]) -ge 0) { $lineStart-- }
    $lineEnd = $t.IndexOf("`n", $valueEnd, $o)
    if ($lineStart -le 0 -or $t[$lineStart - 1] -ne "`n" -or $lineEnd -lt 0 -or $t.Substring($valueEnd, $lineEnd - $valueEnd).Trim()) { throw 'the IOClass key and its value are not one line each' }
    $indent = $t.Substring($lineStart, $keyAt - $lineStart)
    $insert = $indent + "<key>IOGLESBundleName</key>`n" + $indent + "<string>AppleMetalGLRenderer</string>`n"
    # Room for the new lines: leading tabs and spaces of the lines after them, which only stand
    # between one tag's end and the next tag's start.
    $end = $t.IndexOf('</plist>', $lineEnd, $o)
    $lines = New-Object Text.StringBuilder
    $pos = $lineEnd + 1; $freed = 0
    while ($freed -lt $insert.Length) {
        $next = if ($pos -lt $end) { $t.IndexOf("`n", $pos, $o) } else { -1 }
        if ($next -lt 0 -or $t[$pos - 1] -ne "`n" -or $t[$pos - 2] -ne '>') { throw 'no room for the new key after the paravirtual GPU entry' }
        $tag = $pos
        while ($tag -lt $next -and "`t ".IndexOf($t[$tag]) -ge 0) { $tag++ }
        $take = 0
        if ($t[$tag] -eq '<') { $take = [Math]::Min($tag - $pos, $insert.Length - $freed) }
        [void]$lines.Append($t, $pos + $take, $next - $pos - $take + 1)
        $freed += $take; $pos = $next + 1
    }
    $patch = $latin.GetBytes($insert + $lines.ToString())
    if ($patch.Length -ne $pos - $lineEnd - 1) { throw 'the changed part does not have the size of the part it replaces' }
    if ([IO.Path]::GetFullPath($Path) -ine [IO.Path]::GetFullPath($Out)) {
        [IO.File]::Copy($Path, $Out, $true)
    }
    $outStream = New-Object IO.FileStream($Out, 'Open', 'Write', 'None')
    try {
        [void]$outStream.Seek($winStart + $lineEnd + 1, 'Begin')
        $outStream.Write($patch, 0, $patch.Length)
    } finally { $outStream.Dispose() }
    return $true
}
# The running phone's installed kernel file gets the key; the kernel as it was stays beside it as
# "kernelcache.before-opengles". The new file is written under another name, read back and
# compared before it takes the kernel's name. It takes effect at the phone's next start.
function Enable-VphoneGLES {
    $url = { param([string]$guest) '/v1/files/content?path=' + [Uri]::EscapeDataString($guest) }
    $work = Join-Path $env:TEMP ('vphone-opengles-' + [Guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($work)
    try {
        $active = Join-Path $work 'active'
        [void](Invoke-VphonedHttp 'GET' (& $url '/private/preboot/active') $null 60000 $null $active)
        $boot = ([IO.File]::ReadAllText($active)).Trim()
        if ($boot -notmatch '^[0-9A-Fa-f]{40,}$') { throw 'could not find the folder iOS starts from' }
        $dir = "/private/preboot/$boot/System/Library/Caches/com.apple.kernelcaches"
        $names = @((Invoke-Vphoned 'files.list' @{ path = $dir } 60000).entries | ForEach-Object { $_.name })
        if ($names -notcontains 'kernelcache') { throw 'could not find the installed kernel file' }
        $old = Join-Path $work 'kernelcache'; $new = Join-Path $work 'kernelcache.new'; $back = Join-Path $work 'kernelcache.back'
        [void](Invoke-VphonedHttp 'GET' (& $url "$dir/kernelcache") $null 300000 $null $old)
        if (-not (Add-VphoneGLESKey $old $new)) { return 'OpenGL ES is already on in this phone' }
        if ($names -contains 'kernelcache.new') { [void](Invoke-Vphoned 'files.remove' @{ path = "$dir/kernelcache.new" } 60000) }
        [void](Invoke-VphonedHttp 'PUT' (& $url "$dir/kernelcache.new") $null 300000 $new)
        [void](Invoke-VphonedHttp 'GET' (& $url "$dir/kernelcache.new") $null 300000 $null $back)
        $sha = [Security.Cryptography.SHA256]::Create()
        try {
            $sNew = [IO.File]::OpenRead($new)
            try { $a = [BitConverter]::ToString($sha.ComputeHash($sNew)) } finally { $sNew.Dispose() }
            $sBack = [IO.File]::OpenRead($back)
            try { $b = [BitConverter]::ToString($sha.ComputeHash($sBack)) } finally { $sBack.Dispose() }
        } finally { $sha.Dispose() }
        if ($a -ne $b) {
            try { [void](Invoke-Vphoned 'files.remove' @{ path = "$dir/kernelcache.new" } 60000) } catch {}
            throw 'the new kernel file did not arrive whole; nothing was changed'
        }
        # An earlier copy is the older, untouched kernel: keep it.
        if ($names -contains 'kernelcache.before-opengles') { [void](Invoke-Vphoned 'files.remove' @{ path = "$dir/kernelcache" } 60000) }
        else { [void](Invoke-Vphoned 'files.rename' @{ from = "$dir/kernelcache"; to = "$dir/kernelcache.before-opengles" } 60000) }
        try { [void](Invoke-Vphoned 'files.rename' @{ from = "$dir/kernelcache.new"; to = "$dir/kernelcache" } 60000) }
        catch {
            # Without a kernel file the phone would not start again: put the old one back.
            [void](Invoke-Vphoned 'files.copy' @{ from = "$dir/kernelcache.before-opengles"; to = "$dir/kernelcache" } 120000)
            throw
        }
        'OpenGL ES is on from the next start of this phone'
    } finally { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}

# Query, stop or continue the virtual phone through QEMU's own control port.
function Invoke-Qmp([string]$Command) {
    $c = New-Object Net.Sockets.TcpClient
    $in = $null; $out = $null
    try {
        $c.NoDelay = $true
        $c.Connect([Net.IPAddress]::Loopback, $Qmp)
        $s = $c.GetStream(); $s.ReadTimeout = 5000
        $in = New-Object IO.StreamReader($s); $out = New-Object IO.StreamWriter($s); $out.AutoFlush = $true
        [void]$in.ReadLine()
        $reply = $null
        foreach ($x in 'qmp_capabilities', $Command) {
            $out.WriteLine('{"execute":"' + $x + '"}')
            do {
                $line = $in.ReadLine()
                if ($null -eq $line) { throw 'the emulator closed the connection' }
                $r = $line | ConvertFrom-Json
            } until ($r.PSObject.Properties['return'] -or $r.PSObject.Properties['error'])
            if ($r.PSObject.Properties['error']) { throw $r.error.desc }
            $reply = $r.return
        }
        return $reply
    } finally { if ($out) { $out.Dispose() }; if ($in) { $in.Dispose() }; $c.Close() }
}

# Phone > Jailbreak > Open SSH: reach a jailbroken phone's SSH server from this PC. The phone is
# on QEMU's user network, so nothing reaches its port 22 by itself: QEMU is asked, over QMP, to
# forward a port on 127.0.0.1 to it, which lasts until the emulator stops. The bootstrap's mobile
# user has no password, so this PC's own key (%USERPROFILE%\.ssh\vphone_ed25519, made here when
# missing) goes into its authorized_keys through vphoned. Answers what ssh.exe needs.
function Enable-VphoneSsh([string]$Alias) {
    $found = Invoke-Vphoned 'bootstrap.inspect' @{} 60000
    $roots = @($found.roots | Where-Object { $_ })
    if (-not $found.installed -or -not $roots.Count) { throw 'there is no jailbreak on this phone: use Phone > Jailbreak > Install Irisin... first' }
    $ssh = Get-Command ssh.exe -ErrorAction SilentlyContinue
    $keygen = Get-Command ssh-keygen.exe -ErrorAction SilentlyContinue
    if (-not $ssh -or -not $keygen) { throw "Windows' OpenSSH client is not installed (Settings > System > Optional features > OpenSSH Client)" }

    $c = New-Object Net.Sockets.TcpClient
    $sshPort = 0; $in = $null; $out = $null
    try {
        $c.NoDelay = $true
        $c.Connect([Net.IPAddress]::Loopback, $Qmp)
        $s = $c.GetStream(); $s.ReadTimeout = 10000
        $in = New-Object IO.StreamReader($s); $out = New-Object IO.StreamWriter($s); $out.AutoFlush = $true
        [void]$in.ReadLine()
        $send = {
            param($message)
            $out.WriteLine($message)
            do {
                $line = $in.ReadLine()
                if ($null -eq $line) { throw 'the emulator closed the connection' }
                $r = $line | ConvertFrom-Json
            } until ($r.PSObject.Properties['return'] -or $r.PSObject.Properties['error'])
            if ($r.PSObject.Properties['error']) { throw $r.error.desc }
            [string]$r.return
        }
        [void](& $send '{"execute":"qmp_capabilities"}')
        $hmp = { param($command) & $send (@{ execute = 'human-monitor-command'; arguments = @{ 'command-line' = $command } } | ConvertTo-Json -Compress) }
        $net = [regex]::Match((& $hmp 'info network'), '#net\d+').Value
        if (-not $net) { throw "the emulator's network was not found" }
        $m = [regex]::Match((& $hmp 'info usernet'), 'HOST_FORWARD\]\s+\S+\s+127\.0\.0\.1\s+(\d+)\s+10\.0\.2\.15\s+22\s')
        if ($m.Success) { $sshPort = [int]$m.Groups[1].Value }
        else {
            foreach ($p in 2222..2241) {
                if (-not (& $hmp "hostfwd_add $net tcp:127.0.0.1:$p-10.0.2.15:22").Trim()) { $sshPort = $p; break }
            }
            if (-not $sshPort) { throw 'no free port from 2222 to 2241 on this PC' }
        }
    } finally { if ($out) { $out.Dispose() }; if ($in) { $in.Dispose() }; $c.Close() }

    # QEMU takes the connection either way; only the phone's own server sends an SSH banner.
    $banner = ''
    $t = New-Object Net.Sockets.TcpClient
    try {
        $t.Connect('127.0.0.1', $sshPort)
        $ts = $t.GetStream(); $ts.ReadTimeout = 8000
        $buf = New-Object byte[] 64
        $n = $ts.Read($buf, 0, $buf.Length)
        $banner = [Text.Encoding]::ASCII.GetString($buf, 0, $n)
    } catch { } finally { $t.Close() }
    if (-not $banner.StartsWith('SSH-')) { throw 'the phone has no SSH server yet: in Irisin, install OwnGoal Bootstrap for vphone (see Daily use in the docs)' }

    $dir = Join-Path $env:USERPROFILE '.ssh'
    $key = Join-Path $dir 'vphone_ed25519'
    if (-not (Test-Path -LiteralPath $key)) {
        [void](New-Item -ItemType Directory -Force -Path $dir)
        & $keygen.Source -q -t ed25519 -N '""' -C vphone -f $key
        if (-not (Test-Path -LiteralPath "$key.pub")) { throw "ssh-keygen did not make $key" }
    }
    $pub = (Get-Content -LiteralPath "$key.pub" -Raw).Trim()
    $sshDir = $roots[0] + '/var/mobile/.ssh'
    $keys = "$sshDir/authorized_keys"
    $have = ''
    try { $have = [string](Invoke-Vphoned 'files.read' @{ path = $keys }).content } catch { }
    if (-not $have.Contains($pub)) {
        try { [void](Invoke-Vphoned 'files.mkdir' @{ path = $sshDir }) } catch { }
        $text = $(if ($have.Trim()) { $have.TrimEnd("`n") + "`n" } else { '' }) + $pub + "`n"
        [void](Invoke-Vphoned 'files.write' @{ path = $keys; content = $text })
    }
    foreach ($x in @(@($sshDir, '700'), @($keys, '600'))) {
        [void](Invoke-Vphoned 'files.chown' @{ path = $x[0]; owner = '501:501' })
        [void](Invoke-Vphoned 'files.chmod' @{ path = $x[0]; mode = $x[1] })
    }
    # The phone's host key, read through vphoned rather than trusted on first sight: a new
    # bootstrap makes new host keys, and the entry is rewritten to match each time.
    $hostKey = ''
    foreach ($kind in 'ed25519', 'ecdsa', 'rsa') {
        try { $hostKey = ([string](Invoke-Vphoned 'files.read' @{ path = $roots[0] + "/etc/ssh/ssh_host_${kind}_key.pub" }).content).Trim() } catch { }
        if ($hostKey) { break }
    }
    if (-not $hostKey) { throw "the phone's SSH host key was not found" }
    $known = Join-Path $dir 'vphone_known_hosts'
    $lines = @()
    if (Test-Path -LiteralPath $known) { $lines = @(Get-Content -LiteralPath $known | Where-Object { $_ -and -not $_.StartsWith("$Alias ") }) }
    $parts = $hostKey -split '\s+'
    $lines += "$Alias $($parts[0]) $($parts[1])"
    [IO.File]::WriteAllLines($known, [string[]]$lines)
    @{ ssh = $ssh.Source; key = $key; sshPort = $sshPort; alias = $Alias; known = $known }
}

# Phone > Jailbreak > Fix tweak signatures. Packages sign their libraries with ldid, without a CMS
# blob and without the CS_ADHOC flag. With the phone's TXM patch, iOS kills an app, SpringBoard or
# a shell that loads such a library ("CODESIGNING", "Invalid Page"), so ElleKit and every tweak
# end the processes they go into. vphone-cli 2.20.0 sets CS_ADHOC on them inside the phone
# (VPhoneGuestComponents/Shared/RootHideDylibSignature.c), and phones made from 0.5.43 on have its
# parts; phones made before have 2.17.1's, which do not, so this does the same from here. Every library and bundle (MH_DYLIB, MH_BUNDLE) of the
# jailbreak, outside its apps, whose CodeDirectories lack CS_ADHOC and that has no CMS signature
# gets the flag. Only that word changes. The new file takes the old one's name under a new inode,
# as upstream does, and the base system's own libraries, which have the flag, are left alone.
# Numbers are written in decimal: Windows PowerShell reads 0xCAFEBABE as a negative Int32.
function Read-VphoneBytes([string]$Path, [long]$Offset, [int]$Count) {
    $r = Invoke-Vphoned 'files.read' @{ path = $Path; binary = $true; offset = $Offset; limit = $Count } 60000
    , [Convert]::FromBase64String([string]$r.content)
}
function Get-BigEndian32([byte[]]$B, [long]$At) {
    [long](([long]$B[$At] -shl 24) -bor ([long]$B[$At + 1] -shl 16) -bor ([long]$B[$At + 2] -shl 8) -bor [long]$B[$At + 3])
}
# The file offsets of the CodeDirectory flag words that need CS_ADHOC, with their new values.
function Get-VphoneAdhocFixes([string]$Path) {
    $fixes = @()
    $head = Read-VphoneBytes $Path 0 4096
    if ($head.Length -lt 32) { return , $fixes }
    $magic = Get-BigEndian32 $head 0
    $slices = @()
    if ($magic -eq 3405691582 -or $magic -eq 3405691583) {
        # fat_arch (20 bytes, offset at 8) or fat_arch_64 (32 bytes, 64-bit offset at 8)
        $n = Get-BigEndian32 $head 4
        for ($k = 0; $k -lt $n -and $k -lt 16; $k++) {
            if ($magic -eq 3405691582) { $slices += Get-BigEndian32 $head (8 + $k * 20 + 8) }
            else { $slices += (Get-BigEndian32 $head (8 + $k * 32 + 8)) * 4294967296 + (Get-BigEndian32 $head (8 + $k * 32 + 12)) }
        }
    } elseif ([BitConverter]::ToUInt32($head, 0) -eq 4277009103) { $slices = @([long]0) }
    else { return , $fixes }
    foreach ($s in $slices) {
        if ($s -ge 0 -and ($s + 32) -le $head.Length) {
            $h = New-Object byte[] 32; [Buffer]::BlockCopy($head, [int]$s, $h, 0, 32)
        } else { $h = Read-VphoneBytes $Path $s 32 }
        if ($h.Length -lt 32 -or [BitConverter]::ToUInt32($h, 0) -ne 4277009103) { continue }
        $type = [BitConverter]::ToUInt32($h, 12)
        if ($type -ne 6 -and $type -ne 8) { continue }  # MH_DYLIB, MH_BUNDLE; executables keep theirs
        $ncmds = [BitConverter]::ToUInt32($h, 16); $size = [BitConverter]::ToUInt32($h, 20)
        if ($size -gt 1MB) { continue }
        if ($s -ge 0 -and ($s + 32 + $size) -le $head.Length) {
            $cmds = New-Object byte[] ([int]$size); [Buffer]::BlockCopy($head, [int]($s + 32), $cmds, 0, [int]$size)
        } else { $cmds = Read-VphoneBytes $Path ($s + 32) $size }
        $p = 0; $sigOff = [long]-1; $sigLen = [long]0
        for ($c = 0; $c -lt $ncmds -and $p + 16 -le $cmds.Length; $c++) {
            $cmd = [BitConverter]::ToUInt32($cmds, $p); $len = [BitConverter]::ToUInt32($cmds, $p + 4)
            if ($len -lt 8) { break }
            if ($cmd -eq 29) { $sigOff = [long][BitConverter]::ToUInt32($cmds, $p + 8); $sigLen = [long][BitConverter]::ToUInt32($cmds, $p + 12) }  # LC_CODE_SIGNATURE
            $p += $len
        }
        if ($sigOff -lt 0 -or $sigLen -lt 12 -or $sigLen -gt 8MB) { continue }
        if ($s -ge 0 -and ($s + $sigOff + $sigLen) -le $head.Length) {
            $sig = New-Object byte[] ([int]$sigLen); [Buffer]::BlockCopy($head, [int]($s + $sigOff), $sig, 0, [int]$sigLen)
        } else { $sig = Read-VphoneBytes $Path ($s + $sigOff) $sigLen }
        if ($sig.Length -lt 12 -or (Get-BigEndian32 $sig 0) -ne 4208856256) { continue }  # embedded signature
        $count = Get-BigEndian32 $sig 8
        $cms = $false; $dirs = @()
        for ($k = 0; $k -lt $count -and 20 + $k * 8 -le $sig.Length; $k++) {
            $t = Get-BigEndian32 $sig (12 + $k * 8); $o = Get-BigEndian32 $sig (16 + $k * 8)
            if ($o + 16 -gt $sig.Length) { continue }
            if ($t -eq 65536 -and (Get-BigEndian32 $sig ($o + 4)) -gt 8) { $cms = $true }  # a CMS blob with content
            if (($t -eq 0 -or ($t -ge 4096 -and $t -lt 4101)) -and (Get-BigEndian32 $sig $o) -eq 4208856066) { $dirs += $o }  # CodeDirectory
        }
        if ($cms) { continue }
        foreach ($o in $dirs) {
            $flags = Get-BigEndian32 $sig ($o + 12)
            if (-not ($flags -band 2)) { $fixes += , @(($s + $sigOff + $o + 12), ($flags -bor 2)) }  # CS_ADHOC
        }
    }
    , $fixes
}
function Repair-VphoneTweakSignatures {
    $found = Invoke-Vphoned 'bootstrap.inspect' @{} 60000
    $roots = @($found.roots | Where-Object { $_ })
    if (-not $found.installed -or -not $roots.Count) { throw 'there is no jailbreak on this phone: use Phone > Jailbreak > Install Irisin... first' }
    $root = [string]$roots[0]
    $lists = @{}
    $entry = {
        param([string]$path)
        $slash = $path.LastIndexOf('/')
        $dir = $path.Substring(0, $slash)
        if (-not $lists.ContainsKey($dir)) {
            $map = New-Object 'Collections.Generic.Dictionary[string, object]' ([StringComparer]::Ordinal)
            try {
                foreach ($item in @((Invoke-Vphoned 'files.list' @{ path = $dir } 60000).entries)) {
                    if ($item -and $item.name -and -not $map.ContainsKey([string]$item.name)) { $map[[string]$item.name] = $item }
                }
            } catch { }
            $lists[$dir] = $map
        }
        $name = $path.Substring($slash + 1)
        $hit = $null
        if ($lists[$dir].TryGetValue($name, [ref]$hit)) { return $hit }
    }
    $paths = New-Object Collections.Generic.List[string]
    $r = Invoke-Vphoned 'files.find' @{ root = $root; pattern = '.dylib'; limit = 1000 } 120000
    if ($r.truncated) { throw 'the jailbreak has more than 1000 libraries; this does not go through so many' }
    foreach ($m in @($r.matches)) { if ([string]$m -clike '*.dylib') { $paths.Add([string]$m) } }
    # Frameworks and settings bundles keep their code in a file named like the folder.
    foreach ($d in '/Library/Frameworks', '/Library/PreferenceBundles') {
        try { $items = @((Invoke-Vphoned 'files.list' @{ path = $root + $d } 60000).entries) } catch { $items = @() }
        foreach ($e in $items) {
            if ($e.is_directory -and ($e.name -like '*.framework' -or $e.name -like '*.bundle')) {
                $paths.Add("$root$d/$($e.name)/$([IO.Path]::GetFileNameWithoutExtension($e.name))")
            }
        }
    }
    $checked = 0; $changed = 0; $failed = @()
    $work = Join-Path $env:TEMP ('vphone-tweaks-' + [Guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($work)
    try {
        foreach ($path in $paths) {
            if ($path.Substring($root.Length).StartsWith('/Applications/')) { continue }
            $e = & $entry $path
            if (-not $e -or $e.is_symlink -or $e.is_directory) { continue }
            try {
                $fixes = Get-VphoneAdhocFixes $path
                $checked++
                if (-not $fixes.Count) { continue }
                $url = '/v1/files/content?path='
                $local = Join-Path $work 'file'
                [void](Invoke-VphonedHttp 'GET' ($url + [Uri]::EscapeDataString($path)) $null 120000 $null $local)
                $patchStream = New-Object IO.FileStream($local, 'Open', 'ReadWrite', 'None')
                try {
                    $word = New-Object byte[] 4
                    foreach ($x in $fixes) {
                        $at = [long]$x[0]; $v = [long]$x[1]
                        $word[0] = [byte](($v -shr 24) -band 255); $word[1] = [byte](($v -shr 16) -band 255)
                        $word[2] = [byte](($v -shr 8) -band 255); $word[3] = [byte]($v -band 255)
                        [void]$patchStream.Seek($at, 'Begin')
                        $patchStream.Write($word, 0, 4)
                    }
                } finally { $patchStream.Dispose() }
                $new = "$path.adhoc-new"; $old = "$path.cmsless"
                [void](Invoke-VphonedHttp 'PUT' ($url + [Uri]::EscapeDataString($new)) $null 120000 $local)
                [void](Invoke-Vphoned 'files.chown' @{ path = $new; owner = '0:0' })
                [void](Invoke-Vphoned 'files.chmod' @{ path = $new; mode = $(if ($e.perm) { [string]$e.perm } else { '755' }) })
                if ((Get-VphoneAdhocFixes $new).Count) { throw 'the new file did not read back with the flag' }
                [void](Invoke-Vphoned 'files.rename' @{ from = $path; to = $old })
                [void](Invoke-Vphoned 'files.rename' @{ from = $new; to = $path })
                try { [void](Invoke-Vphoned 'files.remove' @{ path = $old }) } catch { }
                $changed++
            } catch { $failed += "$($path.Substring($root.Length)): $($_.Exception.Message)" }
        }
    } finally { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
    if ($failed.Count) { throw "$($failed.Count) of $checked libraries could not be changed; the first: $($failed[0])" }
    if ($changed) {
        # SpringBoard started before the change; a new one loads the tweaks. Apps that were open
        # close with it, as on a respring.
        try { [void](Invoke-Vphoned 'services.kickstart' @{ label = 'com.apple.SpringBoard'; kill = $true; force = $true } 30000) }
        catch { return "Tweak signatures: $changed of $checked libraries changed; reload the Home Screen to load them" }
        "Tweak signatures: $changed of $checked libraries changed; Home Screen reloaded"
    }
    else { "Tweak signatures: all $checked libraries were already fine" }
}

function Sync-VphoneClock {
    $now = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() / 1000.0
    Invoke-Vphoned 'time.clock' @{ time = $now }
}

# The fold's angle in degrees, or nothing while iOS has not set the hinge yet.
function Get-VphoneFold {
    $o = Invoke-Vphoned 'display.orientation' @{} 10000
    if ($o.PSObject.Properties['fold_angle'] -and $null -ne $o.fold_angle) { return [double]$o.fold_angle }
}
# Open a closed foldable phone, or close an open one. Closing goes through half open: straight from
# open, iOS takes the closed hinge but stays on the inner display. Returns whether it is open now.
function Switch-VphoneFold {
    $angle = Get-VphoneFold
    if ($null -ne $angle -and $angle -ge 90) {
        [void](Invoke-Vphoned 'display.posture' @{ position = 'book' })
        Start-Sleep -Milliseconds 1500
        [void](Invoke-Vphoned 'display.posture' @{ position = 'closed' })
        return $false
    }
    [void](Invoke-Vphoned 'display.posture' @{ position = 'open' })
    return $true
}

# Why the emulator ended by itself, from the end of its log; nothing after a normal shutdown.
function Get-EmulatorFailure([string]$Folder) {
    $path = Join-Path $Folder 'qemu.err.log'
    if (-not (Test-Path -LiteralPath $path)) { return }
    $lines = @(Get-Content -LiteralPath $path -Tail 120 -Encoding UTF8 |
        Where-Object { $_ -match 'fatal:|panicked at|Insufficient system resources|device creation: (stage|device)=|vphone: crash: (exception|access violation|dump saved)' } | Select-Object -Last 3 |
        ForEach-Object { if ($_.Length -gt 300) { $_.Substring(0, 300) + '...' } else { $_ } })
    if ($lines.Count) { $lines -join "`n" }
}
# Whether the phone's boot loader gave up: its log ends at iBoot's recovery prompt.
function Test-RecoveryMode([string]$Folder) {
    $path = Join-Path $Folder 'serial.log'
    if (-not [IO.File]::Exists($path)) { return $false }
    $s = New-Object IO.FileStream($path, 'Open', 'Read', 'ReadWrite, Delete')
    $sr = $null
    try {
        [void]$s.Seek(-[math]::Min($s.Length, 4096), 'End')
        $sr = New-Object IO.StreamReader($s)
        return $sr.ReadToEnd().Contains('Entering recovery mode')
    } finally { if ($sr) { $sr.Dispose() }; $s.Dispose() }
}

# What the window asks iOS every few seconds (compiled once in the background RunspacePool).
function Invoke-VphonePoll($p) {
    $a = @{ ready = $p.ready; first = $false; setup = $p.setup; unlock = $p.unlock; locked = $null; text = $null; recovery = $false; fold = $null }
    if (-not $p.ready) {
        try { $a.ready = (Invoke-VphonedHttp 'GET' '/v1/health' $null 5000 | ConvertFrom-Json).status -eq 'ok' } catch {}
        if ($a.ready) { $a.first = $true; $a.setup = 1; $a.unlock = 10 }
        elseif ($p.folder) { try { $a.recovery = Test-RecoveryMode $p.folder } catch {} }
        return $a
    }
    if ($p.first) {
        try { [void](Sync-VphoneClock) } catch {}
        # A phone made with 0.5.36 or later has its OpenGL ES key put in here, at its first start:
        # the maker leaves it out of the kernel the SSH ramdisk starts (vphone-linux create-vm.sh,
        # defer_gles) and leaves .opengles-pending. It takes effect at the next start.
        $pending = $(if ($p.folder) { Join-Path $p.folder '.opengles-pending' })
        if ($pending -and (Test-Path -LiteralPath $pending)) {
            try {
                $a.text = [string](Enable-VphoneGLES)
                Remove-Item -LiteralPath $pending -Force
            } catch { $a.text = "OpenGL ES was not turned on: $_. Use Phone > Turn on OpenGL ES..." }
        }
        # iOS kills an app that takes too long to draw its first screen. Emulated, heavy apps do, so
        # give them ten times as long. SpringBoard reads this when it next starts.
        try {
            $scale = Invoke-Vphoned 'settings.get' @{ domain = 'com.apple.springboard'; key = 'FBLaunchWatchdogScale' }
            if (-not $scale.exists) { [void](Invoke-Vphoned 'settings.set' @{ domain = 'com.apple.springboard'; key = 'FBLaunchWatchdogScale'; value = 10; type = 'float' }) }
        } catch {}
    }
    # A new phone folder has never been started (that is left to Windows), so it shows iOS's setup
    # assistant: wait for iOS to finish preparing its data, then skip the assistant once.
    if ($p.askSetup) {
        try {
            $su = Invoke-Vphoned 'setup.status' @{} 20000
            if ($su.setup_done -or -not $su.pending) { $a.setup = 0 }
            elseif ($su.data_migration_done) {
                [void](Invoke-Vphoned 'setup.skip' @{ force = $true } 60000)
                $a.setup = 0; $a.unlock = 20
                $a.text = 'First start finished'
            } else {
                $a.text = 'First start: iOS is preparing its data (20 minutes or more)'
                # iOS's own log says when a write to its disk waited for seconds. The cause can be the
                # PC's drive or the emulator itself running slowly (one report: a fast NVMe drive,
                # idle, with waits up to 17 s), so the text names the symptom, not a cause.
                try {
                    $in = New-Object IO.FileStream((Join-Path $p.folder 'serial.log'), 'Open', 'Read', 'ReadWrite')
                    $sr = $null
                    try {
                        if ($in.Length -gt 262144) { [void]$in.Seek(-262144, 'End') }
                        $sr = New-Object IO.StreamReader($in)
                        $tail = $sr.ReadToEnd()
                    } finally { if ($sr) { $sr.Dispose() }; $in.Dispose() }
                    $worst = 0
                    foreach ($m in [regex]::Matches($tail, 'tx_flush:\d+: \S+ tx xid \d+ took (\d+) us')) { $us = [long]$m.Groups[1].Value; if ($us -gt $worst) { $worst = $us } }
                    if ($worst -ge 3000000) { $a.text = ('First start: iOS is running very slowly on this PC (a disk write waited {0:N0} s). This can take hours' -f ($worst / 1000000)) }
                } catch {}
            }
        } catch {}
    }
    if ($a.unlock -gt 0) {
        $a.unlock--
        try { if (-not (Invoke-Vphoned 'screen.unlock' @{} 20000).locked) { $a.unlock = 0 } } catch {}
    } elseif ($p.askLocked -and $a.setup -ne 1) {
        try { $a.locked = [bool](Invoke-Vphoned 'notify.state' @{ name = 'com.apple.springboard.lockstate' } 10000).state } catch {}
    }
    if ($p.askFold) { try { $a.fold = Get-VphoneFold } catch {} }
    if ($p.askClock) { try { [void](Sync-VphoneClock) } catch {} }
    return $a
}

function Get-VphoneApps {
    $rows = New-Object Collections.ArrayList
    $arguments = @{}; $seen = @{}; $pagingNote = ''
    for ($page = 0; $page -lt 10; $page++) {
        $r = Invoke-Vphoned 'apps.list' $arguments 5000
        $batch = $r
        if ($null -ne $r) {
            foreach ($key in @('apps', 'applications', 'items')) {
                if ($r.PSObject.Properties[$key]) { $batch = $r.$key; break }
            }
        }
        foreach ($app in @($batch)) {
            if ($null -eq $app -or -not $app.bundle_id -or $seen.ContainsKey($app.bundle_id)) { continue }
            $seen[$app.bundle_id] = $true
            $path = [string]$app.bundle_path
            if (-not $path) { $path = [string]$app.path }
            $system = $path -cnotmatch '^/(private/)?var/containers/Bundle/Application/'
            $app | Add-Member -NotePropertyName vphone_system -NotePropertyValue $system -Force
            [void]$rows.Add($app)
        }
        $cursor = $r.next_cursor
        if (-not $cursor) {
            if ($r.truncated) { $pagingNote = 'The app list is incomplete: the daemon returned no next_cursor.' }
            break
        }
        $arguments = @{ cursor = $cursor }
        if ($page -eq 9) { $pagingNote = 'The app list is incomplete: stopped after 10 pages.' }
    }
    return @{ apps = @($rows | Sort-Object vphone_system, name, bundle_id); note = $pagingNote }
}

# $Later runs a script in the background and then a second one here (see Show-VphoneShell).
function Show-VphoneApps($Owner, $Found, $Later) {
    $rows = New-Object Collections.ArrayList
    $rows.AddRange(@($Found.apps)); $pagingNote = $Found.note
    $d = New-Object Windows.Forms.Form
    $d.Text = 'Apps'; $d.Size = New-Object Drawing.Size(520, 440); $d.StartPosition = 'CenterParent'
    $list = New-Object Windows.Forms.ListBox
    $list.Dock = 'Fill'; $list.DisplayMember = 'bundle_id'
    $detail = New-Object Windows.Forms.TextBox
    $detail.Dock = 'Bottom'; $detail.Height = 140; $detail.Multiline = $true; $detail.ReadOnly = $true; $detail.ScrollBars = 'Both'
    $buttons = New-Object Windows.Forms.FlowLayoutPanel
    $buttons.Dock = 'Bottom'; $buttons.Height = 40
    $open = New-Object Windows.Forms.Button; $open.Text = 'Open'
    $remove = New-Object Windows.Forms.Button; $remove.Text = 'Remove'
    $showSystem = New-Object Windows.Forms.CheckBox
    $showSystem.Text = 'Show system apps'; $showSystem.AutoSize = $true
    $refresh = {
        $list.BeginUpdate()
        try {
            $list.Items.Clear()
            foreach ($app in $rows) {
                if ($showSystem.Checked -or -not $app.vphone_system) { [void]$list.Items.Add($app) }
            }
        } finally { $list.EndUpdate() }
    }.GetNewClosure()
    $showSystem.Add_CheckedChanged($refresh)
    & $refresh
    $detail.Text = if ($pagingNote) { $pagingNote } else { 'User-installed apps. Select an app for details.' }
    if ($pagingNote) { $d.Text += ' (incomplete list)' }
    $list.Add_SelectedIndexChanged({
        $detail.Text = $list.SelectedItem | ConvertTo-Json -Depth 20
    }.GetNewClosure())
    $open.Add_Click({
        if (-not $list.SelectedItem) { return }
        $detail.Text = 'Opening...'; $box = $detail
        & $Later {
            param($id)
            try { [void](Invoke-Vphoned 'screen.unlock' @{} 8000) } catch {}
            Invoke-Vphoned 'apps.launch' @{ bundle_id = $id } | ConvertTo-Json -Depth 20
        } @([string]$list.SelectedItem.bundle_id) {
            param($r, $failed)
            if (-not $box.IsDisposed) { $box.Text = if ($failed) { $failed } else { [string]$r } }
        }.GetNewClosure()
    }.GetNewClosure())
    $remove.Add_Click({
        $app = $list.SelectedItem
        if (-not $app) { return }
        if ([Windows.Forms.MessageBox]::Show($d, "Remove $($app.bundle_id)?", 'Remove app', 'YesNo', 'Question') -ne 'Yes') { return }
        $detail.Text = 'Removing...'; $box = $detail; $all = $rows; $shown = $list
        & $Later {
            param($id)
            Invoke-Vphoned 'apps.uninstall' @{ bundle_id = $id; force = $true } | ConvertTo-Json -Depth 20
        } @([string]$app.bundle_id) {
            param($r, $failed)
            if ($box.IsDisposed) { return }
            if ($failed) { $box.Text = $failed; return }
            $all.Remove($app); $shown.Items.Remove($app)
            $box.Text = [string]$r
        }.GetNewClosure()
    }.GetNewClosure())
    [void]$buttons.Controls.Add($open); [void]$buttons.Controls.Add($remove)
    [void]$buttons.Controls.Add($showSystem)
    $d.Controls.Add($list); $d.Controls.Add($detail); $d.Controls.Add($buttons)
    try { [void]$d.ShowDialog($Owner) } finally { $d.Dispose() }
}
function Show-VphoneShell([switch]$Wait) {
    # One window for the phone: a menu bar on top, the iPhone picture in the middle, a status bar
    # below. The picture is QEMU's own window, with its frame taken off, owned by this one and
    # kept exactly over the middle area; the graphics library scales the picture to whatever
    # size that window has. It stays a window of its own (not a child) so that neither process
    # ever waits on the other.
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    if (-not ('VPhone.ControlNotifier' -as [type])) {
        $controlSource = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'vphone-window-control.cs'))
        $shellTypes = @'
namespace VPhone {
    public static class Win {
        [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
        [DllImport("user32.dll")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
        [DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern int SetCurrentProcessExplicitAppUserModelID(string id);
        [DllImport("user32.dll", EntryPoint = "SendMessageW")] public static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);
        [DllImport("user32.dll")] public static extern bool ReleaseCapture();
        [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
        [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
        public static bool WindowAt(IntPtr h, System.Drawing.Rectangle target) {
            RECT r;
            return GetWindowRect(h, out r) && r.L == target.Left && r.T == target.Top &&
                r.R == target.Right && r.B == target.Bottom;
        }
        [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr h);
        [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
        [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr h, int x, int y, int w, int hh, bool repaint);
        [DllImport("user32.dll")] public static extern bool ShowWindowAsync(IntPtr h, int cmd);
        [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int hh, uint flags);
        [DllImport("gdi32.dll")] public static extern IntPtr CreateRoundRectRgn(int left, int top, int right, int bottom, int ellipseWidth, int ellipseHeight);
        [DllImport("user32.dll")] public static extern int SetWindowRgn(IntPtr h, IntPtr region, bool redraw);
        [DllImport("user32.dll", EntryPoint = "GetWindowLongPtrW")] public static extern IntPtr GetWindowLongPtr(IntPtr h, int i);
        [DllImport("user32.dll", EntryPoint = "SetWindowLongPtrW")] public static extern IntPtr SetWindowLongPtr(IntPtr h, int i, IntPtr v);
        public struct RECT { public int L, T, R, B; }
    }
    public sealed class ControlNotifier : System.Windows.Forms.NativeWindow {
        readonly int message;
        public event EventHandler Notified;
        public ControlNotifier(int msg) { message = msg; }
        public void Attach(IntPtr handle) { if (Handle != IntPtr.Zero) ReleaseHandle(); if (handle != IntPtr.Zero) AssignHandle(handle); }
        public void Detach() { if (Handle != IntPtr.Zero) ReleaseHandle(); }
        protected override void WndProc(ref System.Windows.Forms.Message m) {
            if (m.Msg == message) { var h = Notified; if (h != null) h(this, EventArgs.Empty); return; }
            base.WndProc(ref m);
        }
    }
}
'@
        Add-Type -TypeDefinition ($controlSource + "`r`n" + $shellTypes) -ReferencedAssemblies System.Windows.Forms, System.Drawing
    }
    # The SDL picture and its clip region use physical pixels on every monitor.
    if ([VPhone.Win]::SetThreadDpiAwarenessContext([IntPtr](-4)) -eq [IntPtr]::Zero) {
        [void][VPhone.Win]::SetProcessDPIAware()
    }
    # Its own taskbar button and icon, not PowerShell's.
    [void][VPhone.Win]::SetCurrentProcessExplicitAppUserModelID('AtomSprout.vphone-windows')
    [Windows.Forms.Application]::EnableVisualStyles()

    # ready: iOS answers. unlock: unlock attempts left after boot. native: the picture's own size.
    $st = @{ phone = [IntPtr]::Zero; ready = (-not $Wait); unlock = 0; native = @(860, 1864); closing = $false; pid = $QemuPid; proc = $null }
    # Which phone this is, from its folder, and the size of its picture.
    $info = if ($VM) { Get-PhoneInfo $VM } else { $null }
    if ($VM -and (Test-Path -LiteralPath (Join-Path $VM 'gfx-res')) -and (Get-Content -LiteralPath (Join-Path $VM 'gfx-res') -Raw) -match '^\s*(\d+)x(\d+)') {
        $st.native = @([int]$Matches[1], [int]$Matches[2])
    }
    $st.foldable = [bool]($info -and $info.Foldable); $st.open = $false; $st.recovery = $false; $st.switch = $false
    $frameNames = @('Black', 'Red', 'Pink', 'Teal', 'Ultramarine', 'White')
    $frameDir = Join-Path $PSScriptRoot 'frames\iphone-16'
    $settingsFile = Join-Path $env:APPDATA 'vphone-windows\window.json'
    $choice = $null
    try { if (Test-Path -LiteralPath $settingsFile) { $choice = Get-Content -LiteralPath $settingsFile -Raw | ConvertFrom-Json } } catch {}
    $st.color = if ($choice -and $frameNames -contains $choice.color) { [string]$choice.color } else { 'Black' }
    $st.framed = [bool]($info -and $info.Id -eq 'iPhone17,3' -and $choice.view -ne 'classic' -and (Test-Path -LiteralPath (Join-Path $frameDir "$($st.color).png")))
    $frameImages = @{}
    $frame = $null
    if ($info -and $info.Id -eq 'iPhone17,3') { $frame = New-Object VPhone.PhoneFrame }
    $f = New-Object VPhone.ShellForm
    if ($frame) { $frame.Owner = $f }
    $f.Text = $(if ($env:REIMS_VGPU_WINDOW_TITLE) { $env:REIMS_VGPU_WINDOW_TITLE } else { 'vphone-windows' }) + $(if ($info) { ': ' + $info.Title }); $f.AutoScaleMode = 'None'; $f.StartPosition = 'Manual'
    $f.BackColor = [Drawing.Color]::Black
    $icoPath = Join-Path $PSScriptRoot 'vphone.ico'
    $icons = @()
    if (Test-Path -LiteralPath $icoPath) {
        $icons = @((New-Object Drawing.Icon($icoPath, 256, 256)), (New-Object Drawing.Icon($icoPath, 32, 32)))
        $f.Icon = $icons[1]
    }
    # The bars do not follow the display's scaling by themselves, so their fonts are set in pixels.
    $g = $f.CreateGraphics(); $k = $g.DpiX / 96.0; $g.Dispose()
    $dpiScale = $k
    $font = New-Object Drawing.Font('Segoe UI', [single](12 * $k), [Drawing.FontStyle]::Regular, [Drawing.GraphicsUnit]::Pixel)

    $menu = New-Object Windows.Forms.MenuStrip
    $bar = New-Object Windows.Forms.StatusStrip
    $bar.SizingGrip = $false; $bar.Font = $font; $menu.Font = $font
    $bar.BackColor = [Drawing.SystemColors]::Control; $bar.ForeColor = [Drawing.SystemColors]::ControlText
    $state = New-Object Windows.Forms.ToolStripStatusLabel
    $saveWindow = {
        try {
            [void](New-Item -ItemType Directory -Force -Path (Split-Path $settingsFile -Parent))
            @{
                # The view is the iPhone 16 choice; another model keeps whatever was chosen there.
                view = $(if ($frame) { if ($st.framed) { 'frame' } else { 'classic' } } elseif ($choice -and $choice.view) { [string]$choice.view } else { 'frame' })
                model = $(if ($info) { [string]$info.Id } else { '' })
                framed = [bool]$st.framed
                color = $st.color
                width = $st.normalClientSize.Width
                height = $st.normalClientSize.Height
                zoomMode = $st.zoomMode
            } | ConvertTo-Json -Compress | Set-Content -LiteralPath $settingsFile -Encoding UTF8 -ErrorAction Stop
        } catch { $state.Text = 'Could not save window choice: ' + $_.Exception.Message }
    }.GetNewClosure()

    $state.Spring = $true; $state.TextAlign = 'MiddleLeft'
    $zoom = New-Object Windows.Forms.ToolStripStatusLabel
    $st.zoomMode = if ($choice.zoomMode -eq 'actual') { 'actual' } else { 'fit' }
    $newsPadL = New-Object Windows.Forms.ToolStripStatusLabel
    $newsPadR = New-Object Windows.Forms.ToolStripStatusLabel
    $newsPadL.Spring = $true; $newsPadR.Spring = $true
    $newsPadL.Visible = $false; $newsPadR.Visible = $false
    $news = New-Object Windows.Forms.ToolStripStatusLabel
    $news.IsLink = $true; $news.Visible = $false; $news.TextAlign = 'MiddleCenter'
    $news.Add_Click({ Start-Process 'https://github.com/atomsprout/vphone-windows/releases/latest' })
    [void]$bar.Items.Add($state); [void]$bar.Items.Add($newsPadL); [void]$bar.Items.Add($news); [void]$bar.Items.Add($newsPadR); [void]$bar.Items.Add($zoom)
    $showNews = {
        $state.Spring = $false
        $newsPadL.Visible = $true; $newsPadR.Visible = $true
        $news.Visible = $true
    }.GetNewClosure()

    # New-version check: one request to GitHub's public release list when the window opens (and
    # when asked from the Help menu). It sends nothing but the request itself. The answer is
    # picked up by the timer below, so a slow network never holds up the window.
    $verFile = Join-Path $PSScriptRoot 'VERSION'
    $version = if (Test-Path -LiteralPath $verFile) { (Get-Content -LiteralPath $verFile -Raw).Trim() } else { '' }
    $st.check = $null; $st.wc = $null; $st.asked = $false
    $checkNow = {
        param([bool]$asked)
        # A check is already on its way (the one made when the window opened): a click on
        # Help > Check for updates joins it, so that its answer is shown, not dropped.
        if ($st.check) { if ($asked) { $st.asked = $true }; return }
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            $wc = New-Object Net.WebClient
            $wc.Headers['User-Agent'] = 'vphone-windows'
            $st.wc = $wc
            $st.asked = $asked
            $st.check = $wc.DownloadStringTaskAsync('https://api.github.com/repos/atomsprout/vphone-windows/releases/latest')
        } catch { if ($st.wc) { $st.wc.Dispose(); $st.wc = $null }; $st.check = $null }
    }.GetNewClosure()
    $checkDone = {
        $task = $st.check; $st.check = $null
        if ($st.wc) { $st.wc.Dispose(); $st.wc = $null }
        $latest = ''
        if ($task.Status -eq 'RanToCompletion') {
            try { $latest = ([string]($task.Result | ConvertFrom-Json).tag_name).TrimStart('v') } catch {}
        }
        $newer = $false
        try { $newer = $latest -and $version -and ([version]$latest -gt [version]$version) } catch {}
        if ($newer) { $news.Text = "Version $latest is available"; & $showNews }
        if ($st.asked) {
            $text = if ($newer) { "Version $latest is available. You have $version.`n`nOpen the download page?" }
                    elseif ($latest) { "You have the latest version ($version)." }
                    else { 'Could not reach GitHub to check.' }
            if ($newer) {
                if ([Windows.Forms.MessageBox]::Show($f, $text, 'vphone-windows', 'YesNo', 'Information') -eq 'Yes') {
                    Start-Process 'https://github.com/atomsprout/vphone-windows/releases/latest'
                }
            } else { [void][Windows.Forms.MessageBox]::Show($f, $text, 'vphone-windows', 'OK', 'Information') }
        }
    }.GetNewClosure()
    if ($version) { & $checkNow $false }
    $view = New-Object Windows.Forms.Panel
    $view.Dock = 'Fill'; $view.BackColor = [Drawing.Color]::Black
    $screenBacking = New-Object Windows.Forms.Panel
    $screenBacking.BackColor = [Drawing.Color]::Black
    $screenBacking.Size = [Drawing.Size]::Empty
    $view.Controls.Add($screenBacking)
    $st.palette = New-Object VPhone.FrameMenuRenderer([int](9 * $dpiScale))
    $header = New-Object Windows.Forms.Panel
    $header.Dock = 'Top'; $header.Height = [int](40 * $dpiScale)
    $heading = New-Object Windows.Forms.Label
    $heading.Text = 'iPhone 16'
    $heading.Font = New-Object Drawing.Font('Segoe UI', [single](14 * $dpiScale), [Drawing.FontStyle]::Regular, [Drawing.GraphicsUnit]::Pixel)
    $heading.AutoSize = $true
    $subheading = New-Object Windows.Forms.Label
    $subheading.Text = $(if ($info -and $info.Ios) { 'iOS ' + $info.Ios } else { 'iPhone 16' })
    $subheading.Font = New-Object Drawing.Font('Segoe UI', [single](11 * $dpiScale), [Drawing.FontStyle]::Regular, [Drawing.GraphicsUnit]::Pixel)
    $subheading.AutoSize = $true
    # A Label, not a Button: a Button keeps a rectangular border after it loses focus, and the
    # rounded region then leaves that border as lines on the four sides of the icon.
    $menuButton = New-Object Windows.Forms.Label
    $menuButton.Text = [char]0x2630; $menuButton.Font = New-Object Drawing.Font('Segoe UI', [single](16 * $dpiScale), [Drawing.FontStyle]::Regular, [Drawing.GraphicsUnit]::Pixel)
    $menuButton.TextAlign = 'MiddleCenter'
    $menuButton.AccessibleName = 'Menu'
    $menuButton.AccessibleRole = 'PushButton'
    $menuButton.Size = New-Object Drawing.Size([int](28 * $dpiScale), [int](28 * $dpiScale))
    $menuButton.Anchor = 'Top,Right'
    $menuButton.Cursor = [Windows.Forms.Cursors]::Hand
    $layoutHeader = {
        $menuButton.Left = $header.ClientSize.Width - $menuButton.Width - [int](8 * $dpiScale)
        $menuButton.Top = [int](($header.ClientSize.Height - $menuButton.Height) / 2)
        $heading.Left = [int](($header.ClientSize.Width - $heading.Width) / 2)
        $heading.Top = [int](($header.ClientSize.Height - $heading.Height) / 2)
        $subheading.Left = [int](14 * $dpiScale)
        $subheading.Top = [int](($header.ClientSize.Height - $subheading.Height) / 2)
        [VPhone.PhoneFrame]::Round($menuButton, [int](8 * $dpiScale))
        [VPhone.PhoneFrame]::Round($header, [int](18 * $dpiScale))
    }.GetNewClosure()
    $header.Add_Resize({ & $layoutHeader }.GetNewClosure())
    $drag = {
        param($sender, $e)
        if ($e.Button -eq [Windows.Forms.MouseButtons]::Left) {
            [void][VPhone.Win]::ReleaseCapture()
            [void][VPhone.Win]::SendMessage($f.Handle, 0xA1, [IntPtr]2, [IntPtr]::Zero)
        }
    }.GetNewClosure()
    $st.edge = 0
    $edgeAt = {
        param($screenPt)
        $g = [int][math]::Max(8, [math]::Round(10 * $dpiScale))
        return [VPhone.PhoneFrame]::EdgeAt($f.ClientRectangle, $f.PointToClient($screenPt), $g)
    }.GetNewClosure()
    $beginEdge = {
        param($sender, $e)
        if (-not $st.framed -or $e.Button -ne [Windows.Forms.MouseButtons]::Left) { return $false }
        $edge = & $edgeAt ([Windows.Forms.Control]::MousePosition)
        if ($edge -eq 0) { return $false }
        $st.edge = $edge; $st.edgeStart = $f.Bounds; $st.edgeMouse = [Windows.Forms.Control]::MousePosition
        $sender.Capture = $true
        return $true
    }.GetNewClosure()
    $moveEdge = {
        param($sender, $e)
        if ($st.edge -ne 0) {
            [VPhone.PhoneFrame]::ResizeFromDrag($f, [int]$st.edge, $st.edgeStart, $st.edgeMouse, [Windows.Forms.Control]::MousePosition)
            return
        }
        if ($st.framed) { $sender.Cursor = [VPhone.PhoneFrame]::CursorFor((& $edgeAt ([Windows.Forms.Control]::MousePosition))) }
    }.GetNewClosure()
    $endEdge = {
        param($sender, $e)
        if ($st.edge -eq 0) { return }
        $st.edge = 0; $sender.Capture = $false
        $sender.Cursor = [VPhone.PhoneFrame]::CursorFor((& $edgeAt ([Windows.Forms.Control]::MousePosition)))
    }.GetNewClosure()
    $headerDrag = {
        param($sender, $e)
        if (& $beginEdge $sender $e) { return }
        & $drag $sender $e
    }.GetNewClosure()
    foreach ($ctl in @($header, $heading, $subheading)) {
        $ctl.Add_MouseDown($headerDrag); $ctl.Add_MouseMove($moveEdge); $ctl.Add_MouseUp($endEdge)
    }
    [void]$header.Controls.Add($heading); [void]$header.Controls.Add($subheading); [void]$header.Controls.Add($menuButton)
    & $layoutHeader
    $topGap = New-Object Windows.Forms.Panel; $topGap.Dock = 'Top'; $topGap.Height = [int](8 * $dpiScale)
    $bottomGap = New-Object Windows.Forms.Panel; $bottomGap.Dock = 'Bottom'; $bottomGap.Height = [int](8 * $dpiScale)
    $footer = New-Object Windows.Forms.Panel; $footer.Dock = 'Bottom'; $footer.Height = [int](48 * $dpiScale)
    $footer.Padding = New-Object Windows.Forms.Padding([int](12 * $dpiScale), [int](6 * $dpiScale), [int](12 * $dpiScale), [int](6 * $dpiScale))
    $footer.Add_Resize({ [VPhone.PhoneFrame]::Round($footer, [int][math]::Floor($footer.Height / 2)) }.GetNewClosure())
    $footerEdge = {
        param($sender, $e)
        [void](& $beginEdge $sender $e)
    }.GetNewClosure()
    foreach ($ctl in @($footer, $bar)) {
        $ctl.Add_MouseDown($footerEdge); $ctl.Add_MouseMove($moveEdge); $ctl.Add_MouseUp($endEdge)
    }
    $f.Controls.Add($view); $f.Controls.Add($bottomGap); $f.Controls.Add($footer); $f.Controls.Add($topGap); $f.Controls.Add($header); $f.Controls.Add($bar); $f.Controls.Add($menu)
    $applyFrameTheme = {
        if (-not $st.framed) { return }
        $palette = $st.palette
        $header.BackColor = $palette.Surface; $footer.BackColor = $palette.Surface
        $heading.ForeColor = $palette.Text; $subheading.ForeColor = $palette.Text
        $menuButton.BackColor = $palette.Surface; $menuButton.ForeColor = $palette.Text
        $bar.Renderer = $palette; $bar.BackColor = $palette.Surface; $bar.ForeColor = $palette.Text
        $news.LinkColor = $palette.Link; $news.ActiveLinkColor = $palette.Link; $news.VisitedLinkColor = $palette.Link
    }.GetNewClosure()
    $menuButton.Add_MouseEnter({ $menuButton.BackColor = $st.palette.Hover; if ($st.palette.HighContrast) { $menuButton.ForeColor = [Drawing.SystemColors]::HighlightText } }.GetNewClosure())
    $menuButton.Add_MouseLeave({ $menuButton.BackColor = $st.palette.Surface; $menuButton.ForeColor = $st.palette.Text }.GetNewClosure())
    $f.Add_ThemeChanged({
        $st.palette = New-Object VPhone.FrameMenuRenderer([int](9 * $dpiScale))
        & $applyFrameTheme
    }.GetNewClosure())
    $defaultLinkColor = $news.LinkColor; $defaultActiveLinkColor = $news.ActiveLinkColor; $defaultVisitedLinkColor = $news.VisitedLinkColor
    $showFrameChrome = {
        $f.SuspendLayout()
        $f.FormBorderStyle = if ($st.framed) { 'None' } else { 'Sizable' }
        $f.BackColor = if ($st.framed) { [Drawing.Color]::Fuchsia } else { [Drawing.Color]::Black }
        $f.TransparencyKey = if ($st.framed) { [Drawing.Color]::Fuchsia } else { [Drawing.Color]::Empty }
        $view.BackColor = $f.BackColor
        $screenBacking.Visible = $st.framed
        $header.Visible = $st.framed; $topGap.Visible = $st.framed
        $footer.Visible = $st.framed; $bottomGap.Visible = $st.framed
        $menu.Visible = -not $st.framed
        if ($st.framed) { $bar.Parent = $footer; $bar.Dock = 'Fill'; & $applyFrameTheme }
        else {
            # Clear the cached framed renderer so WinForms will reapply it on return.
            $bar.Parent = $f; $bar.Dock = 'Bottom'; $bar.Renderer = $null
            $bar.BackColor = [Drawing.SystemColors]::Control; $bar.ForeColor = [Drawing.SystemColors]::ControlText
            $news.LinkColor = $defaultLinkColor; $news.ActiveLinkColor = $defaultActiveLinkColor; $news.VisitedLinkColor = $defaultVisitedLinkColor
        }
        $f.ResumeLayout($true)
    }.GetNewClosure()
    & $showFrameChrome
    $f.MainMenuStrip = $menu
    $state.Text = if ($Wait) { 'iOS is starting (about a minute)' } else { 'Ready' }

    # Anything that waits for iOS runs in the background, never on this window's thread: a phone
    # that is busy or still starting can take many seconds to answer, and the menu would be dead
    # meanwhile. $later runs $what there (its own text, so it sees only its arguments and the
    # functions below), then calls $then here with the result and, if it failed, the reason.
    $iss = [Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
    foreach ($name in 'Format-VphonedError', 'Invoke-VphonedHttp', 'Invoke-Vphoned', 'Save-VphoneScreenshot', 'Sync-VphoneClock', 'Get-VphoneApps', 'Invoke-Qmp', 'Get-VphoneFold', 'Switch-VphoneFold', 'Switch-SilentMode', 'Add-VphoneGLESKey', 'Enable-VphoneGLES', 'Enable-VphoneSsh', 'Read-VphoneBytes', 'Get-BigEndian32', 'Get-VphoneAdhocFixes', 'Repair-VphoneTweakSignatures', 'Test-RecoveryMode', 'Invoke-VphonePoll') {
        $iss.Commands.Add((New-Object Management.Automation.Runspaces.SessionStateFunctionEntry($name, (Get-Item "function:$name").Definition)))
    }
    foreach ($v in @(@('Port', $Port), @('Qmp', $Qmp), @('ErrorActionPreference', 'Stop'))) {
        $iss.Variables.Add((New-Object Management.Automation.Runspaces.SessionStateVariableEntry($v[0], $v[1], '')))
    }
    $pool = [Management.Automation.Runspaces.RunspaceFactory]::CreateRunspacePool($iss)
    $pool.CleanupInterval = [TimeSpan]::FromSeconds(30)
    [void]$pool.SetMaxRunspaces(4); $pool.Open()
    $jobs = New-Object Collections.ArrayList
    $work = New-Object Windows.Forms.Timer
    $work.Interval = 30
    $work.Add_Tick({
        foreach ($job in @($jobs)) {
            if (-not $job.wait.IsCompleted -or -not $jobs.Contains($job)) { continue }
            $jobs.Remove($job)
            $r = $null; $failed = $null
            try { $r = @($job.ps.EndInvoke($job.wait)); if ($r.Count -le 1) { $r = $r | Select-Object -First 1 } }
            catch {
                $x = $_.Exception
                while ($x.InnerException) { $x = $x.InnerException }
                $failed = $x.Message
            }
            $job.ps.Dispose()
            & $job.then $r $failed
        }
        if (-not $jobs.Count) { $work.Stop() }
    }.GetNewClosure())
    $later = {
        param($what, $with, [scriptblock]$then)
        $ps = [PowerShell]::Create(); $ps.RunspacePool = $pool
        if ($what -is [string]) { [void]$ps.AddCommand($what) } else { [void]$ps.AddScript($what.ToString()) }
        foreach ($a in @($with)) { if ($null -ne $a) { [void]$ps.AddArgument($a) } }
        [void]$jobs.Add(@{ ps = $ps; wait = $ps.BeginInvoke(); then = $then })
        $work.Start()
    }.GetNewClosure()

    # Run one action against iOS and say what happened in the status bar.
    $st.paused = $false
    $run = {
        param($what, $done, $with)
        if (-not $st.ready) { $state.Text = 'iOS is still starting'; return }
        if ($st.paused) { $state.Text = 'Paused: press Ctrl+P to continue'; return }
        $state.Text = 'Working...'; $label = $state
        & $later $what $with {
            param($r, $failed)
            if ($failed) { $label.Text = "Did not work: $failed" }
            elseif ($r -is [string]) { $label.Text = $r } elseif ($done) { $label.Text = $done }
        }.GetNewClosure()
    }.GetNewClosure()
    # Replies are ordered by the server. Keep request metadata on this thread only.
    $st.control = if ($Control -gt 0) { New-Object VPhone.WindowControl($Control) } else { $null }
    $st.requests = New-Object 'Collections.Generic.Queue[object]'
    $st.rotation = 0; $st.profile = $null; $st.editProfile = $null; $st.profiles = @(); $st.scanning = $false
    $sendControl = {
        param([string]$line, $request)
        if ($st.phone -eq [IntPtr]::Zero) { $state.Text = 'Phone picture is still starting'; return $false }
        if ($st.windowConnected -and $st.control -and $st.control.Send($line, [int]$st.connection)) { $st.requests.Enqueue($request); return $true }
        $state.Text = 'Window controls are not connected'; return $false
    }.GetNewClosure()
    $sendMap = {
        param([string]$path)
        $name = if ($path) { [IO.Path]::GetFileNameWithoutExtension($path) } else { 'Off' }
        $command = if ($path) { 'keymap ' + $path } else { 'keymap off' }
        [void](& $sendControl $command @{ kind = 'keymap'; path = $path; name = $name })
    }.GetNewClosure()
    $st.install = $null
    $installScript = $PSCommandPath; $installPort = $Port
    $startInstall = {
        param([string]$path)
        if ($st.install) { $state.Text = 'Only one install at a time'; return }
        if (-not $st.ready) { $state.Text = 'iOS is still starting'; return }
        $out = $null; $err = $null
        try {
            $full = (Get-Item -LiteralPath $path).FullName
            if ([IO.Path]::GetExtension($full) -ine '.ipa') { throw 'expected an .ipa file' }
            $out = [IO.Path]::GetTempFileName(); $err = [IO.Path]::GetTempFileName()
            $installArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$installScript`"", '-Port', "$installPort", '-Install', "`"$full`"")
            $process = Start-Process powershell -WindowStyle Hidden -ArgumentList $installArgs -RedirectStandardOutput $out -RedirectStandardError $err -PassThru
            # Windows PowerShell only reports ExitCode later if the handle was taken while the process was alive.
            [void]$process.Handle
            $st.install = @{ process = $process; output = $out; error = $err; name = [IO.Path]::GetFileNameWithoutExtension($full) }
            $state.Text = "Installing $([IO.Path]::GetFileName($full))..."
        } catch {
            $state.Text = 'Install failed: ' + (Get-InstallFailure $_.Exception.Message)
            foreach ($temp in @($out, $err)) { if ($temp) { Remove-Item -LiteralPath $temp -ErrorAction SilentlyContinue } }
        }
    }.GetNewClosure()
    $chooseInstall = {
        if ($st.install) { $state.Text = 'Only one install at a time'; return }
        $dialog = New-Object Windows.Forms.OpenFileDialog
        $dialog.Filter = 'iOS apps (*.ipa)|*.ipa'; $dialog.Title = 'Install app'
        $go = $startInstall
        try { if ($dialog.ShowDialog($f) -eq 'OK') { & $go $dialog.FileName } }
        finally { $dialog.Dispose() }
    }.GetNewClosure()
    $f.AllowDrop = $true; $view.AllowDrop = $true
    $dragEnter = {
        param($sender, $e)
        $e.Effect = 'None'
        if ($e.Data.GetDataPresent([Windows.Forms.DataFormats]::FileDrop)) {
            $paths = @($e.Data.GetData([Windows.Forms.DataFormats]::FileDrop))
            if ($paths.Count -eq 1 -and [IO.Path]::GetExtension($paths[0]) -ieq '.ipa') { $e.Effect = 'Copy' }
        }
    }
    $dragDrop = {
        param($sender, $e)
        if ($e.Data.GetDataPresent([Windows.Forms.DataFormats]::FileDrop)) {
            $paths = @($e.Data.GetData([Windows.Forms.DataFormats]::FileDrop))
            if ($paths.Count -eq 1 -and [IO.Path]::GetExtension($paths[0]) -ieq '.ipa') { & $startInstall $paths[0] }
        }
    }.GetNewClosure()
    $f.Add_DragEnter($dragEnter); $f.Add_DragDrop($dragDrop)
    $view.Add_DragEnter($dragEnter); $view.Add_DragDrop($dragDrop)
    $dropTimer = New-Object Windows.Forms.Timer
    $dropTimer.Interval = 500
    $dropTimer.Add_Tick({
        if (-not $DropFile -or -not [IO.File]::Exists($DropFile)) { return }
        try {
            $path = [IO.File]::ReadAllText($DropFile, [Text.Encoding]::UTF8)
            [IO.File]::Delete($DropFile)
        } catch { return }
        if ($path) { & $startInstall $path }
    }.GetNewClosure())
    if ($DropFile) { $dropTimer.Start() }
    $f.Add_FormClosed({ $dropTimer.Stop(); $dropTimer.Dispose() }.GetNewClosure())
    $phoneItems = @()
    $item = {
        param($parent, $text, $keys, $action, $done, $with)
        $i = New-Object Windows.Forms.ToolStripMenuItem
        $i.Text = $text; $i.Tag = @($action, $done, $with)
        if ($keys) { $i.ShortcutKeys = $keys }
        # A closure keeps only the variables of the scope it is made in, so bring $run into this one.
        $go = $run
        $i.Add_Click({ & $go $this.Tag[0] $this.Tag[1] $this.Tag[2] }.GetNewClosure())
        [void]$parent.DropDownItems.Add($i)
        return $i
    }.GetNewClosure()
    $K = [Windows.Forms.Keys]
    $mPhone = New-Object VPhone.FrameMenuCategory; $mPhone.Text = '&Phone'
    $game = New-Object Windows.Forms.ToolStripMenuItem('Game controls')
    $game.Enabled = ($Control -gt 0)
    $off = New-Object Windows.Forms.ToolStripMenuItem('Off'); $off.Checked = $true
    $off.Add_Click({ & $sendMap $null }.GetNewClosure())
    [void]$game.DropDownItems.Add($off)
    [void]$game.DropDownItems.Add((New-Object Windows.Forms.ToolStripSeparator))
    $edit = New-Object Windows.Forms.ToolStripMenuItem('Edit...'); $edit.Enabled = [bool]$VM
    $appControls = Join-Path $PSScriptRoot 'controls'
    $edit.Add_Click({
        $s = $st; $label = $state
        & $later {
            param($folder, $path, $examples)
            $dir = Join-Path $folder 'controls'; [void][IO.Directory]::CreateDirectory($dir)
            # Copy shipped examples to the phone before editing; never modify installed examples.
            if ($path -and [IO.Path]::GetDirectoryName($path) -eq $examples) {
                $target = Join-Path $dir ([IO.Path]::GetFileName($path))
                if (-not [IO.File]::Exists($target)) { [IO.File]::Copy($path, $target, $false) }
                $path = $target
            }
            if (-not $path) { $path = Join-Path $dir 'My controls.txt' }
            if (-not [IO.File]::Exists($path)) {
                [IO.File]::WriteAllText($path, "# Percent of the shown picture; x right, y down. Save, then Reload (Ctrl+G).`r`n# tap space 85 80`r`n# stick w a s d 18 75 10`r`n# stick pad:left 18 75 10`r`n# drag pad:right 60 50 25`r`n", (New-Object Text.UTF8Encoding($false)))
            }
            Start-Process notepad.exe -ArgumentList ('"' + $path + '"')
            return $path
        } @($VM, [string]$(if ($st.profile) { $st.profile } else { $st.editProfile }), $appControls) {
            param($r, $failed)
            if ($failed) { $label.Text = "Edit controls: $failed" } else { $s.editProfile = [string]$r }
        }.GetNewClosure()
    }.GetNewClosure())
    [void]$game.DropDownItems.Add($edit)
    $reload = New-Object Windows.Forms.ToolStripMenuItem('Reload'); $reload.ShortcutKeys = $K::Control -bor $K::G
    $reload.Add_Click({ & $sendMap $(if ($st.editProfile) { $st.editProfile } else { $st.profile }) }.GetNewClosure())
    [void]$game.DropDownItems.Add($reload)
    $position = New-Object Windows.Forms.ToolStripMenuItem('Show mouse position'); $position.CheckOnClick = $true
    [void]$game.DropDownItems.Add($position)
    $refreshChecks = {
        $off.Checked = -not $st.profile
        foreach ($entry in $st.profiles) { $entry.Checked = ($entry.Tag -eq $st.profile) }
    }.GetNewClosure()
    $game.Add_DropDownOpening({
        & $refreshChecks
        if ($st.scanning) { return }
        $st.scanning = $true
        $s = $st; $parent = $game; $fontForItems = $font; $go = $sendMap; $checks = $refreshChecks; $label = $state
        & $later {
            param($folder, $examples)
            $dirs = @($examples); if ($folder) { $dirs = @((Join-Path $folder 'controls')) + $dirs }
            foreach ($dir in $dirs) {
                if ([IO.Directory]::Exists($dir)) {
                    foreach ($path in [IO.Directory]::GetFiles($dir, '*.txt')) { $path }
                }
            }
        } @([string]$VM, $appControls) {
            param($r, $failed)
            $s.scanning = $false
            if ($failed) { $label.Text = "Read controls: $failed"; return }
            foreach ($entry in $s.profiles) { $parent.DropDownItems.Remove($entry); $entry.Dispose() }
            $s.profiles = @(); $index = 1
            foreach ($path in @($r)) {
                if (-not $path) { continue }
                $entry = New-Object Windows.Forms.ToolStripMenuItem([IO.Path]::GetFileNameWithoutExtension($path))
                $entry.Tag = [string]$path; $entry.Font = $fontForItems; $entry.ToolTipText = [string]$path
                # The completion callback has its own closure scope; explicitly carry the action in.
                $choose = $go
                $entry.Add_Click({ & $choose ([string]$this.Tag) }.GetNewClosure())
                $parent.DropDownItems.Insert($index, $entry); $index++; $s.profiles += $entry
            }
            & $checks
        }.GetNewClosure()
    }.GetNewClosure())
    [void]$mPhone.DropDownItems.Add($game)
    $i = New-Object Windows.Forms.ToolStripMenuItem; $i.Text = '&Install app...'; $i.ShortcutKeys = $K::Control -bor $K::I
    $i.Add_Click({ & $chooseInstall }.GetNewClosure())
    [void]$mPhone.DropDownItems.Add($i)
    $i = New-Object Windows.Forms.ToolStripMenuItem; $i.Text = '&Apps...'
    $i.Add_Click({
        if (-not $st.ready) { $state.Text = 'iOS is still starting'; return }
        if ($st.paused) { $state.Text = 'Paused: press Ctrl+P to continue'; return }
        if ($st.apps) { return }
        $st.apps = $true; $state.Text = 'Reading the app list...'
        $s = $st; $form = $f; $label = $state; $bg = $later
        & $later { Get-VphoneApps } $null {
            param($r, $failed)
            if ($failed) { $s.apps = $false; $label.Text = "Did not work: $failed"; return }
            $label.Text = 'Ready'
            try { Show-VphoneApps $form $r $bg } finally { $s.apps = $false }
        }.GetNewClosure()
    }.GetNewClosure())
    [void]$mPhone.DropDownItems.Add($i)
    [void]$mPhone.DropDownItems.Add((New-Object Windows.Forms.ToolStripSeparator))
    [void](& $item $mPhone '&Home' ($K::Control -bor $K::H) {
        $locked = (Invoke-Vphoned 'notify.state' @{ name = 'com.apple.springboard.lockstate' }).state
        if ($locked) { [void](Invoke-Vphoned 'screen.unlock') } else { [void](Invoke-Vphoned 'input.button' @{ name = 'home' }) }
    } 'Home')
    [void](& $item $mPhone '&Lock / Wake' ($K::Control -bor $K::L) {
        $off = (Invoke-Vphoned 'notify.state' @{ name = 'com.apple.springboard.hasBlankedScreen' }).state
        [void](Invoke-Vphoned 'input.button' @{ name = $(if ($off) { 'wake' } else { 'power' }) })
    } 'Lock / Wake')
    # An open foldable phone draws its wide inner display sideways on the one panel, so the window
    # turns a quarter with it. Only a change turns it: what the user turns by hand stays.
    # resize: closed, the window keeps its height and is about half as wide, like the phone itself.
    $followFold = {
        param([bool]$open)
        if ($open -eq $st.open) { return }
        $angle = if ($open) { 90 } else { 0 }
        $long = [math]::Max($st.native[0], $st.native[1]) / [double][math]::Min($st.native[0], $st.native[1])
        $resize = if ($open) { $long } else { 1 / $long }
        if (& $sendControl "rotate $angle" @{ kind = 'rotate'; angle = $angle; resize = $resize }) { $st.open = $open; $st.rotation = $angle }
    }.GetNewClosure()
    if ($st.foldable) {
        $fold = New-Object Windows.Forms.ToolStripMenuItem('F&old / Unfold'); $fold.ShortcutKeys = $K::Control -bor $K::F
        $fold.Add_Click({
            if (-not $st.ready) { $state.Text = 'iOS is still starting'; return }
            if ($st.paused) { $state.Text = 'Paused: press Ctrl+P to continue'; return }
            if ($st.folding) { return }
            $st.folding = $true; $state.Text = 'Working...'
            $s = $st; $label = $state; $follow = $followFold
            & $later { Switch-VphoneFold } $null {
                param($r, $failed)
                $s.folding = $false
                if ($failed) { $label.Text = "Did not work: $failed"; return }
                & $follow ([bool]$r); $label.Text = if ($r) { 'Unfolded' } else { 'Folded' }
            }.GetNewClosure()
        }.GetNewClosure())
        [void]$mPhone.DropDownItems.Add($fold)
    }
    # The daemon's own auto-lock call does not take here. Writing the setting and restarting profiled does.
    $autoLock = {
        param([int]$seconds)
        [void](Invoke-Vphoned 'files.plist_set' @{ path = '/var/mobile/Library/UserConfigurationProfiles/UserSettings.plist'; key = 'restrictedValue'
            value = @{ maxInactivity = @{ rangeMinimum = $seconds; value = $seconds } } })
        # iOS keeps the old value until profiled starts again, so restart it. Only on a phone that has
        # settled: done right after the setup assistant was skipped, the phone stopped answering.
        try { [void](Invoke-Vphoned 'services.kickstart' @{ label = 'com.apple.managedconfiguration.profiled'; kill = $true; force = $true } 20000) }
        catch { throw 'Auto-lock was saved and takes effect from the next start' }
    }
    $mAutoLock = New-Object Windows.Forms.ToolStripMenuItem('&Auto-lock')
    [void](& $item $mAutoLock '&Never' $null $autoLock 'Auto-lock: never' @(2147483647))
    [void](& $item $mAutoLock 'After &2 minutes' $null $autoLock 'Auto-lock: 2 minutes' @(120))
    [void](& $item $mAutoLock 'After &5 minutes' $null $autoLock 'Auto-lock: 5 minutes' @(300))
    [void]$mPhone.DropDownItems.Add($mAutoLock)
    # vphoned's service profile: "trimmed" turns off about 137 background daemons a virtual phone
    # has no use for. Weather stays, and so does the one daemon whose absence makes iOS 27 spin.
    $services = {
        param([string]$profile)
        $r = Invoke-Vphoned 'services.profile.apply' @{ profile = $profile; allow = @('com.apple.generativeexperiencesd', 'com.apple.weatherd'); force = $true } 180000
        if (@($r.failed | Where-Object { $_ }).Count) { throw "$(@($r.failed).Count) services could not be changed" }
    }
    $mServices = New-Object Windows.Forms.ToolStripMenuItem('&Background services')
    [void](& $item $mServices '&Fewer (no Siri, Wallet, Find My, App Store...)' $null $services 'Background services: fewer, from the next start' @('trimmed'))
    [void](& $item $mServices '&All' $null $services 'Background services: all, from the next start' @('none'))
    [void]$mPhone.DropDownItems.Add($mServices)
    # vphoned can put the Irisin package manager and its root folder ("roothide" layout) on the
    # phone and take them away again. Nothing is installed unless the user asks here. The removal
    # is asked for without vphoned's own restart, which the removal did not need when it was tried.
    $jailbreakInstall = {
        try { $r = Invoke-Vphoned 'bootstrap.install' @{ layout = 'roothide' } 900000 }
        catch { if ("$_" -match 'bootstrap_already_installed') { return 'Jailbreak: Irisin is already installed' }; throw }
        # Open it, so the user sees it is there without looking for its icon.
        try { [void](Invoke-Vphoned 'apps.launch' @{ bundle_id = 'wiki.qaq.irisin' } 60000) } catch { return "Jailbreak: Irisin $($r.version) installed" }
        "Jailbreak: Irisin $($r.version) installed and opened"
    }
    $jailbreakRemove = {
        $found = Invoke-Vphoned 'bootstrap.inspect' @{} 60000
        if (-not $found.installed) { return 'Jailbreak: nothing to remove' }
        [void](Invoke-Vphoned 'bootstrap.uninstall' @{ force = $true; jbroot = [string]$found.jbroot; reboot = $false } 300000)
        'Jailbreak removed'
    }
    $mJailbreak = New-Object Windows.Forms.ToolStripMenuItem('&Jailbreak')
    $jailbreakGo = $run
    $i = New-Object Windows.Forms.ToolStripMenuItem; $i.Text = '&Install Irisin...'
    $i.Add_Click({
        $answer = [Windows.Forms.MessageBox]::Show($f, "This installs the Irisin package manager and a root folder for packages on this phone (vphone-cli's bootstrap, ""roothide"" layout). Irisin opens when it is done.`n`nPackages from Irisin's sources are other people's software and can break the phone. Export the phone first if you want a way back.`n`nInstall it?", 'Jailbreak', 'YesNo', 'Warning', 'Button2')
        if ($answer -eq 'Yes') { & $jailbreakGo $jailbreakInstall 'Jailbreak installed' @() }
    }.GetNewClosure())
    [void]$mJailbreak.DropDownItems.Add($i)
    $i = New-Object Windows.Forms.ToolStripMenuItem; $i.Text = '&Remove...'
    $i.Add_Click({
        $answer = [Windows.Forms.MessageBox]::Show($f, "This removes Irisin and its root folder with every package in it.`n`nRemove them?", 'Jailbreak', 'YesNo', 'Warning', 'Button2')
        if ($answer -eq 'Yes') { & $jailbreakGo $jailbreakRemove 'Jailbreak removed' @() }
    }.GetNewClosure())
    [void]$mJailbreak.DropDownItems.Add($i)
    # Opens a window with ssh in it; see Enable-VphoneSsh. The host key is checked under a name for
    # this phone's folder, so phones that take the same port on another day do not clash.
    $sshAlias = 'vphone-' + $(if ($VM) { (Split-Path -Leaf $VM) -replace '[^A-Za-z0-9._-]', '_' } else { 'phone' })
    $sshOpen = {
        param($alias)
        $r = Enable-VphoneSsh $alias
        Start-Process -FilePath $r.ssh -ArgumentList @('-i', ('"' + $r.key + '"'), '-p', $r.sshPort, '-o', "HostKeyAlias=$($r.alias)", '-o', ('"UserKnownHostsFile=' + $r.known + '"'), '-o', 'StrictHostKeyChecking=yes', 'mobile@127.0.0.1')
        "SSH: mobile@127.0.0.1 port $($r.sshPort), with the key $($r.key)"
    }
    $i = New-Object Windows.Forms.ToolStripMenuItem; $i.Text = 'Open &SSH'
    $i.Add_Click({ & $jailbreakGo $sshOpen 'SSH opened' @($sshAlias) }.GetNewClosure())
    [void]$mJailbreak.DropDownItems.Add($i)
    # Tweaks need it after each install; see Repair-VphoneTweakSignatures. Only the jailbreak's own
    # libraries change, and only when asked here.
    $i = New-Object Windows.Forms.ToolStripMenuItem; $i.Text = 'Fix &tweak signatures'
    $i.Add_Click({ & $jailbreakGo { Repair-VphoneTweakSignatures } 'Tweak signatures checked' @() }.GetNewClosure())
    [void]$mJailbreak.DropDownItems.Add($i)
    [void]$mPhone.DropDownItems.Add($mJailbreak)
    # A phone made before 0.5.32 gives apps no OpenGL ES (see Enable-VphoneGLES). Nothing is
    # changed unless the user asks here.
    $openGLGo = $run
    $i = New-Object Windows.Forms.ToolStripMenuItem; $i.Text = 'Turn on &OpenGL ES...'
    $i.Add_Click({
        $answer = [Windows.Forms.MessageBox]::Show($f, "Apps that draw with OpenGL ES show a black screen on a phone made before 0.5.32, because iOS finds no OpenGL ES renderer for the phone's graphics driver. This adds the missing entry to the phone's kernel file. A phone made with 0.5.32 or later has it already, and then nothing is changed.`n`nThe kernel file as it was stays on the phone as ""kernelcache.before-opengles"". The change works from the phone's next start: shut it down and start it again.`n`nTurn OpenGL ES on?", 'OpenGL ES', 'YesNo', 'Question', 'Button2')
        if ($answer -eq 'Yes') { & $openGLGo { Enable-VphoneGLES } $null @() }
    }.GetNewClosure())
    [void]$mPhone.DropDownItems.Add($i)
    # A new phone has Location Services off and no position (it has no GPS). This turns them on and
    # sets the position the user types, as Settings and a simulated location would; nothing is
    # changed without asking. Weather still asks for its permission once, as on a phone.
    $setLocation = {
        param([double]$lat, [double]$lon)
        [void](Invoke-Vphoned 'location.services' @{ enabled = $true } 60000)
        # Just after Location Services are turned on, iOS can still answer that they are off.
        for ($try = 1; ; $try++) {
            try { [void](Invoke-Vphoned 'location.set' @{ latitude = $lat; longitude = $lon } 60000); break }
            catch { if ($try -ge 5) { throw }; Start-Sleep -Seconds 2 }
        }
        'Location: {0}, {1}' -f $lat.ToString([Globalization.CultureInfo]::InvariantCulture), $lon.ToString([Globalization.CultureInfo]::InvariantCulture)
    }
    $locationItem = New-Object Windows.Forms.ToolStripMenuItem; $locationItem.Text = 'Set &location...'
    $locationGo = $run
    $locationItem.Add_Click({
        Add-Type -AssemblyName Microsoft.VisualBasic
        $text = [Microsoft.VisualBasic.Interaction]::InputBox('Latitude and longitude in degrees, for example 37.3349, -122.0090. Location Services are turned on.', 'Phone location', '37.3349, -122.0090')
        if (-not $text) { return }
        $parts = @($text -split '[,;\s]+' | Where-Object { $_ })
        $inv = [Globalization.CultureInfo]::InvariantCulture
        $lat = 0.0; $lon = 0.0
        if ($parts.Count -ne 2 -or -not [double]::TryParse($parts[0], [Globalization.NumberStyles]::Float, $inv, [ref]$lat) -or
            -not [double]::TryParse($parts[1], [Globalization.NumberStyles]::Float, $inv, [ref]$lon) -or
            [double]::IsNaN($lat) -or [double]::IsNaN($lon) -or [math]::Abs($lat) -gt 90 -or [math]::Abs($lon) -gt 180) { $state.Text = 'Location not set: type two numbers, latitude then longitude'; return }
        & $locationGo $setLocation 'Location set' @($lat, $lon)
    }.GetNewClosure())
    [void]$mPhone.DropDownItems.Add($locationItem)
    # Issue 57: the phone takes this PC's position from Windows' location service, once, when the
    # item is clicked. Windows finds it itself (from Wi-Fi networks with Microsoft's location
    # service, or a GPS); the app sends nothing anywhere. It runs in the worker runspace, so the
    # phone part is written out here rather than taken from $setLocation.
    $pcLocation = {
        Add-Type -AssemblyName System.Runtime.WindowsRuntime
        [void][Windows.Devices.Geolocation.Geolocator, Windows.Devices.Geolocation, ContentType = WindowsRuntime]
        $asTask = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
            $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
        $wait = {
            param($op, [type]$type, [int]$ms)
            $t = $asTask.MakeGenericMethod($type).Invoke($null, @($op))
            if (-not $t.Wait($ms)) { throw 'Windows did not answer in time' }
            $t.Result
        }
        $access = & $wait ([Windows.Devices.Geolocation.Geolocator]::RequestAccessAsync()) ([Windows.Devices.Geolocation.GeolocationAccessStatus]) 15000
        if ("$access" -ne 'Allowed') {
            throw "Windows gives no location to desktop apps ($access): turn on Location and 'Let desktop apps access your location' in Windows Settings > Privacy & security > Location"
        }
        $g = New-Object Windows.Devices.Geolocation.Geolocator
        try {
            $p = & $wait ($g.GetGeopositionAsync([TimeSpan]::FromMinutes(5), [TimeSpan]::FromSeconds(20))) ([Windows.Devices.Geolocation.Geoposition]) 30000
        } catch {
            throw "Windows found no location ($($g.LocationStatus)); Set location... takes one typed in"
        }
        $c = $p.Coordinate
        $lat = [double]$c.Point.Position.Latitude; $lon = [double]$c.Point.Position.Longitude
        if ([double]::IsNaN($lat) -or [double]::IsNaN($lon) -or [math]::Abs($lat) -gt 90 -or [math]::Abs($lon) -gt 180) { throw 'Windows gave a location out of range' }
        [void](Invoke-Vphoned 'location.services' @{ enabled = $true } 60000)
        # Just after Location Services are turned on, iOS can still answer that they are off.
        for ($try = 1; ; $try++) {
            try { [void](Invoke-Vphoned 'location.set' @{ latitude = $lat; longitude = $lon } 60000); break }
            catch { if ($try -ge 5) { throw }; Start-Sleep -Seconds 2 }
        }
        $inv = [Globalization.CultureInfo]::InvariantCulture
        'Location from this PC: {0}, {1} (within about {2} m, from {3})' -f $lat.ToString('0.0000', $inv), $lon.ToString('0.0000', $inv), [int]$c.Accuracy, $c.PositionSource
    }
    $pcLocationGo = $run
    $i = New-Object Windows.Forms.ToolStripMenuItem; $i.Text = 'Use this P&C''s location'
    $i.Add_Click({ & $pcLocationGo $pcLocation 'Location set from this PC' @() }.GetNewClosure())
    [void]$mPhone.DropDownItems.Add($i)
    [void]$mPhone.DropDownItems.Add((New-Object Windows.Forms.ToolStripSeparator))
    $vol = { param($name) $r = Invoke-Vphoned 'input.button' @{ name = $name }; 'Volume {0:P0}' -f [double]$r.active_volume }
    [void](& $item $mPhone 'Volume &up' ($K::Control -bor $K::Up) $vol 'Volume up' @('volume-up'))
    [void](& $item $mPhone 'Volume &down' ($K::Control -bor $K::Down) $vol 'Volume down' @('volume-down'))
    [void](& $item $mPhone '&Mute' ($K::Control -bor $K::M) { Switch-SilentMode } 'Mute switched')
    [void]$mPhone.DropDownItems.Add((New-Object Windows.Forms.ToolStripSeparator))
    [void](& $item $mPhone '&Screenshot' ($K::Control -bor $K::S) {
        $dir = Join-Path ([Environment]::GetFolderPath('MyPictures')) 'vphone'
        [void](New-Item -ItemType Directory -Force $dir)
        $file = Join-Path $dir ("vphone-{0:yyyyMMdd-HHmmss}.jpg" -f (Get-Date))
        Save-VphoneScreenshot $file
        "Saved $(Split-Path $file -Leaf) (Phone > Open screenshot folder)"
    } 'Saved')
    $shots = New-Object Windows.Forms.ToolStripMenuItem; $shots.Text = 'Open screenshot &folder'
    $shots.Add_Click({
        $dir = Join-Path ([Environment]::GetFolderPath('MyPictures')) 'vphone'
        [void](New-Item -ItemType Directory -Force $dir); Start-Process explorer.exe $dir
    })
    [void]$mPhone.DropDownItems.Add($shots)
    [void]$mPhone.DropDownItems.Add((New-Object Windows.Forms.ToolStripSeparator))
    # Pausing stops the virtual phone's processors: it uses no processor time, keeps its memory, and
    # goes on from the same picture. The clock stood still meanwhile, so it is set again.
    $pause = New-Object Windows.Forms.ToolStripMenuItem; $pause.Text = '&Pause'; $pause.ShortcutKeys = $K::Control -bor $K::P
    $pause.Add_Click({
        if (-not $st.ready) { $state.Text = 'iOS is still starting'; return }
        if ($st.closing -or $st.pausing) { return }
        if ($st.install) { $state.Text = 'Wait until the app is installed before pausing'; return }
        $st.pausing = $true
        $to = -not $st.paused; $s = $st; $label = $state; $me = $pause; $bg = $later
        & $later { param($c) Invoke-Qmp $c } @($(if ($to) { 'stop' } else { 'cont' })) {
            param($r, $failed)
            $s.pausing = $false
            if ($failed) { $label.Text = "Did not work: $failed"; return }
            $s.paused = $to; $me.Checked = $to
            if ($to) { $label.Text = 'Paused: press Ctrl+P to continue' }
            else { $label.Text = 'Ready'; & $bg { [void](Sync-VphoneClock) } $null {} }
        }.GetNewClosure()
    }.GetNewClosure())
    [void]$mPhone.DropDownItems.Add($pause)
    $quit = New-Object Windows.Forms.ToolStripMenuItem; $quit.Text = 'Shut &down'
    $quit.Add_Click({ $f.Close() }.GetNewClosure())
    [void]$mPhone.DropDownItems.Add($quit)
    # Ask iOS to shut down. A paused phone has to run for that.
    $shutdown = {
        $s = $st; $label = $state
        & $later {
            param([bool]$paused)
            if ($paused) { Invoke-Qmp 'cont' }
            [void](Invoke-Vphoned 'system.shutdown' @{ force = $true })
        } @([bool]$st.paused) {
            param($r, $failed)
            if ($failed) { $label.Text = "Shut down did not work: $failed"; $s.closing = $false; $s.export = $null; $s.switch = $false }
        }.GetNewClosure()
        $st.paused = $false
    }.GetNewClosure()
    $exportPhone = New-Object Windows.Forms.ToolStripMenuItem; $exportPhone.Text = 'Export phone...'
    $exportPhone.Enabled = [bool]$VM
    $exportPhone.Add_Click({
        if ($st.closing) { return }
        if (-not $st.ready) { $state.Text = 'Wait until iOS has started before exporting.'; return }
        if ([Windows.Forms.MessageBox]::Show($f, 'The phone will be shut down first, then exported to a ZIP file.', 'Export phone', 'OKCancel', 'Information') -ne 'OK') { return }
        $save = New-Object Windows.Forms.SaveFileDialog; $save.Filter = 'Exported phone (*.zip)|*.zip'; $save.OverwritePrompt = $false
        try {
            if ($save.ShowDialog($f) -ne 'OK') { return }
            if (Test-Path -LiteralPath $save.FileName) { throw 'Choose a new ZIP file; an existing archive will not be overwritten.' }
            $st.export = $save.FileName; $st.closing = $true; $state.Text = 'Shutting down before export...'
            & $shutdown
        } catch { $state.Text = $_.Exception.Message } finally { $save.Dispose() }
    }.GetNewClosure())
    [void]$mPhone.DropDownItems.Add($exportPhone)
    # Shut this phone down, then show the list of phones. A development copy has no list.
    $switch = New-Object Windows.Forms.ToolStripMenuItem; $switch.Text = 'S&witch phone...'
    $switch.Enabled = Test-Path -LiteralPath (Join-Path $PSScriptRoot 'bin\qemu-system-aarch64.exe')
    $switch.Add_Click({
        if ($st.closing) { return }
        if ($st.install) { $state.Text = 'Wait until the app is installed'; return }
        $st.switch = $true; $f.Close()
        # Still here and not closing: the question was answered with Cancel.
        if (-not $st.closing) { $st.switch = $false }
    }.GetNewClosure())
    [void]$mPhone.DropDownItems.Add($switch)

    # Size: the window's client area is the picture plus the two bars, at the picture's shape.
    $chrome = { if ($st.framed) { $header.Height + $topGap.Height + $footer.Height + $bottomGap.Height } else { $menu.Height + $bar.Height } }.GetNewClosure()
    # Screen opening measured in OpenFrames' 1321 x 2674 PNG, before rotation.
    $frameRect = {
        switch ($st.rotation) {
            90  { @(60, 71, 2553, 1179, 2674, 1321); break }
            180 { @(71, 60, 1179, 2553, 1321, 2674); break }
            270 { @(61, 71, 2553, 1179, 2674, 1321); break }
            default { @(71, 61, 1179, 2553, 1321, 2674) }
        }
    }.GetNewClosure()
    $pictureSize = {
        if (-not $st.framed) { return $st.native }
        $rect = & $frameRect
        @(($st.native[0] * $rect[4] / [double]$rect[2]), ($st.native[1] * $rect[5] / [double]$rect[3]))
    }.GetNewClosure()
    $fitScale = {
        param($area, $size)
        [math]::Min(($area.Height - ($f.Height - $f.ClientSize.Height) - (& $chrome)) / $size[1],
            ($area.Width - ($f.Width - $f.ClientSize.Width)) / $size[0])
    }.GetNewClosure()
    $zoomReference = {
        $fit = & $fitScale ([Windows.Forms.Screen]::FromControl($f).WorkingArea) (& $pictureSize)
        if ($st.zoomMode -eq 'actual') { [math]::Min(1.0, $fit) } else { $fit }
    }.GetNewClosure()
    $updateZoom = {
        $size = & $pictureSize
        $reference = & $zoomReference
        if ($view.ClientSize.Height -gt 0 -and $reference -gt 0) {
            $scale = [math]::Min($view.ClientSize.Width / $size[0], $view.ClientSize.Height / $size[1])
            $zoom.Text = ([string][int][math]::Round(100 * $scale / $reference)) + '%'
        }
    }.GetNewClosure()
    $setScale = {
        param([double]$s)
        $area = [Windows.Forms.Screen]::FromControl($f).WorkingArea
        $wasVisible = $f.Visible
        $f.WindowState = 'Normal'
        $size = & $pictureSize
        $most = & $fitScale $area $size
        if ($s -le 0 -or $s -gt $most) { $s = $most }
        $client = New-Object Drawing.Size([int][math]::Round($size[0] * $s), ([int][math]::Round($size[1] * $s) + (& $chrome)))
        if ($st.framed -and $wasVisible) {
            # Move and grow the borderless shell together so the footer stays on screen.
            $x = [math]::Max($area.Left, [math]::Min($f.Left, $area.Right - $client.Width))
            $y = [math]::Max($area.Top, [math]::Min($f.Top, $area.Bottom - $client.Height))
            $f.SetBounds($x, $y, $client.Width, $client.Height)
            $f.Invalidate($footer.Bounds, $true)
            $f.Update()
            return
        }
        $f.ClientSize = $client
        if ($wasVisible -and -not $f.Visible) { $f.Show() }
        if ($f.Bottom -gt $area.Bottom) { $f.Top = [math]::Max($area.Top, $area.Bottom - $f.Height) }
        if ($f.Right -gt $area.Right) { $f.Left = [math]::Max($area.Left, $area.Right - $f.Width) }
        $f.Left = [math]::Max($area.Left, $f.Left); $f.Top = [math]::Max($area.Top, $f.Top)
    }.GetNewClosure()
    $mView = New-Object VPhone.FrameMenuCategory; $mView.Text = '&View'
    foreach ($z in @(@('&Actual size', 1.0, ($K::Control -bor $K::D1)), @('&75%', 0.75, ($K::Control -bor $K::D2)),
                     @('&50%', 0.5, ($K::Control -bor $K::D3)), @('&Fit to screen', 0.0, ($K::Control -bor $K::D0)))) {
        $i = New-Object Windows.Forms.ToolStripMenuItem
        $i.Text = $z[0]; $i.Tag = $z[1]; $i.ShortcutKeys = $z[2]
        $i.Add_Click({
            $fraction = [double]$this.Tag
            if ($fraction -eq 0) { $st.zoomMode = 'fit'; $fraction = 1 }
            elseif ($fraction -eq 1) { $st.zoomMode = 'actual' }
            & $setScale ($fraction * (& $zoomReference))
            & $updateZoom
        }.GetNewClosure())
        [void]$mView.DropDownItems.Add($i)
    }

    foreach ($turn in @(@('Rotate left', -90, $K::Left), @('Rotate right', 90, $K::Right))) {
        $i = New-Object Windows.Forms.ToolStripMenuItem($turn[0]); $i.Tag = $turn[1]
        $i.ShortcutKeys = $K::Control -bor $turn[2]; $i.Enabled = ($Control -gt 0)
        $i.Add_Click({
            $angle = ($st.rotation + [int]$this.Tag + 360) % 360
            if (& $sendControl "rotate $angle" @{ kind = 'rotate'; angle = $angle }) {
                $st.rotation = $angle
                # Tell iOS that the device was turned, so that it lays its screen out for the new
                # side, as when a real one is turned. A foldable phone is left alone: its open inner
                # display is already drawn sideways. An app that keeps one orientation stays as it is.
                if ($st.ready -and -not $st.paused -and -not $st.foldable) {
                    $name = @('portrait', 'landscape-left', 'upside-down', 'landscape-right')[[int]($angle / 90)]
                    & $later { param($n) try { [void](Invoke-Vphoned 'display.rotation' @{ orientation = $n } 20000) } catch {} } @($name) { param($r, $failed) }
                }
            }
        }.GetNewClosure())
        [void]$mView.DropDownItems.Add($i)
    }
    $mHelp = New-Object VPhone.FrameMenuCategory; $mHelp.Text = '&Help'
    $troubles = 'https://atomsprout.com/vphone-windows/docs/guide/troubleshooting#recovery-mode'
    foreach ($h in @(@('&Website', 'https://atomsprout.com/vphone-windows/'), @('&Discord', 'https://discord.gg/eGzEaP6TzR'),
                     @('&Telegram', 'https://t.me/atomsprout'), @('Follow on &X', 'https://x.com/everettjf'), @('The phone does not &start', $troubles), @('&Report a problem', 'https://github.com/atomsprout/vphone-windows/issues'))) {
        $i = New-Object Windows.Forms.ToolStripMenuItem
        $i.Text = $h[0]; $i.Tag = $h[1]
        $i.Add_Click({ Start-Process $this.Tag })
        [void]$mHelp.DropDownItems.Add($i)
    }
    # One ZIP with what a report needs: the phone folder's logs, the version and the PC's parts.
    # Nothing is sent; the user attaches the file. The logs are open in QEMU, so they are read shared.
    $writeLogs = {
        param([string]$zipPath, [string]$folder, [string]$ver, [string]$status)
        Add-Type -AssemblyName System.IO.Compression; Add-Type -AssemblyName System.IO.Compression.FileSystem
        $lines = New-Object Collections.Generic.List[string]
        $lines.Add('vphone-windows ' + $(if ($ver) { $ver } else { 'development copy' }))
        $lines.Add('saved ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'))
        $lines.Add('status: ' + $status)
        try {
            $os = Get-CimInstance Win32_OperatingSystem
            $lines.Add('Windows: ' + $os.Caption + ' ' + $os.Version)
            $lines.Add(('memory: {0:N1} GB, free {1:N1} GB' -f ($os.TotalVisibleMemorySize / 1MB), ($os.FreePhysicalMemory / 1MB)))
            foreach ($c in Get-CimInstance Win32_Processor) { $lines.Add('processor: ' + $c.Name.Trim() + ', ' + $c.NumberOfCores + ' cores, ' + $c.NumberOfLogicalProcessors + ' threads') }
            foreach ($g in Get-CimInstance Win32_VideoController) { $lines.Add('graphics: ' + $g.Name + ', driver ' + $g.DriverVersion) }
        } catch { $lines.Add('PC details: ' + $_.Exception.Message) }
        foreach ($n in 'REIMS_VGPU_WINDOW', 'REIMS_VGPU_TRACE') { $e = [Environment]::GetEnvironmentVariable($n); if ($e) { $lines.Add("$n is set") } }
        foreach ($n in 'VPHONE_HOST_MEMORY', 'VPHONE_CPUS', 'VPHONE_DISK_CACHE') { $e = [Environment]::GetEnvironmentVariable($n); if ($e) { $lines.Add("$n=$e") } }
        # How the emulator runs: processor time over running time says how many cores it really gets.
        try {
            foreach ($q in Get-Process qemu-system-aarch64 -ErrorAction Stop) {
                $up = ((Get-Date) - $q.StartTime).TotalSeconds
                $lines.Add(('emulator: running {0:N0} s, processor time {1:N0} s ({2:N1} cores on average), {3} threads, {4:N1} GB, affinity 0x{5:X}' -f $up, $q.TotalProcessorTime.TotalSeconds, ($q.TotalProcessorTime.TotalSeconds / [Math]::Max(1, $up)), $q.Threads.Count, ($q.WorkingSet64 / 1GB), [long]$q.ProcessorAffinity))
                $cl = (Get-CimInstance Win32_Process -Filter "ProcessId=$($q.Id)").CommandLine
                if ($cl -match '"-smp" "([^"]+)"') { $lines.Add('guest processors: ' + $Matches[1]) }
            }
        } catch { $lines.Add('emulator: not running') }
        try { $lines.Add('power: ' + $(if ([Windows.Forms.SystemInformation]::PowerStatus.PowerLineStatus -eq 'Online') { 'mains' } else { 'battery' }) + ', plan ' + ((powercfg /getactivescheme) -replace '^.*\((.*)\)\s*$', '$1')) } catch {}
        try { $d = New-Object IO.DriveInfo ([IO.Path]::GetPathRoot((Resolve-Path -LiteralPath $folder).Path)); $lines.Add(('phone drive: {0}, free {1:N0} GB' -f $d.DriveFormat, ($d.AvailableFreeSpace / 1GB))) } catch {}
        $files = New-Object Collections.Generic.List[object]
        foreach ($n in 'qemu.err.log', 'serial.log', 'qemu.out.log', 'restore-info.json', 'gfx-res') { $files.Add(@($n, (Join-Path $folder $n))) }
        # After a crash of the emulator: the log of that run, kept by the launcher, and the newest dump file.
        if (Test-Path -LiteralPath (Join-Path $folder 'qemu.err.crash.log')) { $files.Add(@('qemu.err.crash.log', (Join-Path $folder 'qemu.err.crash.log'))) }
        $dump = Get-ChildItem -LiteralPath $folder -Filter 'crash-*.dmp' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($dump) { if ($dump.Length -le 8MB) { $files.Add(@($dump.Name, $dump.FullName)) } else { $lines.Add("$($dump.Name): $($dump.Length) bytes, too large for this file; it is in the phone folder") } }
        # The graphics trace, when the user was asked to switch it on (docs/command-line.md).
        $trace = [Environment]::GetEnvironmentVariable('REIMS_VGPU_TRACE')
        if ($trace) { $files.Add(@('graphics-trace.txt', $trace)) }
        if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath -Force }
        $zip = [IO.Compression.ZipFile]::Open($zipPath, 'Create')
        try {
            $limit = 8MB
            foreach ($item in $files) {
                $n = $item[0]; $p = $item[1]
                if (-not (Test-Path -LiteralPath $p)) { $lines.Add("${n}: not there"); continue }
                try {
                    $in = New-Object IO.FileStream($p, 'Open', 'Read', 'ReadWrite')
                    try {
                        $lines.Add("${n}: $($in.Length) bytes" + $(if ($in.Length -gt $limit) { ', last 8 MB kept' } else { '' }))
                        if ($in.Length -gt $limit) { [void]$in.Seek(-$limit, 'End') }
                        $out = $zip.CreateEntry($n).Open()
                        try { $in.CopyTo($out) } finally { $out.Dispose() }
                    } finally { $in.Dispose() }
                } catch { $lines.Add("${n}: not read: " + $_.Exception.Message) }
            }
            $out = $zip.CreateEntry('info.txt').Open()
            try { $b = [Text.Encoding]::UTF8.GetBytes(($lines -join "`r`n") + "`r`n"); $out.Write($b, 0, $b.Length) } finally { $out.Dispose() }
        } finally { $zip.Dispose() }
    }
    $saveLogs = New-Object Windows.Forms.ToolStripMenuItem; $saveLogs.Text = 'Save &logs for a report...'
    $saveLogs.Enabled = [bool]$VM
    $saveLogs.Add_Click({
        $save = New-Object Windows.Forms.SaveFileDialog; $save.Filter = 'Logs (*.zip)|*.zip'
        $save.FileName = 'vphone-logs-' + (Get-Date -Format 'yyyyMMdd-HHmm') + '.zip'
        try {
            if ($save.ShowDialog($f) -ne 'OK') { return }
            & $writeLogs $save.FileName $VM $version $state.Text
            $state.Text = 'Logs saved: ' + $save.FileName
            [void][Windows.Forms.MessageBox]::Show($f, "The logs are in`n$($save.FileName)`n`nNothing was sent. Attach this file to your report. It can contain folder names from this PC and, after a crash, a file with a small part of the emulator's memory, so look through it first if that matters to you.", 'Save logs for a report', 'OK', 'Information')
        } catch { $state.Text = 'The logs could not be saved: ' + $_.Exception.Message } finally { $save.Dispose() }
    }.GetNewClosure())
    [void]$mHelp.DropDownItems.Add($saveLogs)
    [void]$mHelp.DropDownItems.Add((New-Object Windows.Forms.ToolStripSeparator))
    $upd = New-Object Windows.Forms.ToolStripMenuItem; $upd.Text = 'Check for &updates'
    $upd.Add_Click({ & $checkNow $true }.GetNewClosure())
    [void]$mHelp.DropDownItems.Add($upd)
    $about = New-Object Windows.Forms.ToolStripMenuItem; $about.Text = '&About'
    $about.Add_Click({
        $v = if ($version) { "Version $version" } else { 'Development copy' }
        [void][Windows.Forms.MessageBox]::Show($f, "vphone-windows`n$v`n`nA virtual iPhone in a window on Windows.`nAn AtomSprout project. It contains no Apple software.`n`nhttps://atomsprout.com/vphone-windows/", 'About vphone-windows', 'OK', 'Information')
    }.GetNewClosure())
    [void]$mHelp.DropDownItems.Add($about)
    foreach ($m in $mPhone, $mView, $mHelp) {
        [void]$menu.Items.Add($m); $m.DropDown.Font = $font
        foreach ($i in $m.DropDownItems) { $i.Font = $font }
    }
    # Start at a size that leaves some of the screen free.
    $area = [Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $f.ClientSize = New-Object Drawing.Size(430, 1000)
    $r = & $frameRect
    $factorX = if ($st.framed) { $r[4] / [double]$r[2] } else { 1.0 }
    $factorY = if ($st.framed) { $r[5] / [double]$r[3] } else { 1.0 }
    $start = [math]::Min(1.0, [math]::Min(($area.Height * 0.86 - ($f.Height - $f.ClientSize.Height) - (& $chrome)) / ($st.native[1] * $factorY), $area.Width * 0.86 / ($st.native[0] * $factorX)))
    # A foldable phone starts closed: as high as it will be when it is open.
    if ($st.foldable) { $start *= $st.native[0] / [double]$st.native[1] }
    $f.ClientSize = New-Object Drawing.Size([int]($st.native[0] * $start * $factorX), ([int]($st.native[1] * $start * $factorY) + (& $chrome)))
    $f.Location = New-Object Drawing.Point(($area.Left + [int](($area.Width - $f.Width) / 2)), ($area.Top + [int](($area.Height - $f.Height) / 2)))
    $savedWidth = 0; $savedHeight = 0
    # A saved size is only used for the same model in the same view; another shape would get black bars.
    $sameShape = $choice -and $info -and [string]$choice.model -eq [string]$info.Id -and
        [bool]$choice.framed -eq [bool]$st.framed
    if ($choice -and -not $choice.model -and $st.framed -and $choice.view -eq 'frame') { $sameShape = $true }
    if ($sameShape -and [int]::TryParse([string]$choice.width, [ref]$savedWidth) -and [int]::TryParse([string]$choice.height, [ref]$savedHeight) -and
        $savedWidth -ge $f.MinimumSize.Width -and $savedHeight -ge $f.MinimumSize.Height -and $savedWidth -gt 0 -and $savedHeight -gt (& $chrome)) {
        $maxWidth = $area.Width - ($f.Width - $f.ClientSize.Width)
        $maxHeight = $area.Height - ($f.Height - $f.ClientSize.Height)
        if ($savedWidth -le $maxWidth -and $savedHeight -le $maxHeight) {
            $f.ClientSize = New-Object Drawing.Size($savedWidth, $savedHeight)
        } else {
            & $setScale 0
        }
        $f.Location = New-Object Drawing.Point(($area.Left + [int](($area.Width - $f.Width) / 2)), ($area.Top + [int](($area.Height - $f.Height) / 2)))
        $st.restoredWindowSize = $true
    }
    $st.normalClientSize = $f.ClientSize
    $f.Add_ClientSizeChanged({
        if ($f.WindowState -eq 'Normal') { $st.normalClientSize = $f.ClientSize }
    }.GetNewClosure())
    $f.Add_FormClosed({ & $saveWindow }.GetNewClosure())

    $frameSync = New-Object Windows.Forms.Timer; $frameSync.Interval = 40
    # 0x4010: keep QEMU above the shell without activating it or waiting for it.
    $place = {
        if ($st.phone -ne [IntPtr]::Zero -and $f.WindowState -ne 'Minimized') {
            $bounds = $view.RectangleToScreen($view.ClientRectangle)
            if ($st.framed) {
                $r = & $frameRect
                $left = [int][math]::Round($bounds.Width * $r[0] / $r[4])
                $top = [int][math]::Round($bounds.Height * $r[1] / $r[5])
                $w = [int][math]::Round($bounds.Width * ($r[0] + $r[2]) / $r[4]) - $left
                $h = [int][math]::Round($bounds.Height * ($r[1] + $r[3]) / $r[5]) - $top
                if ($w -le 0 -or $h -le 0) { return }
                $screen = New-Object Drawing.Rectangle($left, $top, $w, $h)
                $corner = [int][math]::Max(4, [math]::Round([math]::Min($w, $h) * 0.065))
                if (-not $frameImages.ContainsKey($st.color)) { $frameImages[$st.color] = New-Object Drawing.Bitmap((Join-Path $frameDir "$($st.color).png")) }
                $frame.PaintFrame($frameImages[$st.color], $bounds, $st.rotation, $screenBacking, $screen, $corner)
                $target = New-Object Drawing.Rectangle(($bounds.X + $left), ($bounds.Y + $top), $w, $h)
                if (-not [VPhone.Win]::WindowAt($st.phone, $target)) {
                    # The backing covers the opening while SDL applies the asynchronous resize.
                    if ($st.screenTarget -ne $target) {
                        $st.screenTarget = $target
                        $st.frameSyncUntil = [DateTime]::UtcNow.AddSeconds(10)
                        [void][VPhone.Win]::SetWindowPos($st.phone, $frame.Handle, $target.X, $target.Y, $w, $h, 0x4010)
                        $frameSync.Start()
                    }
                } else {
                    $st.screenTarget = $null
                    $frameSync.Stop()
                    $clip = "$screen,$($bounds.Size),$($st.rotation),$($st.color)"
                    if ($st.regionSize -ne $clip) {
                        # The region uses SDL's new client pixels once the window reaches its target.
                        if (-not $frame.ClipScreen($st.phone, $screen)) {
                            $region = [VPhone.Win]::CreateRoundRectRgn(0, 0, $w + 1, $h + 1, (2 * $corner), (2 * $corner))
                            [void][VPhone.Win]::SetWindowRgn($st.phone, $region, $true)
                        }
                        $st.regionSize = $clip
                    }
                }
            } else {
                if ($frameSync.Enabled) { $frameSync.Stop() }
                $st.screenTarget = $null
                # 0x4014: no z-order change, no activation, and do not wait for the other process.
                [void][VPhone.Win]::SetWindowPos($st.phone, [IntPtr]::Zero, $bounds.X, $bounds.Y, $bounds.Width, $bounds.Height, 0x4014)
                if ($st.regionSize) { [void][VPhone.Win]::SetWindowRgn($st.phone, [IntPtr]::Zero, $true); $st.regionSize = $null }
            }
        }
        & $updateZoom
    }.GetNewClosure()
    # Hidden MenuStrip keeps the framed window's shortcuts. The hamburger opens a drop-down instead.
    $frameMenu = New-Object Windows.Forms.MenuStrip
    $frameMenu.Visible = $false
    $framePopup = New-Object VPhone.FramePopup
    $framePopup.ShowImageMargin = $false
    $framePopup.Font = $font
    $styleDropDown = {
        param($dropDown)
        $dropDown.Renderer = $st.palette
        $dropDown.Padding = New-Object Windows.Forms.Padding([int](5 * $dpiScale))
    }.GetNewClosure()
    $shapeDropDown = {
        param($dropDown)
        if ($st.framed -and -not $st.palette.HighContrast) { [VPhone.PhoneFrame]::Round($dropDown, $st.palette.Radius) }
        elseif ($dropDown.Region) { $region = $dropDown.Region; $dropDown.Region = $null; $region.Dispose() }
    }.GetNewClosure()
    $framePopup.Add_Opened({ & $shapeDropDown $framePopup }.GetNewClosure())
    $framePopup.Add_SizeChanged({ & $shapeDropDown $framePopup }.GetNewClosure())
    $syncFrameMenu = {
        foreach ($item in @($mPhone, $mView, $mHelp)) {
            if ($st.framed) { [void]$frameMenu.Items.Add($item) }
            else { [void]$menu.Items.Add($item) }
        }
    }.GetNewClosure()
    & $syncFrameMenu
    if ($st.framed) { $f.MainMenuStrip = $frameMenu }
    $menuButton.Add_Click({
        if (-not $st.framed) { return }
        foreach ($item in @($mPhone, $mView, $mHelp)) { [void]$framePopup.Items.Add($item) }
        & $styleDropDown $framePopup
        if ($st.order) { $st.order.MenuOpen = $true }
        try { $framePopup.Show($menuButton, 0, ($menuButton.Height + [int](4 * $dpiScale))) }
        finally { if ($st.order -and -not $framePopup.Visible) { $st.order.MenuOpen = $false } }
    }.GetNewClosure())
    $restoreFrameMenu = [Action]({
        if ($framePopup.Visible) { return }
        if ($st.framed) { & $syncFrameMenu }
        if ($st.order) { $st.order.MenuOpen = $false }
    }.GetNewClosure())
    $framePopup.Add_Closed({
        # ToolStrip is still unwinding the active submenu when Closed is raised.
        if ($f.IsHandleCreated -and -not $f.Disposing) { [void]$f.BeginInvoke($restoreFrameMenu) }
    }.GetNewClosure())

    if ($info -and $info.Id -eq 'iPhone17,3') {
        [void]$mView.DropDownItems.Add((New-Object Windows.Forms.ToolStripSeparator))
        $frameMode = New-Object Windows.Forms.ToolStripMenuItem('iPhone 16 frame')
        $classicMode = New-Object Windows.Forms.ToolStripMenuItem('Classic window')
        $colors = New-Object Windows.Forms.ToolStripMenuItem('Frame color')
        $refreshFrameMenu = {
            $frameMode.Checked = $st.framed; $classicMode.Checked = -not $st.framed
            foreach ($entry in $colors.DropDownItems) { $entry.Checked = ($entry.Tag -eq $st.color) }
        }.GetNewClosure()
        $frameMode.Add_Click({
            if ($st.framed) { return }
            $scale = $view.ClientSize.Height / [double]$st.native[1]
            $st.framed = $true; & $showFrameChrome
            if ($st.adopt) { $st.adopt.Interval = 100 }
            & $setScale $scale; & $syncFrameMenu; $f.MainMenuStrip = $frameMenu
            & $place
            if ($st.order) { $st.order.Frame = $frame.Handle; $st.order.Restack() }
            & $saveWindow; & $refreshFrameMenu
        }.GetNewClosure())
        $classicMode.Add_Click({
            if (-not $st.framed) { return }
            $r = & $frameRect; $scale = $view.ClientSize.Height * $r[3] / ([double]$r[5] * $st.native[1])
            $st.framed = $false; $frame.Hide(); $framePopup.Close(); & $showFrameChrome
            if ($st.order) { $st.order.Frame = [IntPtr]::Zero }
            if ($st.adopt) { $st.adopt.Interval = 1000 }
            & $setScale $scale; & $syncFrameMenu; $f.MainMenuStrip = $menu
            & $place; & $saveWindow; & $refreshFrameMenu
        }.GetNewClosure())
        foreach ($name in $frameNames) {
            $entry = New-Object Windows.Forms.ToolStripMenuItem($name); $entry.Tag = $name
            $entry.Add_Click({
                $st.color = [string]$this.Tag
                if ($st.framed) { & $place; if ($st.order) { $st.order.Frame = $frame.Handle; $st.order.Restack() } }
                & $saveWindow; & $refreshFrameMenu
            }.GetNewClosure())
            [void]$colors.DropDownItems.Add($entry)
        }
        [void]$mView.DropDownItems.Add($frameMode)
        [void]$mView.DropDownItems.Add($classicMode)
        [void]$mView.DropDownItems.Add($colors)
        & $refreshFrameMenu
    }
    $branches = New-Object 'Collections.Generic.Queue[Windows.Forms.ToolStripMenuItem]'
    foreach ($item in @($mPhone, $mView, $mHelp)) { $branches.Enqueue($item) }
    while ($branches.Count) {
        $item = $branches.Dequeue()
        foreach ($child in $item.DropDownItems) {
            if ($child -is [Windows.Forms.ToolStripMenuItem] -and $child.HasDropDownItems) { $branches.Enqueue($child) }
        }
        $dropDown = $item.DropDown
        $defaultPadding = $dropDown.Padding
        $item.Add_DropDownOpening({
            if ($st.framed) { & $styleDropDown $dropDown }
            else { $dropDown.RenderMode = 'ManagerRenderMode'; $dropDown.Padding = $defaultPadding }
            & $shapeDropDown $dropDown
        }.GetNewClosure())
        $item.Add_DropDownOpened({ & $shapeDropDown $dropDown }.GetNewClosure())
    }
    $f.Add_FormClosed({ $framePopup.Dispose(); $frameMenu.Dispose() }.GetNewClosure())
    $controlTimer = New-Object Windows.Forms.Timer; $controlTimer.Interval = 15
    $controlTimer.Add_Tick({
        if (-not $st.control) { return }
        $line = $null
        for ($n = 0; $n -lt 64 -and $st.control.Replies.TryDequeue([ref]$line); $n++) {
            if ($line -eq 'disconnected') { $st.requests.Clear(); $st.windowConnected = $false; $st.syncControl = $false; continue }
            if ($line -match '^connected (\d+)$') {
                $st.connection = [int]$Matches[1]; $st.windowConnected = $true; $st.syncControl = $true
                continue
            }
            if ($line -notmatch '^(shown |keymap |error )') { continue }
            $request = if ($st.requests.Count) { $st.requests.Dequeue() } else { $null }
            if ($line.StartsWith('error ')) { $state.Text = $line; continue }
            if ($line -match '^shown (\d+) (\d+)$') {
                $w = [int]$Matches[1]; $h = [int]$Matches[2]
                if ($w -gt 0 -and $h -gt 0) {
                    $scale = [math]::Min($view.ClientSize.Width / [double]$st.native[0], $view.ClientSize.Height / [double]$st.native[1])
                    if ($st.framed) {
                        # The view holds the frame too: measure the picture in the opening it had
                        # before this turn ($st.rotation is already the new angle here).
                        $o = @(1179, 2553, 1321, 2674)
                        if ($st.native[0] -gt $st.native[1]) { $o = @(2553, 1179, 2674, 1321) }
                        $scale = [math]::Min($view.ClientSize.Width * $o[0] / ($o[2] * [double]$st.native[0]),
                            $view.ClientSize.Height * $o[1] / ($o[3] * [double]$st.native[1]))
                    }
                    if ($request -and $request.resize) { $scale *= $request.resize }
                    $keepSize = $st.restoredWindowSize -and -not $st.shown -and -not ($request -and $request.resize)
                    $st.native = @($w, $h); $st.shown = $true
                    if (-not $keepSize) { & $setScale $scale }
                    & $place
                }
            } elseif ($request -and $request.kind -eq 'keymap') {
                if ($line -eq 'keymap off') { $st.profile = $null; $st.editProfile = $null; $state.Text = 'Controls: Off' }
                elseif ($line -match '^keymap on (\d+)$') {
                    $st.profile = $request.path; $st.editProfile = $request.path
                    $state.Text = "Controls: $($request.name) ($($Matches[1]) bindings)"
                }
                & $refreshChecks
            }
        }
        if ($st.syncControl -and $st.phone -ne [IntPtr]::Zero) {
            $st.syncControl = $false
            [void](& $sendControl "rotate $($st.rotation)" @{ kind = 'rotate'; angle = $st.rotation })
            if ($st.profile) { & $sendMap $st.profile }
        }
        if ($controlTimer -and $st.control.Replies.IsEmpty -and (-not $st.syncControl -or $st.phone -eq [IntPtr]::Zero)) { $controlTimer.Stop() }
    }.GetNewClosure())
    $notifier = $null
    if ($st.control) {
        $notifier = New-Object VPhone.ControlNotifier(0x8001)
        $notifier.add_Notified({ if (-not $controlTimer.Enabled) { $controlTimer.Start() } }.GetNewClosure())
        $attachNotifier = {
            $notifier.Attach($f.Handle)
            $st.control.SetNotify($f.Handle, 0x8001)
            if (-not $controlTimer.Enabled) { $controlTimer.Start() }
        }.GetNewClosure()
        $f.Add_HandleCreated($attachNotifier)
        # The window already has its handle here (CreateGraphics above made it), so attach now.
        if ($f.IsHandleCreated) { & $attachNotifier }
        $f.Add_HandleDestroyed({
            $st.control.SetNotify([IntPtr]::Zero, 0)
            $notifier.Detach()
        }.GetNewClosure())
    }
    $positionTimer = New-Object Windows.Forms.Timer; $positionTimer.Interval = 100
    $st.lastCursor = [Drawing.Point]::new([int]::MinValue, [int]::MinValue); $st.lastViewSize = [Drawing.Size]::Empty
    $positionTimer.Add_Tick({
        if ($f.WindowState -eq 'Minimized') { return }
        $cursor = [Windows.Forms.Cursor]::Position
        $sz = $view.ClientSize
        if ($cursor -eq $st.lastCursor -and $sz -eq $st.lastViewSize) { return }
        $st.lastCursor = $cursor; $st.lastViewSize = $sz
        $point = $view.PointToClient($cursor)
        # The SDL picture fits within the view; exclude any letterbox bars during resizing.
        $scale = [math]::Min($sz.Width / [double]$st.native[0], $sz.Height / [double]$st.native[1])
        $w = $st.native[0] * $scale; $h = $st.native[1] * $scale
        if ($w -le 0 -or $h -le 0) { return }
        if ($st.framed) {
            $r = & $frameRect
            $x = $point.X - $view.ClientSize.Width * $r[0] / $r[4]
            $y = $point.Y - $view.ClientSize.Height * $r[1] / $r[5]
            $w = $view.ClientSize.Width * $r[2] / $r[4]
            $h = $view.ClientSize.Height * $r[3] / $r[5]
        } else {
            $x = $point.X - ($view.ClientSize.Width - $w) / 2; $y = $point.Y - ($view.ClientSize.Height - $h) / 2
        }
        if ($x -ge 0 -and $x -lt $w -and $y -ge 0 -and $y -lt $h) {
            $state.Text = [string]::Format([Globalization.CultureInfo]::InvariantCulture, 'x {0:F1}  y {1:F1}', (100 * $x / $w), (100 * $y / $h))
        }
    }.GetNewClosure())
    $position.Add_CheckedChanged({
        if ($position.Checked) {
            $st.positionText = $state.Text
            $st.lastCursor = [Drawing.Point]::new([int]::MinValue, [int]::MinValue)
            $positionTimer.Start()
        } else { $positionTimer.Stop(); if ($state.Text -match '^x \d') { $state.Text = $st.positionText } }
    }.GetNewClosure())
    $launcher = Join-Path $PSScriptRoot 'vphone.ps1'
    $f.Add_FormClosed({
        $controlTimer.Stop(); $controlTimer.Dispose(); $positionTimer.Stop(); $positionTimer.Dispose()
        if ($frame) { $frame.Dispose() }
        foreach ($picture in $frameImages.Values) { $picture.Dispose() }
        $work.Stop(); $work.Dispose()
        if ($notifier) { $notifier.Detach() }
        if ($st.control) { $st.control.Dispose() }
        if ($st.wc) { $st.wc.Dispose(); $st.wc = $null }
        if ($st.proc) { $st.proc.Dispose(); $st.proc = $null }
        if ($st.switch) {
            # Not before the emulator is gone: the launcher refuses to start a second one.
            $old = if ($st.pid) { Get-Process -Id $st.pid -ErrorAction SilentlyContinue }
            if ($old) { try { [void]$old.WaitForExit(15000) } finally { $old.Dispose() } }
            Start-Process powershell -WindowStyle Hidden -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$launcher`"", '-Gui', '-ChooseVM')
        }
    }.GetNewClosure())
    $view.Add_Resize($place)
    $f.Add_Resize($place)
    $f.Add_Move($place)
    $frameSync.Add_Tick({
        if (-not $st.framed -or -not $st.screenTarget -or $st.phone -eq [IntPtr]::Zero -or
            $f.WindowState -eq 'Minimized' -or [DateTime]::UtcNow -ge $st.frameSyncUntil) { $frameSync.Stop(); return }
        if ([VPhone.Win]::WindowAt($st.phone, $st.screenTarget)) { & $place }
    }.GetNewClosure())
    if ($frame) { $frame.add_EdgeResize($place) }
    $f.Add_FormClosed({ $frameSync.Stop(); $frameSync.Dispose() }.GetNewClosure())
    # After a drag, bring the width back to the picture's shape so there are no black bars.
    $f.Add_ResizeEnd({
        if ($f.WindowState -ne 'Normal' -or $view.ClientSize.Height -le 0) { return }
        $factor = if ($st.framed) { $r = & $frameRect; $r[3] / [double]$r[5] } else { 1.0 }
        & $setScale ($view.ClientSize.Height * $factor / [double]$st.native[1])
    }.GetNewClosure())

    # Closing the window turns the phone off properly, then the window goes when QEMU has gone.
    $f.Add_FormClosing({
        param($sender, $e)
        $q = if ($st.pid) { Get-Process -Id $st.pid -ErrorAction SilentlyContinue } else { $null }
        if (-not $q -or [string]$st.closing -eq 'now') { return }
        $e.Cancel = $true
        if ($st.closing) {
            # iOS may hang while shutting down; a second X offers to stop it instead of doing nothing.
            if ([Windows.Forms.MessageBox]::Show($f, 'iOS is still shutting down. Stop it now?', 'vphone-windows', 'OKCancel', 'Warning') -ne 'OK') { return }
            $st.closing = 'now'; Stop-Process -Id $st.pid -Force -ErrorAction SilentlyContinue; $f.Close(); return
        }
        if ($st.ready) {
            if ([Windows.Forms.MessageBox]::Show($f, 'Shut iOS down and close?', 'vphone-windows', 'OKCancel', 'Question') -ne 'OK') { return }
            $st.closing = $true; $state.Text = 'iOS is shutting down'
            & $shutdown
        } else {
            if ([Windows.Forms.MessageBox]::Show($f, 'iOS has not finished starting. Stop it now?', 'vphone-windows', 'OKCancel', 'Warning') -ne 'OK') { return }
            $st.closing = 'now'; Stop-Process -Id $st.pid -Force -ErrorAction SilentlyContinue; $f.Close()
        }
    }.GetNewClosure())

    $answered = {
        param($a, $failed)
        $st.asking = $false
        if ($failed -or -not $a) { return }
        if ($a.first) { $state.Text = 'Ready'; $st.setupTick = 0 }
        # iOS keeps the side the device was last turned to; the window starts upright. Bring iOS to
        # the window's side once it answers. A foldable phone is left alone, as in the Rotate items.
        if ($a.first -and -not $st.foldable) {
            $name = @('portrait', 'landscape-left', 'upside-down', 'landscape-right')[[int]($st.rotation / 90)]
            & $later { param($n) try { [void](Invoke-Vphoned 'display.rotation' @{ orientation = $n } 20000) } catch {} } @($name) { param($r, $failed) }
        }
        $st.first = $a.first; $st.ready = $a.ready; $st.setup = $a.setup; $st.unlock = $a.unlock
        # Say how long the first start has been going, against the 12 and 14 minutes the whole of it
        # took on the test machine (2026-12-10, two phones). Short: the bar is as wide as the phone.
        if ($a.text -and $a.text.StartsWith('First start: iOS is preparing its data')) {
            $since = $null
            try {
                if ($st.proc) { $since = $st.proc.StartTime }
                elseif ($st.pid) { $since = (Get-Process -Id $st.pid -ErrorAction Stop).StartTime }
            } catch {}
            if ($since) { $a.text = 'First start: iOS is preparing its data ({0} of about 13 min)' -f [int][Math]::Floor(([datetime]::Now - $since).TotalMinutes) }
        }
        if ($a.text) { $state.Text = $a.text }
        if ($a.recovery -and -not $st.recovery) {
            $st.recovery = $true; $state.Text = 'Stopped in recovery mode: this phone cannot start iOS'
            if ([Windows.Forms.MessageBox]::Show($f, "This phone stopped in recovery mode: its boot loader did not find an iOS it can start. Waiting does not help.`n`nOpen the page that says what to do?", 'vphone-windows', 'YesNo', 'Warning') -eq 'Yes') { Start-Process $troubles }
        }
        if ($null -ne $a.fold -and -not $st.folding) { & $followFold ($a.fold -ge 90) }
        # iOS locks itself after a minute unless Auto-lock says otherwise, and a dark screen ignores
        # touches. Say how to get it back, so it is not taken for a crash.
        $hint = 'Locked: press Ctrl+H to unlock'
        if ($a.locked) { if (-not $st.locked -and -not $st.paused) { $st.locked = $true; $state.Text = $hint } }
        elseif ($null -ne $a.locked) { $st.locked = $false; if ($state.Text -eq $hint) { $state.Text = 'Ready' } }
    }.GetNewClosure()
    $t = New-Object Windows.Forms.Timer
    $t.Interval = 3000; $script:ticks = 0
    $t.Add_Tick({
        $gone = $false
        if ($st.pid) {
            if (-not $st.proc) { $st.proc = Get-Process -Id $st.pid -ErrorAction SilentlyContinue }
            if (-not $st.proc -or $st.proc.HasExited) { $gone = $true }
        }
        if ($gone) {
            $asked = $st.closing
            $st.closing = 'now'
            $why = $null
            if (-not $asked -and $VM) { try { $why = Get-EmulatorFailure $VM } catch {} }
            if ($why) {
                $t.Stop()
                $state.Text = 'The emulator stopped'
                if ([Windows.Forms.MessageBox]::Show($f, "The emulator stopped because of an error:`n`n$why`n`nThe whole log is qemu.err.log in $VM. Please send it with a report.$(if ($why -match 'dump saved') { ' A crash file (crash-....dmp) was saved beside it; Help > Save logs for a report... puts both into one ZIP, also after the next start.' })`n`nOpen the page that says what to do?", 'vphone-windows', 'YesNo', 'Error') -eq 'Yes') {
                    Start-Process 'https://atomsprout.com/vphone-windows/docs/guide/troubleshooting#the-emulator-stopped-because-of-an-error'
                }
            }
            if ($st.export) {
                $file = $st.export; $st.export = $null
                $t.Stop()
                [void](Show-PhoneTransfer $f 'Export' $VM $file)
            }
            $f.Close(); return
        }
        if ($st.install -and -not $st.install.process.HasExited) {
            try {
                $tail = Get-Content -LiteralPath $st.install.error -Tail 20
                $uploads = [regex]::Matches(($tail -join "`n"), 'Uploaded (\d+) / (\d+) bytes')
                if ($uploads.Count) {
                    $last = $uploads[$uploads.Count - 1]
                    $sent = [double]$last.Groups[1].Value; $total = [double]$last.Groups[2].Value
                    if ($sent -ge $total) { $state.Text = "Installing $($st.install.name): signing and installing..." }
                    elseif ($total -gt 0) { $state.Text = "Installing $($st.install.name): uploading $([int][math]::Floor(100 * $sent / $total))%" }
                }
            } catch {}
        }
        if ($st.install -and $st.install.process.HasExited) {
            $job = $st.install; $st.install = $null
            try {
                if ($job.process.ExitCode -eq 0) { $state.Text = "Installed $($job.name)" }
                else {
                    $reason = ([string](Get-Content -LiteralPath $job.output -Raw)).Trim()
                    if (-not $reason) { $reason = ([string](Get-Content -LiteralPath $job.error -Raw)).Trim() }
                    $state.Text = 'Install failed: ' + (Get-InstallFailure $reason)
                }
            } catch { $state.Text = "Install failed: $($_.Exception.Message)" }
            finally {
                $job.process.Dispose()
                Remove-Item -LiteralPath $job.output, $job.error -ErrorAction SilentlyContinue
            }
        }
        if ($st.check -and $st.check.IsCompleted) { & $checkDone }
        if ($st.asking -or $st.paused -or $st.pausing -or $st.closing) { return }
        $script:ticks++
        if ($st.ready -and $st.setup -eq 1) { $st.setupTick++ }
        $askSetup = ($st.ready -and $st.setup -eq 1 -and $st.setupTick % 10 -eq 1)
        $askLocked = ($script:ticks % 2 -eq 0)
        $askClock = ($st.ready -and $script:ticks % 200 -eq 0)
        $askFold = ($st.foldable -and -not $st.folding)
        if ($st.ready -and -not $st.first -and $st.unlock -le 0 -and -not $askSetup -and -not $askLocked -and -not $askFold -and -not $askClock) { return }
        $st.asking = $true
        & $later 'Invoke-VphonePoll' @(@{
            ready = [bool]$st.ready; first = [bool]$st.first; setup = [int]$st.setup; unlock = [int]$st.unlock
            askSetup = $askSetup; askLocked = $askLocked; askClock = $askClock
            folder = $(if (-not $st.recovery) { [string]$VM }); askFold = $askFold
        }) $answered
    }.GetNewClosure())
    $t.Start()

    # Take QEMU's window in as soon as it exists.
    $adopt = New-Object Windows.Forms.Timer
    $st.adopt = $adopt
    $adopt.Interval = 100
    $adopt.Add_Tick({
        if ($st.phone -ne [IntPtr]::Zero) {
            if (-not [VPhone.Win]::IsWindow($st.phone)) { $st.phone = [IntPtr]::Zero; $st.regionSize = $null; $st.screenTarget = $null; $frameSync.Stop(); if ($frame) { $frame.Hide() }; $adopt.Interval = 100 }
            elseif ($st.framed -and $f.WindowState -ne 'Minimized' -and $st.order) {
                $fg = [VPhone.Win]::GetForegroundWindow()
                if ($fg -eq $st.phone -or $fg -eq $f.Handle -or ($frame -and $fg -eq $frame.Handle)) {
                    $st.order.Phone = $st.phone
                    if ($frame -and $frame.Visible) { $st.order.Frame = $frame.Handle }
                    $st.order.Restack()
                }
            }
            return
        }
        $q = if ($st.pid) { Get-Process -Id $st.pid -ErrorAction SilentlyContinue }
             else { Get-Process qemu-system-aarch64 -ErrorAction SilentlyContinue | Select-Object -First 1 }
        if (-not $q) { return }
        if ($q.MainWindowHandle -eq [IntPtr]::Zero) { $q.Dispose(); return }
        $st.pid = $q.Id
        if ($st.proc) { $st.proc.Dispose() }
        $st.proc = $q
        $h = $q.MainWindowHandle
        $r = New-Object VPhone.Win+RECT
        if (-not $st.shown -and [VPhone.Win]::GetClientRect($h, [ref]$r) -and $r.R -gt 100 -and $r.B -gt 100) { $st.native = @($r.R, $r.B) }
        # Hidden while it changes, so the taskbar drops its button: off come the caption, frame,
        # system menu and minimise / maximise boxes (0x00CF0000) and the taskbar style; on goes
        # WS_POPUP; and this window becomes its owner, which keeps it directly above this one and
        # minimises it with this one.
        [void][VPhone.Win]::ShowWindowAsync($h, 0)
        $style = [VPhone.Win]::GetWindowLongPtr($h, -16).ToInt64()
        [void][VPhone.Win]::SetWindowLongPtr($h, -16, [IntPtr](($style -band (-bnot 0x00CF0000L)) -bor 0x80000000L))
        $ex = [VPhone.Win]::GetWindowLongPtr($h, -20).ToInt64()
        [void][VPhone.Win]::SetWindowLongPtr($h, -20, [IntPtr]($ex -band (-bnot 0x00040000L)))
        [void][VPhone.Win]::SetWindowLongPtr($h, -8, $f.Handle)
        $st.phone = $h
        if ($st.order) { $st.order.Phone = $h; if ($frame) { $st.order.Frame = $frame.Handle } }
        & $place
        # Apply the style and show only after placing and clipping the picture.
        [void][VPhone.Win]::SetWindowPos($h, [IntPtr]::Zero, 0, 0, 0, 0, 0x4077)
        if ($st.control -and $st.syncControl -and -not $controlTimer.Enabled) { $controlTimer.Start() }
        $adopt.Interval = if ($st.framed) { 100 } else { 1000 }
    }.GetNewClosure())
    $adopt.Start()
    $f.Add_FormClosed({ $t.Stop(); $t.Dispose(); $adopt.Stop(); $adopt.Dispose() }.GetNewClosure())
    # A mistake in a menu action shows in the status bar instead of a crash dialog.
    [Windows.Forms.Application]::add_ThreadException({ param($sender, $e) $state.Text = "Error: $($e.Exception.Message)" }.GetNewClosure())
    # This process is started hidden, and Windows applies "hidden" to the first show of a normal
    # window. Let that first show be used up, then show the window for real.
    try {
        $f.Show()
        if ($frame) {
            $st.order = New-Object VPhone.FrameOrder
            $st.order.Shell = $f.Handle
            $st.order.Frame = $frame.Handle
            $st.order.Start()
            $f.Add_FormClosed({ if ($st.order) { $st.order.Dispose() } }.GetNewClosure())
        }
        [void][VPhone.Win]::ShowWindowAsync($f.Handle, 5)
        if ($icons.Count) {
            [void][VPhone.Win]::SendMessage($f.Handle, 0x80, [IntPtr]1, $icons[0].Handle)
            [void][VPhone.Win]::SendMessage($f.Handle, 0x80, [IntPtr]0, $icons[1].Handle)
        }
        $f.Activate()
        [Windows.Forms.Application]::Run($f)
    } finally {
        $t.Stop(); $t.Dispose(); $adopt.Stop(); $adopt.Dispose(); $work.Stop(); $work.Dispose()
        foreach ($job in @($jobs)) { try { $job.ps.Dispose() } catch {} }
        $jobs.Clear()
        try { $pool.Close(); $pool.Dispose() } catch {}
        $f.Dispose()
        if ($font) { $font.Dispose() }
        foreach ($ico in $icons) { if ($ico) { $ico.Dispose() } }
    }
}

if ($Install) {
    try { Install-VphoneApp -Path $Install -Launch $Launch | ConvertTo-Json -Depth 20; exit 0 }
    catch { $_.Exception.Message; exit 1 }
}
elseif ($Attend -or $Bar) {
    # No console here, so anything that goes wrong is written where it can be found.
    $log = Join-Path $env:TEMP 'vphone-shell.log'
    try { Show-VphoneShell -Wait:$Attend }
    catch { "$(Get-Date -Format s) $_`n$($_.ScriptStackTrace)" | Add-Content -LiteralPath $log; exit 1 }
    finally { if ($DropFile) { Remove-Item -LiteralPath $DropFile -ErrorAction SilentlyContinue } }
}
elseif ($Button -eq 'mute') { Switch-SilentMode; '{"button":"mute","silent_mode":"switched"}' }
elseif ($Button) { Invoke-Vphoned 'input.button' @{ name = $Button } | ConvertTo-Json -Compress }
elseif ($Unlock) { Invoke-Vphoned 'screen.unlock' | ConvertTo-Json -Compress }
elseif ($Clock) { Sync-VphoneClock | ConvertTo-Json -Compress }
elseif ($Screenshot) { Save-VphoneScreenshot $Screenshot; "saved $Screenshot" }
elseif ($OpenGLES) {
    try { Enable-VphoneGLES; exit 0 }
    catch { $_.Exception.Message; exit 1 }
}
elseif ($FixTweaks) {
    try { Repair-VphoneTweakSignatures; exit 0 }
    catch { $_.Exception.Message; exit 1 }
}
elseif ($Rpc) {
    $p = @{}; ($Params | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $p[$_.Name] = $_.Value }
    Invoke-Vphoned $Rpc $p | ConvertTo-Json -Depth 8
}
elseif ($Stop) {
    $q = Get-Process qemu-system-aarch64 -ErrorAction SilentlyContinue
    if (-not $q) { 'vphone is not running.'; exit 0 }
    $resumed = $false
    if ($Qmp -gt 0) {
        try {
            $status = Invoke-Qmp 'query-status'
            if ($status -and $status.status -eq 'paused') {
                [void](Invoke-Qmp 'cont')
                $resumed = $true
            }
        } catch {}
    }
    try { [void](Invoke-Vphoned 'system.shutdown' @{ force = $true }) }
    catch {
        $err = $_.Exception.Message
        if ($resumed) {
            $repaused = $false
            try { [void](Invoke-Qmp 'stop'); $repaused = $true } catch {}
            if ($repaused) {
                "Could not reach iOS ($err); it may still be booting. The phone was paused again and nothing was stopped."
            } else {
                "Could not reach iOS ($err); it may still be booting. The phone was resumed to try shutting down and is still running."
            }
        } else {
            "Could not reach iOS ($err); it may still be booting. Nothing was stopped."
        }
        exit 1
    }
    'iOS is shutting down...'
    if ($q.WaitForExit(90000)) { 'vphone stopped.'; exit 0 } else { 'Still running after 90 s; close it with: taskkill /IM qemu-system-aarch64.exe /F'; exit 1 }
}
else { Get-Content $PSCommandPath -TotalCount 12 | ForEach-Object { $_ -replace '^# ?', '' } }
