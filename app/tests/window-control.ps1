# Local-only checks; does not start QEMU, a shell window, or a phone.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
"PowerShell $($PSVersionTable.PSVersion)"
foreach ($name in 'vphone.ps1', 'vphone-ctl.ps1', 'package.ps1') {
    $tokens = $null; $errors = $null
    [void][Management.Automation.Language.Parser]::ParseFile((Join-Path $root $name), [ref]$tokens, [ref]$errors)
    if ($errors.Count) { throw ($errors | Out-String) }
    "$name parsed"
}
Add-Type -Path (Join-Path $root 'vphone-window-control.cs') -ReferencedAssemblies System.Windows.Forms, System.Drawing
function Wait-Reply($Client, [string]$Expected) {
    $limit = [Diagnostics.Stopwatch]::StartNew(); $line = $null
    while ($limit.ElapsedMilliseconds -lt 5000) {
        while ($Client.Replies.TryDequeue([ref]$line)) { if ($line -eq $Expected) { return } }
        Start-Sleep -Milliseconds 10
    }
    throw "No reply: $Expected"
}
$listener = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0)
$client = $null; $peer = $null
try {
    $listener.Start(); $port = $listener.LocalEndpoint.Port; $listener.Stop(); $listener = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, $port)
    $client = New-Object VPhone.WindowControl($port)
    if ($client.Send('keymap off', 1)) { throw 'Accepted command while disconnected' }
    Start-Sleep -Milliseconds 100
    $listener.Start()
    $accept = $listener.BeginAcceptTcpClient($null, $null)
    if (-not $accept.AsyncWaitHandle.WaitOne(5000)) { throw 'No connection after listener started' }
    $peer = $listener.EndAcceptTcpClient($accept); $accept.AsyncWaitHandle.Close()
    Wait-Reply $client 'connected 1'
    $stream = $peer.GetStream(); $stream.ReadTimeout = 3000
    $reader = New-Object IO.StreamReader($stream)
    # A partial inbound line must not prevent outbound commands.
    $bytes = [Text.Encoding]::UTF8.GetBytes('shown 1864 '); $stream.Write($bytes, 0, $bytes.Length)
    if (-not $client.Send('rotate 90', 1)) { throw 'Send failed' }
    if ($reader.ReadLine() -ne 'rotate 90') { throw 'Wrong rotate command' }
    $bytes = [Text.Encoding]::UTF8.GetBytes("860`r`nkeymap on 2`nerror test`n"); $stream.Write($bytes, 0, $bytes.Length)
    Wait-Reply $client 'shown 1864 860'; Wait-Reply $client 'keymap on 2'; Wait-Reply $client 'error test'
    $path = 'keymap C:\phone folder\controls\' + [char]0x6e38 + '.txt'
    if (-not $client.Send($path, 1)) { throw 'Path send failed' }
    if ($reader.ReadLine() -ne $path) { throw 'UTF-8 path changed' }
    if ($client.Send("rotate 0`nkeymap off", 1)) { throw 'Accepted newline in request' }
    $peer.Close(); $peer = $null
    Wait-Reply $client 'disconnected'
    $accept = $listener.BeginAcceptTcpClient($null, $null)
    if (-not $accept.AsyncWaitHandle.WaitOne(5000)) { throw 'No reconnect' }
    $peer = $listener.EndAcceptTcpClient($accept); $accept.AsyncWaitHandle.Close()
    Wait-Reply $client 'connected 2'
    if ($client.Send('keymap off', 1)) { throw 'Accepted command from an old connection' }
    $elapsed = [Diagnostics.Stopwatch]::StartNew(); $client.Dispose(); $elapsed.Stop()
    if ($elapsed.ElapsedMilliseconds -ge 50) { throw 'Dispose blocked' }
    'C# client: delayed listener, partial lines, ordered replies, UTF-8 path, reconnect and nonblocking disposal passed'
} finally {
    if ($client) { $client.Dispose() }
    if ($peer) { $peer.Close() }; $listener.Stop()
}
