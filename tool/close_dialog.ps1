# Closes the first visible common dialog of a running stillwave.exe, so
# integration_test/windows_dialog_test.dart can run unattended.
Add-Type @'
using System; using System.Text; using System.Runtime.InteropServices;
public class W {
  public delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc p, IntPtr l);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] public static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
}
'@
$end = (Get-Date).AddSeconds(60); $closed = $false
while (-not $closed -and (Get-Date) -lt $end) {
  Start-Sleep 2
  $ids = (Get-Process stillwave -ErrorAction SilentlyContinue).Id
  if (-not $ids) { continue }
  [W]::EnumWindows({ param($h,$l)
    $pid2 = 0; [void][W]::GetWindowThreadProcessId($h,[ref]$pid2)
    if ($ids -contains $pid2 -and [W]::IsWindowVisible($h)) {
      $sb = New-Object Text.StringBuilder 64; [void][W]::GetClassName($h,$sb,64)
      if ($sb.ToString() -eq '#32770') { [void][W]::PostMessage($h,0x0010,[IntPtr]::Zero,[IntPtr]::Zero); $script:closed = $true; "closed dialog" }
    }
    $true }, [IntPtr]::Zero) | Out-Null
}
