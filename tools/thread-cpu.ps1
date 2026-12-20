# thread-cpu.ps1 [-Seconds 15] [-Label text]: which QEMU threads use the host CPU over a time
# window, by thread name (needs a QEMU build with the thread-name patch). Prints percent of one
# host core per thread name, and how much of that was kernel time.
param([int]$Seconds = 15, [string]$Label = '')
Add-Type @'
using System; using System.Runtime.InteropServices;
public static class ThreadName {
  [DllImport("kernel32.dll")] static extern IntPtr OpenThread(int access, bool inherit, int id);
  [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
  [DllImport("kernel32.dll")] static extern int GetThreadDescription(IntPtr h, out IntPtr text);
  [DllImport("kernel32.dll")] static extern IntPtr LocalFree(IntPtr h);
  public static string Of(int id) {
    IntPtr h = OpenThread(0x0800, false, id); if (h == IntPtr.Zero) return "";
    IntPtr p = IntPtr.Zero; string s = "";
    try {
      if (GetThreadDescription(h, out p) >= 0 && p != IntPtr.Zero) s = Marshal.PtrToStringUni(p);
    } finally {
      if (p != IntPtr.Zero) LocalFree(p);
      CloseHandle(h);
    }
    return s;
  }
}
'@
$q = Get-Process qemu-system-aarch64 -ErrorAction Stop
$qpid = $q.Id; $q.Dispose()
function Snap {
    $r = @{}
    $proc = Get-Process -Id $qpid
    try {
        foreach ($t in $proc.Threads) {
            $r[$t.Id] = @($t.TotalProcessorTime.TotalMilliseconds, $t.UserProcessorTime.TotalMilliseconds)
        }
    } finally { $proc.Dispose() }
    $r
}
$a = Snap; $t0 = Get-Date; Start-Sleep -Seconds $Seconds; $b = Snap
$dt = ((Get-Date) - $t0).TotalMilliseconds
$sum = @{}
foreach ($id in $b.Keys) {
    $prev = if ($a.ContainsKey($id)) { $a[$id] } else { @(0, 0) }
    $d = $b[$id][0] - $prev[0]; if ($d -le 0) { continue }
    $n = [ThreadName]::Of($id) -replace '-\d+$', '-N'
    if (-not $n) { $n = '(unnamed)' }
    if (-not $sum.ContainsKey($n)) { $sum[$n] = @(0.0, 0.0, 0) }
    $sum[$n][0] += $d; $sum[$n][1] += ($d - ($b[$id][1] - $prev[1])); $sum[$n][2] += 1
}
$total = ($sum.Values | ForEach-Object { $_[0] } | Measure-Object -Sum).Sum
"== $Label $Seconds s: QEMU used $([math]::Round($total / $dt, 2)) host cores =="
$sum.GetEnumerator() | Sort-Object { $_.Value[0] } -Descending | Select-Object -First 14 | ForEach-Object {
    [pscustomobject]@{ Thread = $_.Key; Count = $_.Value[2]; 'Core%' = [math]::Round(100 * $_.Value[0] / $dt, 1)
        'Kernel%' = [math]::Round(100 * $_.Value[1] / [math]::Max($_.Value[0], 1)) }
} | Format-Table -AutoSize | Out-String
