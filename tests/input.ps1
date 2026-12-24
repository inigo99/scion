# The mouse and the keyboard of a person on a real Windows: a double click in Scion's window, and a global shortcut (tests/input.c)
$fail = 0; $o = 'out\input'; New-Item -ItemType Directory -Force $o | Out-Null
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
function Shot($n) { $b = [Windows.Forms.SystemInformation]::VirtualScreen; $i = New-Object Drawing.Bitmap $b.Width, $b.Height; $g = [Drawing.Graphics]::FromImage($i); $g.CopyFromScreen($b.Location, [Drawing.Point]::Empty, $b.Size); $i.Save("$PWD\$o\$n.png") }
function Stop-Scion { Get-Process scion, scionw -ErrorAction SilentlyContinue | Stop-Process -Force; Start-Sleep 1 }
# an app with a window, installed
$a = "$PWD\$o\Controls.app"; New-Item -ItemType Directory -Force "$a\Contents\MacOS" | Out-Null; Copy-Item out\tests\access_x86_64 "$a\Contents\MacOS\Controls"
'<plist version="1.0"><dict><key>CFBundleExecutable</key><string>Controls</string><key>CFBundleName</key><string>Controls</string><key>CFBundleIdentifier</key><string>org.scion.controls</string></dict></plist>' | Set-Content -Encoding ascii "$a\Contents\Info.plist"
bin\scion.exe install $a; New-Item -Force HKCU:\Software\scion\Notices | Out-Null; Set-ItemProperty HKCU:\Software\scion\Notices vulkan '1' -Type String   # (said once: no GPU there)
Start-Process bin\scionw.exe library
out\tests\input.exe dblclick; if ($LASTEXITCODE) { $fail++ }
Shot dblclick; Stop-Scion
# the shortcut: registered and heard
$p = Start-Process bin\scion.exe out\tests\hotkey_x86_64 -RedirectStandardOutput "$o\hotkey.txt" -NoNewWindow -PassThru
for ($i = 0; $i -lt 100 -and -not (Select-String -Quiet registered "$o\hotkey.txt"); $i++) { Start-Sleep -Milliseconds 100 }
out\tests\input.exe hotkey; $p.WaitForExit(15000) | Out-Null; Get-Content "$o\hotkey.txt"
if (Select-String -Quiet 'hot key 7 down' "$o\hotkey.txt") { 'OK   Win+Shift+C' } else { 'FAIL Win+Shift+C'; $fail++ }
Stop-Scion
exit $fail
