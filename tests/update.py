#!/usr/bin/env python3
"""`scion update` and `scion update apps` against a server of our own: the AppImage is replaced by the file GitHub has, and never by another one.
Usage: python3 tests/update.py [bin/scion | bin/scion.exe, which wine runs]"""
import base64, hashlib, http.server, io, json, os, plistlib, re, shutil, subprocess, sys, tempfile, threading, zipfile
S = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else 'bin/scion')
WIN = S.endswith('.exe')
tmp = tempfile.TemporaryDirectory(); T = tmp.name
new = open(shutil.which('true'), 'rb').read() * 20 if not WIN else open('/usr/lib/x86_64-linux-gnu/wine/x86_64-windows/whoami.exe', 'rb').read() if os.path.exists('/usr/lib/x86_64-linux-gnu/wine/x86_64-windows/whoami.exe') else b'MZ not a program'
suffix = '-windows-x64-setup.exe' if WIN else '-aarch64.AppImage' if os.uname().machine == 'aarch64' else '-x86_64.AppImage'
how = {}; web = {}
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
        elif self.path in web: body = web[self.path]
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

# ---- the apps: https://host/path is asked from this server, as /host/path
program = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'out', 'tests', 'hello_' + ('arm64' if os.uname().machine == 'aarch64' else 'x86_64')), 'rb').read()
key = os.path.join(T, 'key.pem'); subprocess.run(['openssl', 'genpkey', '-algorithm', 'ed25519', '-out', key], check=True)
public = subprocess.run(['openssl', 'pkey', '-in', key, '-pubout', '-outform', 'DER'], check=True, stdout=subprocess.PIPE).stdout[-32:]
def sign(data):
    p = os.path.join(T, 'signed'); open(p, 'wb').write(data)
    return base64.b64encode(subprocess.run(['openssl', 'pkeyutl', '-sign', '-rawin', '-inkey', key, '-in', p], check=True, stdout=subprocess.PIPE).stdout).decode()
def app(id, version, **more):   # an App.app, zipped
    z = io.BytesIO(); name = id.split('.')[-1]
    with zipfile.ZipFile(z, 'w') as f:
        f.writestr(name + '.app/Contents/Info.plist', plistlib.dumps(dict({'CFBundleIdentifier': id, 'CFBundleName': name, 'CFBundleExecutable': name, 'CFBundleShortVersionString': version, 'CFBundleVersion': version}, **more)))
        i = zipfile.ZipInfo(name + '.app/Contents/MacOS/' + name); i.external_attr = 0o755 << 16; f.writestr(i, program)
    return z.getvalue()
def feed(url, version, signature='', extra='', more=''):
    return ('<?xml version="1.0"?><rss><channel><title>x</title><!-- <item><enclosure url="https://evil.test/99.zip" sparkle:version="99"/></item> --><item><title>old</title><enclosure url="https://f.test/old.zip" sparkle:version="0.9"/></item><item>'
            '<description><![CDATA[<item><enclosure url="https://evil.test/98.zip" sparkle:version="98"/></item>]]></description>%s<sparkle:version>%s</sparkle:version><enclosure length="0" url="%s" %s/></item>%s</channel></rss>' % (extra, version, url, 'sparkle:edSignature="%s"' % signature if signature else '', more)).encode()
def release(repo, tag, name, data, digest=None):
    return json.dumps({'tag_name': tag, 'name': tag, 'assets': [{'name': n, 'uploader': {'login': 'x'}, 'size': len(d), 'digest': 'sha256:' + (digest or hashlib.sha256(d).hexdigest()),
        'browser_download_url': 'https://github.com/%s/releases/download/%s/%s' % (repo, tag, n)} for n, d in (('x-dSYM.zip', b'no'), (name, data), ('source.tar.gz', b'no'))]}, indent=1).encode()
