#!/usr/bin/env python3
"""`scion update` against a server of our own: the AppImage is replaced by the file GitHub has, and never by another one.
Usage: python3 tests/update.py [bin/scion | bin/scion.exe, which wine runs]"""
import hashlib, http.server, json, os, shutil, subprocess, sys, tempfile, threading
S = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else 'bin/scion')
WIN = S.endswith('.exe')
tmp = tempfile.TemporaryDirectory(); T = tmp.name
new = open(shutil.which('true'), 'rb').read() * 20 if not WIN else open('/usr/lib/x86_64-linux-gnu/wine/x86_64-windows/whoami.exe', 'rb').read() if os.path.exists('/usr/lib/x86_64-linux-gnu/wine/x86_64-windows/whoami.exe') else b'MZ not a program'
suffix = '-windows-x64-setup.exe' if WIN else '-aarch64.AppImage' if os.uname().machine == 'aarch64' else '-x86_64.AppImage'
how = {}
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        v = how.get('version', '99.1.0'); name = 'scion-' + v + suffix; base = 'http://127.0.0.1:%d' % srv.server_port
        if self.path == '/latest':
            digest = hashlib.sha256(new).hexdigest() if how.get('digest', True) else '0' * 64
            body = json.dumps({'tag_name': 'v' + v, 'name': 'Scion ' + v, 'assets': [
                {'name': 'other' + suffix, 'uploader': {'login': 'x'}, 'size': 3, 'digest': 'sha256:' + '1' * 64, 'browser_download_url': base + '/other'},
                {'name': name, 'uploader': {'login': 'x'}, 'size': len(new) + how.get('size', 0), 'digest': 'sha256:' + digest,
                 'browser_download_url': how.get('url', base + '/download/v' + v + '/' + name)}]}, indent=1).encode()
        elif self.path == '/download/v' + v + '/' + name: body = new
        else: self.send_error(404); return
        self.send_response(200); self.send_header('Content-Length', str(len(body))); self.end_headers()
        self.wfile.write(body[:len(body) // 2] if how.get('cut') and self.path != '/latest' else body)
srv = http.server.ThreadingHTTPServer(('127.0.0.1', 0), H); threading.Thread(target=srv.serve_forever, daemon=True).start()
image = os.path.join(T, 'Scion.AppImage')
if WIN: shutil.copy(S, T); S = os.path.join(T, 'scion.exe'); open(os.path.join(T, 'unins000.exe'), 'w').close()
fails = 0
def case(what, want, changed, **h):
    global fails
    how.clear(); how.update(h); open(image, 'wb').write(b'old'); os.chmod(image, 0o755)
    env = dict(os.environ, SCION_UPDATE_TEST='http://127.0.0.1:%d' % srv.server_port, APPIMAGE=image, NO_PROXY='127.0.0.1', WINEDEBUG='-all'); env.pop('http_proxy', None); env.pop('HTTP_PROXY', None)
    r = subprocess.run((['wine'] if WIN else []) + [S, 'update'], env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors='replace', timeout=60)
    ok = want in r.stdout and (WIN or (open(image, 'rb').read() == (new if changed else b'old') and os.access(image, os.X_OK) and not os.path.exists(image + '.part')))
    print(('OK   ' if ok else 'FAIL ') + 'update: ' + what); fails += not ok
    if not ok: print(r.stdout)
case('to a newer release', 'installer is running' if WIN else 'Scion is now 99.1.0', True)
case('not to a file with another SHA-256', 'not the one GitHub has', False, digest=False)
case('not to a file that is longer than it says', 'not the one GitHub has', False, size=-1)
case('not to half a file', 'stopped half way', False, cut=True)
case('not to a file from elsewhere', 'the way you installed it', False, url='http://127.0.0.1:1/x')
case('not to an older release', 'is up to date', False, version='0.0.1')
sys.exit(1 if fails else 0)
