# Checks that the uninstaller removes every file package.ps1 puts in the install folder, and the
# per-user list files the launcher writes. Reads the real scripts; does not run NSIS or an installer.
$ErrorActionPreference = 'Stop'
$app = Split-Path $PSScriptRoot -Parent
$repo = Split-Path $app -Parent
$package = Get-Content -LiteralPath (Join-Path $app 'package.ps1') -Raw
$nsi = Get-Content -LiteralPath (Join-Path $repo 'installer\vphone-windows.nsi')
$launcher = Get-Content -LiteralPath (Join-Path $app 'vphone.ps1') -Raw
$shell = Get-Content -LiteralPath (Join-Path $app 'vphone-ctl.ps1') -Raw
"PowerShell $($PSVersionTable.PSVersion)"

$line = [regex]::Match($package, "foreach \(\`$name in ('vphone\.cmd'[^)]*)\) \{")
if (-not $line.Success) { throw 'The file list in package.ps1 was not found' }
$staged = @([regex]::Matches($line.Groups[1].Value, "'([^']+)'") | ForEach-Object { $_.Groups[1].Value })
$staged += 'LICENSE', 'README.txt'
$controls = @(Get-ChildItem -LiteralPath (Join-Path $app 'controls') -File | ForEach-Object { 'controls\' + $_.Name })
$frames = @(Get-ChildItem -LiteralPath (Join-Path $app 'frames') -Recurse -File | ForEach-Object { 'frames\iphone-16\' + $_.Name })

$uninstall = @($nsi | ForEach-Object { if ($_ -match '^\s*Delete "\$INSTDIR\\(.+)"') { $Matches[1] } })
$appdata = @($nsi | ForEach-Object { if ($_ -match '^\s*Delete "\$APPDATA\\\$\{APP\}\\(.+)"') { $Matches[1] } })

$failures = @()
foreach ($file in $staged + $controls + $frames) {
    if ($uninstall -contains $file) { "ok   uninstall deletes $file" } else { "FAIL uninstall does not delete $file"; $failures += $file }
}
# Files the launcher keeps in %APPDATA%\vphone-windows (a list of paths, not a phone).
foreach ($m in [regex]::Matches(($launcher + $shell), "Join-Path \`$env:APPDATA 'vphone-windows\\([^']+)'")) {
    $name = $m.Groups[1].Value
    if ($appdata -contains $name) { "ok   uninstall deletes %APPDATA% $name" } else { "FAIL uninstall leaves %APPDATA% $name"; $failures += $name }
}
if ($failures.Count) { "FAILED: $($failures -join ', ')"; exit 1 }
'All installer file checks passed'
