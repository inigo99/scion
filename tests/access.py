#!/usr/bin/env python3
"""What a screen reader gets from a window of controls (out/tests/appearance_*, any app): the tree over AT-SPI, as Orca reads it, pressing
a button's action, focus and text events. Runs itself inside a D-Bus session and an X display of its own.
Needs xvfb, dbus, at-spi2-core and python3-gi with Atspi. Usage: python3 tests/access.py [bin/scion]"""
import os, subprocess, sys, time
HERE = os.path.dirname(os.path.abspath(__file__)); S = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else 'bin/scion')
try:
    import gi; gi.require_version('Atspi', '2.0'); from gi.repository import Atspi, GLib
except Exception as e: print('SKIP screen readers:', e); sys.exit(0)
if 'SCION_ACCESS_TEST' not in os.environ:
    os.environ['SCION_ACCESS_TEST'] = '1'; os.environ.pop('AT_SPI_BUS_ADDRESS', None)
    sys.exit(subprocess.call(['xvfb-run', '-a', 'dbus-run-session', '--', sys.executable] + sys.argv, timeout=120))
subprocess.run(['gdbus', 'call', '--session', '-d', 'org.a11y.Bus', '-o', '/org/a11y/bus', '-m', 'org.freedesktop.DBus.Properties.Set', 'org.a11y.Status', 'IsEnabled', '<true>'], stdout=subprocess.DEVNULL)
Atspi.init(); loop = GLib.MainContext.default(); events = []
listener = Atspi.EventListener.new(lambda e: events.append((e.type, e.detail1, e.source.get_name() if e.source else '')))
for t in ('object:state-changed:focused', 'object:state-changed:checked', 'object:text-changed:insert', 'window:activate', 'object:property-change:accessible-value'): listener.register(t)
def spin(s):
    end = time.time() + s
    while time.time() < end: loop.iteration(False) or time.sleep(0.01)
fails = 0
def ok(c, what):
    global fails; fails += not c; print(('OK   ' if c else 'FAIL ') + 'screen readers: ' + what)
def all_of(n, d=0):
    out = [(d, n)]
    for i in range(n.get_child_count()):
        c = n.get_child_at_index(i)
        if c: out += all_of(c, d + 1)
    return out
def find(app, role, name): return next((n for d, n in all_of(app) if n.get_role_name() == role and n.get_name() == name), None)
arch = 'arm64' if os.uname().machine == 'aarch64' else 'x86_64'
for test, checks in (('access', 1), ('swift_desktop', 0)):
    prog = os.path.join(HERE, '../out/tests/%s_%s' % (test, arch))
    if not os.path.exists(prog): continue
    p = subprocess.Popen([S, prog, '60'], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, env=dict(os.environ, SCION_ACCESS_KEEP='1')); app = None; desk = Atspi.get_desktop(0)
    for i in range(100):
        spin(0.2); app = next((desk.get_child_at_index(k) for k in range(desk.get_child_count()) if desk.get_child_at_index(k) and desk.get_child_at_index(k).get_name().startswith(test)), None)
        if app and app.get_child_count() and app.get_child_at_index(0).get_child_count() > 3: break
    if not app: ok(False, test + ' is on the desktop'); p.kill(); continue
    tree = all_of(app)
    if '-v' in sys.argv: print('\n'.join('  ' * d + '%s "%s"' % (n.get_role_name(), n.get_name()) for d, n in tree))
    if checks:
        for role, name in (('frame', 'Controls'), ('label', 'A label'), ('button', 'Press'), ('check box', 'Check'), ('radio button', 'Radio'), ('entry', 'Your name'), ('slider', 'Volume'), ('list item', 'row 1'), ('list', 'Things')):
            n = find(app, role, name) or (role == 'button' and find(app, 'push button', name)); ok(bool(n), '%s "%s"' % (role, name))
        b = find(app, 'button', 'Press') or find(app, 'push button', 'Press'); c = find(app, 'check box', 'Check'); e = find(app, 'entry', 'Your name'); v = find(app, 'slider', 'Volume')
        events.clear(); b.get_action_iface().do_action(0); c.get_action_iface().do_action(0); spin(0.6)
        ok(find(app, 'label', 'pressed 1') is not None, 'pressing a button'); ok(any(t.startswith('object:state-changed:checked') and d for t, d, n in events) and c.get_state_set().contains(Atspi.StateType.CHECKED), 'a check box says that it is on')
        r = b.get_component_iface().get_extents(Atspi.CoordType.SCREEN); f = find(app, 'frame', 'Controls').get_component_iface().get_extents(Atspi.CoordType.SCREEN)
        ok(r.width > 20 and r.height > 10 and f.x <= r.x and r.x + r.width <= f.x + f.width and r.y >= f.y, 'where a button is')
        events.clear(); e.get_component_iface().grab_focus(); spin(0.5); ok(any(t.startswith('object:state-changed:focused') and d for t, d, n in events), 'the focus moves')
        events.clear(); e.get_editable_text_iface().set_text_contents('Íñigo F'); spin(0.5); x = e.get_text_iface()
        ok(x.get_character_count() == 7 and Atspi.Text.get_text(x, 0, -1) == 'Íñigo F' and Atspi.Text.get_text(x, 1, 3) == 'ñi', 'text by character'); ok(any('text-changed:insert' in t for t, d, n in events), 'text that is typed is told')
        w = Atspi.Text.get_string_at_offset(x, 2, Atspi.TextGranularity.WORD); ok(w.content.strip() == 'Íñigo', 'text by word')
        ok(abs(v.get_value_iface().get_current_value() - 0.25) < 1e-6 and v.get_value_iface().get_maximum_value() == 1, 'the value of a slider'); v.get_value_iface().set_current_value(0.5); spin(0.4); ok(abs(v.get_value_iface().get_current_value() - 0.5) < 1e-6, 'setting it')
        ok(find(app, 'entry', 'Secret') is None and any(n.get_role_name() == 'password text' and 'hush' not in (Atspi.Text.get_text(n.get_text_iface(), 0, -1)) for d, n in all_of(app)), 'a password is not read')
    else:
        names = {(n.get_role_name(), n.get_name()) for d, n in tree}; more = next((n for d, n in tree if 'button' in n.get_role_name() and 'More' in n.get_name()), None)
        ok(('label', 'Left') in names and more and any(r == 'progress bar' for r, n in names), 'a SwiftUI window'); ok(any(n == 'Favourite' for r, n in names) and not any('Secret' in n for r, n in names), 'accessibilityLabel and accessibilityHidden')
        if more: more.get_action_iface().do_action(0); spin(0.6); ok(find(app, 'label', 'Hidden') is not None, 'pressing a SwiftUI button')
    p.kill(); p.wait(); spin(0.3)
sys.exit(1 if fails else 0)
