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
            $lines = @(); if (Test-Path -LiteralPath $log) { $lines = @(Get-Content -LiteralPath $log -Tail 120 -Encoding UTF8) }
            $tail.Text = $lines -join "`r`n"; $tail.SelectionStart = $tail.TextLength; $tail.ScrollToCaret()
            $messages = @($lines | Where-Object { $_ -match '^(STEP |PROGRESS |DONE |FAILED )' })
            if ($messages.Count -and -not $job.cancel) { $status.Text = $messages[-1] }
            if (-not $job.process -or -not $job.process.HasExited) { return }
            $timer.Stop()
            # The process may have written DONE after the read above and exited before the check.
            $lines = @(); if (Test-Path -LiteralPath $log) { $lines = @(Get-Content -LiteralPath $log -Tail 120 -Encoding UTF8) }
            $tail.Text = $lines -join "`r`n"; $tail.SelectionStart = $tail.TextLength; $tail.ScrollToCaret()
            $job.success = $job.process.ExitCode -eq 0 -and -not $job.cancel -and @($lines | Where-Object { $_ -like 'DONE *' }).Count -gt 0
            if ($job.success) { $f.Close() } else { $cancel.Text = 'Close'; $status.Text = "Transfer stopped. See $log" }
        } catch { $status.Text = $_.Exception.Message }
    })
    $f.Controls.AddRange(@($status, $tail, $cancel))
    try {
        $job.process = Start-Process powershell.exe -WindowStyle Hidden -ArgumentList $quoted -PassThru
        [void]$job.process.Handle
        $timer.Start(); $f.Show(); $f.Hide(); [void]$f.ShowDialog($Owner)
        return $job.success
    } finally { $timer.Stop(); $timer.Dispose(); if ($job.process) { $job.process.Dispose() }; $f.Dispose() }
}
