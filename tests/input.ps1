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
# the shortcut: registered and heard, and with another program (the same one again) that has it already
function Start-Hot($n) {
  $script:p = Start-Process bin\scion.exe out\tests\hotkey_x86_64 -RedirectStandardOutput "$o\$n.txt" -RedirectStandardError "$o\$n.err" -NoNewWindow -PassThru
  for ($i = 0; $i -lt 100 -and -not (Select-String -Quiet registered "$o\$n.txt"); $i++) { Start-Sleep -Milliseconds 100 }
}
function Heard($n, $what) { $script:p.WaitForExit(15000) | Out-Null; Select-String '\[shortcut\]' "$o\$n.err" | ForEach-Object Line; if (Select-String -Quiet 'hot key 7 down' "$o\$n.txt") { "OK   $what" } else { "FAIL $what"; $script:fail++ } }
Start-Hot one; out\tests\input.exe hotkey; Heard one 'Win+Shift+C'; Stop-Scion
Start-Process out\tests\input.exe take -NoNewWindow; Start-Sleep 1
Start-Hot two; out\tests\input.exe hotkey2; Heard two 'Ctrl+Alt+Shift+C, the other being taken'; Shot taken; Stop-Scion
exit $fail