if WIN: env0 = {'WINEPREFIX': os.environ.get('WINEPREFIX', '')} if os.environ.get('WINEPREFIX') else {}
else: env0 = {'XDG_DATA_HOME': os.path.join(T, 'data'), 'XDG_CONFIG_HOME': os.path.join(T, 'config')}
def scion(*a):
    env = dict(os.environ, SCION_UPDATE_TEST='http://127.0.0.1:%d' % srv.server_port, NO_PROXY='127.0.0.1', WINEDEBUG='-all', **env0); [env.pop(k, None) for k in ('http_proxy', 'HTTP_PROXY', 'APPIMAGE')]
    r = subprocess.run((['wine'] if WIN else []) + [S, *a], env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors='replace', timeout=90); return r.stdout.replace('\r', '')
def apps(what, id, old, want, after, **pages):
    global fails
    web.clear(); web.update({'/' + k.replace('__', '/'): v for k, v in pages.pop('web').items()}); p = os.path.join(T, 'first.zip'); open(p, 'wb').write(old); inst = scion('install', p)
    said = scion('update', 'apps', id); now = re.search(r'(?m)^%s ([\d.]+): ' % id.split('.')[-1], scion('update', 'apps')); ok = want in said and now and now.group(1) == after
    if ok and after != '1.0':   # and back
        back = scion('update', 'apps', 'back', id); now = re.search(r'(?m)^%s ([\d.]+): ' % id.split('.')[-1], scion('update', 'apps')); ok = 'is 1.0 again' in back and now and now.group(1) == '1.0'; said += back
    scion('uninstall', id); print(('OK   ' if ok else 'FAIL ') + 'apps: ' + what); fails += not ok
    if not ok: print(inst, said, now)
F = 'https://f.test/feed.xml'; K = base64.b64encode(public).decode(); two = app('t.scion.Two', '2.0', SUFeedURL=F, SUPublicEDKey=K); signed = app('t.scion.Two', '1.0', SUFeedURL=F, SUPublicEDKey=K); plain = app('t.scion.Two', '1.0', SUFeedURL=F)
apps('signed by its author', 't.scion.Two', signed, 'signed by its author', '2.0', web={'f.test/feed.xml': feed('https://f.test/two.zip', '2.0', sign(two)), 'f.test/two.zip': two})
apps('not with a signature of something else', 't.scion.Two', signed, 'not signed by the app\'s author', '1.0', web={'f.test/feed.xml': feed('https://f.test/two.zip', '2.0', sign(two + b' ')), 'f.test/two.zip': two})
apps('not without the signature that it should have', 't.scion.Two', signed, 'it is left out', '1.0', web={'f.test/feed.xml': feed('https://f.test/two.zip', '2.0'), 'f.test/two.zip': two})
apps('without anything to check it with, and it says so', 't.scion.Two', plain, 'gives nothing to check', '2.0', web={'f.test/feed.xml': feed('https://f.test/two.zip', '2.0'), 'f.test/two.zip': two})
G = 'github.com/o/r/releases/download/v2.0/two.zip'
apps('in a GitHub release, by its SHA-256', 't.scion.Two', plain, 'checked with GitHub', '2.0', web={'f.test/feed.xml': feed('https://' + G, '2.0'), G: two, 'api.github.com/repos/o/r/releases/tags/v2.0': release('o/r', 'v2.0', 'two.zip', two)})
apps('not with another SHA-256', 't.scion.Two', plain, 'not the one GitHub has', '1.0', web={'f.test/feed.xml': feed('https://' + G, '2.0'), G: two, 'api.github.com/repos/o/r/releases/tags/v2.0': release('o/r', 'v2.0', 'two.zip', two, '0' * 64)})
apps('not another app', 't.scion.Two', plain, 'is another app', '1.0', web={'f.test/feed.xml': feed('https://f.test/two.zip', '2.0'), 'f.test/two.zip': app('t.scion.Other', '2.0')})
apps('not an older one than it says', 't.scion.Two', plain, 'has an older version', '1.0', web={'f.test/feed.xml': feed('https://f.test/two.zip', '2.0'), 'f.test/two.zip': app('t.scion.Two', '0.9')})
apps('not one for a newer macOS', 't.scion.Two', plain, 'asks for macOS 26.0', '1.0', web={'f.test/feed.xml': feed('https://f.test/two.zip', '2.0'), 'f.test/two.zip': app('t.scion.Two', '2.0', LSMinimumSystemVersion='26.0')})
beta = '<item><sparkle:channel>beta</sparkle:channel><enclosure url="https://f.test/b.zip" sparkle:version="3.0"/></item><item><sparkle:minimumSystemVersion>26.0</sparkle:minimumSystemVersion><enclosure url="https://f.test/n.zip" sparkle:version="4.0"/></item>'
apps('nor offers betas, or what asks for a newer macOS', 't.scion.Two', plain, '2.0 is out', '2.0', web={'f.test/feed.xml': feed('https://f.test/two.zip', '2.0', more=beta), 'f.test/two.zip': two})
long = app('t.scion.Two', '1.0', SUFeedURL=F, CFBundleVersion='20261224100000')
apps('build numbers that are a date', 't.scion.Two', long, '2.0 is out', '2.0', web={'f.test/feed.xml': feed('https://f.test/two.zip', '20261224100001', extra='<sparkle:shortVersionString>2.0</sparkle:shortVersionString>'), 'f.test/two.zip': two})
apps('no answer', 't.scion.Two', plain, 'could not reach', '1.0', web={})
apps('nothing newer', 't.scion.Two', plain, 'up to date', '1.0', web={'f.test/feed.xml': feed('https://f.test/two.zip', '1.0')})
apps('an app that does not say where', 't.scion.Two', app('t.scion.Two', '1.0'), 'does not say where', '1.0', web={})
R = 'newmarcel/KeepingYouAwake'; kya = app('info.marcel-dierkes.KeepingYouAwake', '2.0')
apps('from its GitHub repository', 'info.marcel-dierkes.KeepingYouAwake', app('info.marcel-dierkes.KeepingYouAwake', '1.0'), 'checked with GitHub', '2.0',
     web={'api.github.com/repos/' + R + '/releases/latest': release(R, 'v2.0', 'KeepingYouAwake-2.0.zip', kya), 'github.com/' + R + '/releases/download/v2.0/KeepingYouAwake-2.0.zip': kya})
