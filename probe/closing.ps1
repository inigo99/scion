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
  [DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] static extern void mouse_event(uint f, int x, int y, int d, UIntPtr e);
  [DllImport("user32.dll")] static extern bool PostMessageW(IntPtr h, uint m, IntPtr w, IntPtr l);
  public static void Click(int x, int y, bool right) { SetCursorPos(x, y); System.Threading.Thread.Sleep(150); mouse_event(right ? 8u : 2u, 0, 0, 0, UIntPtr.Zero); System.Threading.Thread.Sleep(60); mouse_event(right ? 16u : 4u, 0, 0, 0, UIntPtr.Zero); }
  public static int Post(uint pid, string cls, bool vis, uint m, long w, long l) { int n = 0; EnumWindows((h, z) => { uint p; GetWindowThreadProcessId(h, out p); var c = new StringBuilder(80); GetClassNameW(h, c, 80); if (p == pid && c.ToString() == cls && (!vis || IsWindowVisible(h))) { PostMessageW(h, m, (IntPtr)w, (IntPtr)l); n++; } return true; }, IntPtr.Zero); return n; }
  public static string Popup(uint pid) { string o = "cerrado"; IntPtr f = GetForegroundWindow(); EnumWindows((h, l) => { uint p; GetWindowThreadProcessId(h, out p); var c = new StringBuilder(80); GetClassNameW(h, c, 80); if (p == pid && c.ToString() == "scion-window" && IsWindowVisible(h)) o = h == f ? "ABIERTO delante" : "ABIERTO sin foco"; return true; }, IntPtr.Zero); return o; }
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
  $p = Start-Process $Scion "`"$App`"" -PassThru -WindowStyle Hidden -RedirectStandardError "$Out\p4.err" -RedirectStandardOutput "$Out\p4.out"
  Start-Sleep 12
  function Est($q) { Start-Sleep -Milliseconds 1200; "{0,-34} popup {1,-18} atajo {2}" -f $q, [W]::Popup($p.Id), [W]::Free(7, 0x43) }
  function Abre { [W]::Press([byte[]](0x11, 0x12, 0x10, 0x43)); Est '  abro' }
  function Otra { $q = Start-Process $Scion "`"$App`"" -PassThru -WindowStyle Hidden; $null = $q.Handle; if ($q.WaitForExit(8000)) { "  la segunda salio con $($q.ExitCode)" } else { "  la segunda NO termina: $(@(Get-Process scion).Count) procesos"; $q.Kill() } }
  Est 'inicio'
  Abre; [W]::Press([byte[]](,0x1B)); Est 'Escape'
  Abre; [W]::Click(5, 300, $false); Est 'clic fuera'
  Abre; [W]::Press([byte[]](0x11, 0x12, 0x10, 0x43)); Est 'el atajo otra vez'
  Abre; [W]::Post($p.Id, 'scion-window', $true, 0x10, 0, 0) | Out-Null; Est 'WM_CLOSE (Alt+F4)'
  Abre; [W]::Press([byte[]](0x12, 0x73)); Est 'Alt+F4 de verdad'
  Abre; [W]::Press([byte[]](,0x0D)); Est 'Intro (elegir)'
  Abre; [W]::Click(550, 480, $false); Est 'clic en el historial'
  $env:SCION_OPEN = '1'
  Otra; Est 'reabrir con Scion'
  [W]::Click(5, 300, $false); Est 'clic fuera'
  Otra; Est 'reabrir con Scion'
  Otra; Est 'reabrir otra vez'
  Abre; Otra; Est 'atajo y reabrir'
  Remove-Item Env:SCION_OPEN
  Abre; [W]::Press([byte[]](,0x1B)); Est 'Escape'
  foreach ($i in 1..3) { [W]::Press([byte[]](0x11, 0x12, 0x10, 0x43)); Start-Sleep -Milliseconds 60; [W]::Click(5, 300, $false); Est "rapido y clic fuera $i" }
  [W]::Post($p.Id, 'scion-tray', $false, 0x8001, 0, 0x205) | Out-Null; Est 'bandeja'
  "sigue abierto: $(-not $p.HasExited)"; if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
} *>&1 | ForEach-Object { [Console]::WriteLine("$_") }
