param([string]$Scion = "$env:LOCALAPPDATA\Programs\Scion\scion.exe", [string]$App, [string]$Out = "$env:LOCALAPPDATA\scion\logs")
if (-not $App) { $App = (Get-ChildItem "$env:LOCALAPPDATA\scion\apps" -Directory -Recurse -Depth 1 -Filter Maccy.app | Select-Object -First 1).FullName }
Add-Type @'
using System; using System.Text; using System.Runtime.InteropServices; using System.Collections.Generic;
public static class W {
  [DllImport("user32.dll", SetLastError=true)] public static extern bool RegisterHotKey(IntPtr h, int id, uint m, uint vk);
  [DllImport("user32.dll")] public static extern bool UnregisterHotKey(IntPtr h, int id);
  [DllImport("user32.dll")] static extern void keybd_event(byte vk, byte scan, uint f, UIntPtr e);
  [DllImport("user32.dll")] static extern uint MapVirtualKeyW(uint c, uint t);
  delegate bool CB(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(CB c, IntPtr l);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint p);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetClassNameW(IntPtr h, StringBuilder s, int n);
  [StructLayout(LayoutKind.Sequential)] public struct R { public int l, t, r, b; }
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out R r);
  public static string Free(uint m, uint vk) { bool ok = RegisterHotKey(IntPtr.Zero, 77, m, vk); int e = Marshal.GetLastWin32Error(); if (ok) UnregisterHotKey(IntPtr.Zero, 77); return ok ? "libre" : "OCUPADO (" + e + ")"; }
  public static void Press(params byte[] k) { foreach (byte b in k) { keybd_event(b, (byte)MapVirtualKeyW(b, 0), 0, UIntPtr.Zero); System.Threading.Thread.Sleep(40); } Array.Reverse(k); foreach (byte b in k) keybd_event(b, (byte)MapVirtualKeyW(b, 0), 2, UIntPtr.Zero); }
  public static string Windows(uint pid) {
    var o = new StringBuilder(); IntPtr f = GetForegroundWindow();
    EnumWindows((h, l) => { uint p; GetWindowThreadProcessId(h, out p); if (p == pid) { var c = new StringBuilder(80); GetClassNameW(h, c, 80); R r; GetWindowRect(h, out r); o.AppendLine("   " + c + (IsWindowVisible(h) ? " visible" : " oculta") + (h == f ? " DELANTE" : "") + " " + r.l + "," + r.t + " " + (r.r - r.l) + "x" + (r.b - r.t)); } return true; }, IntPtr.Zero);
    uint q; GetWindowThreadProcessId(f, out q); o.AppendLine("   delante: proceso " + q); return o.ToString();
  }
}
'@
$combos = [ordered]@{ 'Win+Mayus+C' = @(12, 0x5B, 0x10); 'Ctrl+Alt+Mayus+C' = @(7, 0x11, 0x12, 0x10) }
function Libres($cuando) { foreach ($k in $combos.Keys) { "$cuando  ${k}: " + [W]::Free($combos[$k][0], 0x43) } }
& {
  Libres 'antes, como esta'
  Get-CimInstance Win32_Process -Filter "Name='scion.exe'" | Where-Object { $_.CommandLine -like '*Maccy*' } | ForEach-Object { "cierro Maccy $($_.ProcessId)"; Stop-Process -Id $_.ProcessId -Force }
  Start-Sleep 2; Libres 'sin Maccy'
  $env:SCION_TRACE = '1'
  $p = Start-Process $Scion "`"$App`"" -PassThru -WindowStyle Hidden -RedirectStandardError "$Out\prueba3-traza.log" -RedirectStandardOutput "$Out\prueba3-salida.log"
  Remove-Item Env:SCION_TRACE; Start-Sleep 12; Libres 'con Maccy'
  "Maccy $($p.Id)"; [W]::Windows($p.Id)
  foreach ($k in $combos.Keys) {
    "pulso $k"; $c = $combos[$k]; [W]::Press([byte[]]($c[1..($c.Count - 1)] + 0x43))
    foreach ($ms in 300, 700, 2000) { Start-Sleep -Milliseconds $ms; "  +$ms ms"; [W]::Windows($p.Id) }
    if ($env:CI) { Add-Type -AssemblyName System.Windows.Forms, System.Drawing; $b = [Windows.Forms.SystemInformation]::VirtualScreen; $i = New-Object Drawing.Bitmap $b.Width, $b.Height; [Drawing.Graphics]::FromImage($i).CopyFromScreen($b.Location, [Drawing.Point]::Empty, $b.Size); $i.Save("$Out\shot-$($combos[$k].Count).png") }
  }
  "sigue abierto: $(-not $p.HasExited)"; if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }; Start-Sleep 1
  Select-String '\[shortcut\]' "$Out\prueba3-traza.log" | ForEach-Object Line
} *>&1 | Out-String -Width 200 | Tee-Object -FilePath "$Out\prueba3.log"