# ---- scion get (catalog.h): an app comes from its author's address, and only the very file that was tried
def get(what, name, want, web_=None):
    global fails
    web.clear(); web.update({'/' + k: v for k, v in (web_ or {}).items()}); data = os.path.join(T, 'get'); shutil.rmtree(data, ignore_errors=True)
    env = dict(os.environ, SCION_UPDATE_TEST='http://127.0.0.1:%d' % srv.server_port, NO_PROXY='127.0.0.1', WINEDEBUG='-all', XDG_DATA_HOME=data); env.pop('http_proxy', None); env.pop('HTTP_PROXY', None)
    r = subprocess.run((['wine'] if WIN else []) + [S, 'get'] + ([name] if name else []), env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors='replace', timeout=60)
    ok = want in r.stdout and 'installed (' not in r.stdout; print(('OK   ' if ok else 'FAIL ') + 'get: ' + what); fails += not ok
    if not ok: print(r.stdout)
get('the list', '', 'Hex Fiend')
get('not an app that is not in it', 'nope', 'is not in the list')
get('not another file', 'maccy', 'is not the one', {'github.com/p0deje/Maccy/releases/download/2.8.0/Maccy.app.zip': app('org.p0deje.Maccy', '2.8.0')})
get('no answer', 'hex fiend', 'scion: Hex Fiend:', {})
left = [d for d, _, f in os.walk(os.path.join(T, 'data', 'scion-apps')) if '.scion-ok' in f] if not WIN else []
print('OK   apps: nothing is left behind' if not left else 'FAIL apps: left behind: %s' % left); fails += bool(left)
sys.exit(1 if fails else 0)
