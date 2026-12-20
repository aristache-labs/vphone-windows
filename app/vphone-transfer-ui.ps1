# Shared modal log viewer for import and export. Returns true only after DONE and exit 0.
function Show-PhoneTransfer($Owner, [string]$Mode, [string]$VM, [string]$File) {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    $f = New-Object Windows.Forms.Form
    $f.Text = "$Mode phone"; $f.StartPosition = 'CenterParent'; $f.AutoScaleMode = 'Dpi'
    $f.ClientSize = New-Object Drawing.Size(580, 330)
    $f.Font = New-Object Drawing.Font('Segoe UI', 10)
    $status = New-Object Windows.Forms.Label; $status.SetBounds(12, 12, 556, 44); $status.Text = 'Starting...'
    $tail = New-Object Windows.Forms.TextBox; $tail.SetBounds(12, 60, 556, 210)
    $tail.Multiline = $true; $tail.ReadOnly = $true; $tail.ScrollBars = 'Both'; $tail.WordWrap = $false
    $cancel = New-Object Windows.Forms.Button; $cancel.SetBounds(468, 284, 100, 32); $cancel.Text = 'Cancel'
    $log = Join-Path $env:TEMP ('vphone-transfer-' + [guid]::NewGuid().ToString('N') + '.log')
    $scriptFile = Join-Path $PSScriptRoot 'vphone-transfer.ps1'
    $args = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $scriptFile, "-$Mode", '-VM', $VM, '-File', $File, '-Log', $log)
    $quoted = foreach ($arg in $args) { '"' + ([regex]::Replace([regex]::Replace([string]$arg, '(\\*)"', '$1$1\"'), '(\\+)$', '$1$1')) + '"' }
    $job = @{ process = $null; cancel = $false; success = $false }
    $timer = New-Object Windows.Forms.Timer; $timer.Interval = 250
    $stop = {
        if ($job.process -and -not $job.process.HasExited) {
            $job.cancel = $true; Set-Content -LiteralPath ($log + '.cancel') -Value 'cancel' -Encoding ASCII
            $status.Text = 'Cancelling and removing partial output...'
        } else { $f.Close() }
    }
    $cancel.Add_Click($stop)
    $f.Add_FormClosing({ param($sender, $e)
        if ($job.process -and -not $job.process.HasExited) { $e.Cancel = $true; & $stop }
    })
    $timer.Add_Tick({
        try {
            $fi = New-Object IO.FileInfo($log)
            $changed = $false
            if ($fi.Exists) {
                $len = $fi.Length; $ticks = $fi.LastWriteTimeUtc.Ticks
                if ($len -ne $job.lastLen -or $ticks -ne $job.lastTicks) {
                    $job.lastLen = $len; $job.lastTicks = $ticks; $changed = $true
                    $job.lines = @(Get-Content -LiteralPath $log -Tail 120 -Encoding UTF8)
                }
            } elseif ($null -eq $job.lines) {
                $job.lines = @()
            }
            if ($changed) {
                $text = $job.lines -join "`r`n"
                if ($text -ne $job.lastText) {
                    $job.lastText = $text
                    $tail.Text = $text; $tail.SelectionStart = $tail.TextLength; $tail.ScrollToCaret()
                }
                if (-not $job.cancel) {
                    $messages = @($job.lines | Where-Object { $_ -match '^(STEP |PROGRESS |DONE |FAILED )' })
                    if ($messages.Count -and $messages[-1] -ne $status.Text) { $status.Text = $messages[-1] }
                }
            }
            if (-not $job.process -or -not $job.process.HasExited) { return }
            $timer.Stop()
            # The process may have written DONE after the read above and exited before the check.
            $fi.Refresh()
            if ($fi.Exists -and ($fi.Length -ne $job.lastLen -or $fi.LastWriteTimeUtc.Ticks -ne $job.lastTicks)) {
                $job.lastLen = $fi.Length; $job.lastTicks = $fi.LastWriteTimeUtc.Ticks
                $job.lines = @(Get-Content -LiteralPath $log -Tail 120 -Encoding UTF8)
                $text = $job.lines -join "`r`n"
                if ($text -ne $job.lastText) {
                    $job.lastText = $text
                    $tail.Text = $text; $tail.SelectionStart = $tail.TextLength; $tail.ScrollToCaret()
                }
            }
            $lines = if ($null -ne $job.lines) { $job.lines } else { @() }
            $job.success = $job.process.ExitCode -eq 0 -and -not $job.cancel -and @($lines | Where-Object { $_ -like 'DONE *' }).Count -gt 0
            if ($job.success) { $f.Close() } else { $cancel.Text = 'Close'; $status.Text = "Transfer stopped. See $log" }
        } catch { $status.Text = $_.Exception.Message }
    })
    $f.Controls.AddRange(@($status, $tail, $cancel))
    $font = $f.Font
    try {
        $job.process = Start-Process powershell.exe -WindowStyle Hidden -ArgumentList $quoted -PassThru
        [void]$job.process.Handle
        $timer.Start(); $f.Show(); $f.Hide(); [void]$f.ShowDialog($Owner)
        return $job.success
    } finally { $timer.Stop(); $timer.Dispose(); if ($job.process) { $job.process.Dispose() }; $f.Dispose(); if ($font) { $font.Dispose() } }
}
