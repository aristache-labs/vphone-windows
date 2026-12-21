# Hidden-form checks of actual shell closures; no phone or network.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type 'using System; namespace VPhone { public static class Win { public static bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int hh, uint flags) { return true; } } }'
$root = Split-Path $PSScriptRoot -Parent
Add-Type -Path (Join-Path $root 'vphone-window-control.cs') -ReferencedAssemblies System.Windows.Forms, System.Drawing
$source = [IO.File]::ReadAllText((Join-Path $root 'vphone-ctl.ps1'))
$tokens = $null; $errors = $null
$ast = [Management.Automation.Language.Parser]::ParseInput($source, [ref]$tokens, [ref]$errors)
function Assignment([string]$Name) {
    $node = $ast.FindAll({ param($a) $a -is [Management.Automation.Language.AssignmentStatementAst] -and $a.Left.Extent.Text -eq ('$' + $Name) }, $true) | Select-Object -First 1
    if (-not $node) { throw "Missing assignment $Name" }
    $node.Extent.Text
}
function Handler([string]$Object, [string]$Event) {
    $node = $ast.FindAll({ param($a) $a -is [Management.Automation.Language.InvokeMemberExpressionAst] -and $a.Expression.Extent.Text -eq ('$' + $Object) -and $a.Member.Value -eq $Event }, $true) | Select-Object -First 1
    if (-not $node) { throw "Missing handler $Object $Event" }
    $node.Arguments[0].Expression.ScriptBlock.EndBlock.Extent.Text
}
$st = @{ phone = [IntPtr]1; native = @(860, 1864); rotation = 0; windowConnected = $true; profiles = @(); profile = $null; framed = $false }
$st.requests = New-Object 'Collections.Generic.Queue[object]'
$st.control = New-Object PSObject -Property @{ Replies = (New-Object 'Collections.Concurrent.ConcurrentQueue[string]'); Sent = (New-Object Collections.ArrayList) }
$st.control | Add-Member ScriptMethod Send { param($line) [void]$this.Sent.Add($line); return $true }
$f = New-Object Windows.Forms.Form
$view = New-Object Windows.Forms.Panel; $view.Dock = 'Fill'
$menu = New-Object Windows.Forms.MenuStrip
$bar = New-Object Windows.Forms.StatusStrip
$state = New-Object Windows.Forms.ToolStripStatusLabel
$zoom = New-Object Windows.Forms.ToolStripStatusLabel
$f.Controls.Add($view); $f.Controls.Add($bar); $f.Controls.Add($menu)
$font = $f.Font; $Control = 1; $VM = ''; $appControls = Join-Path $root 'controls'
$later = { param($what, $with, $then) $r = & $what @with; & $then $r $null }
try {
    Invoke-Expression (Assignment 'sendControl'); Invoke-Expression (Assignment 'sendMap')
    $begin = $source.IndexOf('    $K = [Windows.Forms.Keys]')
    $end = $source.IndexOf("    `$i = New-Object Windows.Forms.ToolStripMenuItem; `$i.Text = '&Install app...'", $begin)
    $part = $source.Substring($begin, $end - $begin).Replace("Join-Path `$PSScriptRoot 'controls'", "Join-Path `$root 'controls'")
    Invoke-Expression $part
    Invoke-Expression (Handler 'game' 'Add_DropDownOpening')
    if ($st.profiles.Count -ne 2) { throw 'Examples not discovered' }
    $st.profiles[0].PerformClick()
    if ($st.requests.Count -ne 1 -or $st.control.Sent[0] -notlike 'keymap *') { throw 'Profile click closure failed' }
    Invoke-Expression (Assignment 'chrome'); Invoke-Expression (Assignment 'frameRect'); Invoke-Expression (Assignment 'pictureSize'); Invoke-Expression (Assignment 'fitScale'); Invoke-Expression (Assignment 'zoomReference'); Invoke-Expression (Assignment 'updateZoom'); Invoke-Expression (Assignment 'setScale'); Invoke-Expression (Assignment 'place')
    & $setScale 0.3; $f.PerformLayout()
    $scale = $view.ClientSize.Height / [double]$st.native[1]
    $tick = [scriptblock]::Create((Handler 'controlTimer' 'Add_Tick')).GetNewClosure()
    $st.control.Replies.Enqueue('keymap on 10'); & $tick
    if ($state.Text -notmatch '^Controls: .+ \(10 bindings\)$' -or -not $st.profiles[0].Checked) { throw 'Success/check state failed' }
    $active = $st.profile
    & $sendMap 'missing.txt'; $st.control.Replies.Enqueue('error line 1: invalid'); & $tick
    if ($st.profile -ne $active -or $state.Text -ne 'error line 1: invalid') { throw 'Error replaced active profile' }
    $st.control.Replies.Enqueue('shown 1864 860'); & $tick; $f.PerformLayout()
    if ($st.native[0] -ne 1864 -or $st.native[1] -ne 860) { throw 'Landscape dimensions failed' }
    $after = $view.ClientSize.Height / [double]$st.native[1]
    if ([math]::Abs($after - $scale) -gt 0.003) { throw 'Rotation changed a fitting picture scale' }
    & $setScale 50
    $area = [Windows.Forms.Screen]::FromControl($f).WorkingArea
    if ($f.Left -lt $area.Left -or $f.Top -lt $area.Top -or $f.Right -gt $area.Right -or $f.Bottom -gt $area.Bottom) { throw 'Landscape fit outside working area' }
    & $place
    if ($zoom.Text -notmatch '%') { throw 'Zoom missing' }
    $off.PerformClick(); $st.control.Replies.Enqueue('keymap off'); & $tick
    if ($st.profile -or -not $off.Checked -or $state.Text -ne 'Controls: Off') { throw 'Off/check state failed' }
    $st.editProfile = 'new controls.txt'; $reload.PerformClick()
    if ($st.control.Sent[$st.control.Sent.Count - 1] -ne 'keymap new controls.txt') { throw 'Reload did not use the edited copy' }
    $st.control.Replies.Enqueue('error test'); & $tick
    if ($st.profile) { throw 'Failed new profile became active' }
    $st.phone = [IntPtr]::Zero
    $st.control.Replies.Enqueue('disconnected'); $st.control.Replies.Enqueue('connected 2'); & $tick
    if (-not $st.syncControl -or $st.requests.Count) { throw 'Sent a rotation before the picture existed' }
    $st.phone = [IntPtr]1; & $tick
    if ($st.syncControl -or $st.requests.Count -ne 1) { throw 'Did not synchronise rotation after picture adoption' }
    $st.control.Replies.Enqueue('shown 860 1864'); & $tick
    if ($st.requests.Count -or $st.native[0] -ne 860) { throw 'Portrait return failed' }
    foreach ($mode in 'fit', 'actual') {
        $st.zoomMode = $mode
        foreach ($fraction in 1.0, 0.75, 0.5) {
            & $setScale ($fraction * (& $zoomReference))
            $f.PerformLayout()
            & $updateZoom
            if ($zoom.Text -ne (([int](100 * $fraction)).ToString() + '%')) {
                throw "Incorrect zoom for $mode at $fraction"
            }
        }
    }
    'Hidden shell logic: profile closures, success/error/off/reload, startup sync, portrait/landscape scale, fit and zoom passed'
} finally { $f.Dispose() }
