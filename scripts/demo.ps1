# Records the README's demo on a real Windows: Scion's window without apps, Hex Fiend and Maccy brought from their authors, and open.
#   scripts\demo.ps1   -> out\demo\demo-windows.mp4 and .png. Needs bin\, and ffmpeg on the PATH (.github/workflows/demo.yml)
$o = "$PWD\out\demo"; New-Item -ItemType Directory -Force $o | Out-Null
Add-Type -ReferencedAssemblies System.Drawing @'
using System; using System.Text; using System.Threading; using System.Runtime.InteropServices;
public static class U {
  [StructLayout(LayoutKind.Sequential)] public struct R { public int l, t, r, b; }
  [StructLayout(LayoutKind.Sequential)] public struct P { public int x, y; }
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindowW(string c, string n);
  [DllImport("user32.dll")] public static extern IntPtr GetDlgItem(IntPtr w, int i);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr w, out R r);
  [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr w, int x, int y, int cx, int cy, bool p);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr w);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr w);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern bool GetCursorPos(out P p);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, int x, int y, uint d, UIntPtr e);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  public static void Go(int x, int y) { P a; GetCursorPos(out a); for (int i = 1; i <= 40; i++) { double t = i / 40.0; t = t * t * (3 - 2 * t); SetCursorPos((int)(a.x + (x - a.x) * t), (int)(a.y + (y - a.y) * t)); Thread.Sleep(14); } }
  [DllImport("user32.dll")] public static extern void keybd_event(byte k, byte s, uint f, UIntPtr e);
  public static void Keys(params byte[] k) { foreach (byte b in k) { keybd_event(b, 0, 0, UIntPtr.Zero); Thread.Sleep(40); } Array.Reverse(k); foreach (byte b in k) keybd_event(b, 0, 2, UIntPtr.Zero); }
  public static void Click() { mouse_event(2, 0, 0, 0, UIntPtr.Zero); Thread.Sleep(60); mouse_event(4, 0, 0, 0, UIntPtr.Zero); }
  public static bool Press(IntPtr w, int id) {   // a thing of Scion's window, by its number (library.h, Act)
    for (int i = 0; i < 100; i++) { IntPtr b = GetDlgItem(w, id); R r; if (b != IntPtr.Zero && GetWindowRect(b, out r)) { Go((r.l + r.r) / 2 + 20, (r.t + r.b) / 2 + 4); Thread.Sleep(350); Click(); return true; } Thread.Sleep(100); }
    return false; }
}
'@
[U]::SetProcessDPIAware() | Out-Null
Add-Type -AssemblyName System.Windows.Forms
$GET = 18; $OPEN = 10; $OFFER = 2000; $APP = 5000
(New-Object -ComObject Shell.Application).MinimizeAll()
New-Item -Force HKCU:\Software\scion\Notices | Out-Null; Set-ItemProperty HKCU:\Software\scion\Notices vulkan '1' -Type String
Start-Process bin\scionw.exe library
for ($i = 0; $i -lt 100 -and ($w = [U]::FindWindowW('ScionLibrary', [NullString]::Value)) -eq [IntPtr]::Zero; $i++) { Start-Sleep -Milliseconds 100 }
[U]::MoveWindow($w, 30, 20, 1000, 640, $true) | Out-Null; [U]::SetForegroundWindow($w) | Out-Null; [U]::SetCursorPos(1100, 640) | Out-Null; Start-Sleep 2
$f = Start-Process ffmpeg -ArgumentList "-y -loglevel error -f gdigrab -framerate 30 -video_size 1280x720 -i desktop -t 29 -c:v libx264 -preset ultrafast -qp 12 $o\raw.mkv" -PassThru -NoNewWindow
Start-Sleep 2
function Place($n, $x, $y) { for ($i = 0; $i -lt 80; $i++) { $h = [U]::FindWindowW('scion-window', [NullString]::Value); if ($h -ne [IntPtr]::Zero -and [U]::IsWindowVisible($h)) { "$n opened"; if ($x) { $r = New-Object U+R; [U]::GetWindowRect($h, [ref]$r) | Out-Null; [U]::MoveWindow($h, $x, $y, $r.r - $r.l, $r.b - $r.t, $true) | Out-Null }; return }; Start-Sleep -Milliseconds 100 }; "$n did not open" }
[U]::Press($w, $GET); Start-Sleep -Milliseconds 1300
[U]::Press($w, $OFFER + 1)                       # Hex Fiend
$t = Get-Date; [U]::Press($w, $OPEN); Place 'Hex Fiend' 700 190; "from the click: $([int]((Get-Date) - $t).TotalMilliseconds) ms"; Start-Sleep -Milliseconds 700; [U]::Go(860, 330); [U]::Click(); Start-Sleep -Milliseconds 300
[System.Windows.Forms.SendKeys]::SendWait('4d61632061707073206f6e2057696e646f7773') ; Start-Sleep 2   # its bytes, typed: "Mac apps on Windows"
[U]::SetForegroundWindow($w) | Out-Null; [U]::Press($w, $GET); Start-Sleep -Milliseconds 700
[U]::Press($w, $OFFER)                           # Maccy
[U]::Press($w, $OPEN); Start-Sleep -Milliseconds 2500
foreach ($t in 'No Mac, no virtual machine', 'Mac apps, on Windows', 'https://github.com/inigo99/scion') { Set-Clipboard $t; Start-Sleep -Milliseconds 700 }
[U]::Keys(0x5B, 0x10, 0x43)                      # Win+Shift+C: its history
Start-Sleep 4
$f.WaitForExit(60000) | Out-Null
ffmpeg -y -loglevel error -i "$o\raw.mkv" -c:v libx264 -vf crop=1088:720:0:0 -crf 24 -preset slow -pix_fmt yuv420p -movflags +faststart "$o\demo-windows.mp4"
ffmpeg -y -loglevel error -ss 24 -i "$o\raw.mkv" -vf crop=1088:720:0:0 -frames:v 1 "$o\demo-windows.png"
ffmpeg -y -loglevel error -i "$o\demo-windows.mp4" -vf "fps=8,scale=816:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=128[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" "$o\demo-windows.gif"
Get-Process scion, scionw -ErrorAction SilentlyContinue | Stop-Process -Force
Get-ChildItem $o; exit 0
