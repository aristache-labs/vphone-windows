#!/usr/bin/env python3
"""Start a phone, open a few apps, shut it down, and say whether anything went wrong.

    python tools/smoke.py --vm PHONE_FOLDER [--qemu QEMU.exe] [--safe] [--apps ID,ID] [--out DIR]

By default the installed app starts the phone (vphone.ps1 under %LOCALAPPDATA%\\Programs).
With --qemu, the launcher of this checkout starts it with that emulator instead, which is how a
build is checked before it is packaged. --safe starts the phone in safe mode. Nothing else may be running a phone: the control port is
shared.

It waits for iOS's control service, unlocks the phone and takes a picture of the Home Screen,
then opens each app (Settings and Safari unless --apps says otherwise; any installed app's
bundle ID can be given), waits --seconds, takes a picture, checks the app is still running and
reads the frame rate the emulator reports. Then it shuts iOS down from inside and reads the
emulator's log (qemu.err.log in the phone folder).

It fails on: no answer from iOS within --boot-timeout, an app that does not open or has ended
by the time of its picture, a crash record or a refused object in the log, or an emulator that
is still running two minutes after the shutdown (it is then ended). Writes report.json,
report.md and the pictures to --out, prints the report, and exits 1 on a failure.
"""
import argparse
import contextlib
import io
import datetime
import json
import os
import re
import statistics
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, '..', 'app'))
import vphoned  # noqa: E402
try:
    import _win as _w  # noqa: E402
except (ImportError, OSError, RuntimeError):
    _w = None

REPO = os.path.normpath(os.path.join(HERE, '..'))
INSTALLED = os.path.join(os.environ.get('LOCALAPPDATA', ''), 'Programs', 'vphone-windows', 'vphone.ps1')
QEMU = 'qemu-system-aarch64.exe'
STATS = re.compile(r'reims-vgpu stats: port 0: guest ([0-9.]+)/s')


def emulators():
    """Process IDs of every running emulator."""
    if _w is not None:
        return set(_w.processes())
    out = subprocess.run(['tasklist', '/FI', 'IMAGENAME eq ' + QEMU, '/FO', 'CSV', '/NH'],
                         capture_output=True, text=True).stdout
    return {int(line.split('","')[1]) for line in out.splitlines() if line.startswith('"' + QEMU)}


def call(method, params=None, timeout=30):
    """One request to iOS's control service; None when it does not answer."""
    try:
        return vphoned.rpc(method, params or {}, timeout=timeout)
    except (RuntimeError, OSError, SystemExit):
        return None


def picture(path):
    try:
        # The client prints the picture's description; the report says what matters.
        with contextlib.redirect_stdout(io.TextIOWrapper(io.BytesIO())):
            vphoned.main(['screenshot', path])
        return os.path.exists(path)
    except (RuntimeError, OSError, SystemExit):
        return False


def alive(pid):
    cursor = None
    while True:
        r = call('processes.list', {'cursor': cursor} if cursor else {})
        if r is None:
            return False
        if any(p.get('pid') == pid for p in r.get('processes', [])):
            return True
        cursor = r.get('next_cursor')
        if not cursor:
            return False


def log_lines(path):
    try:
        with open(path, 'rb') as f:
            return f.read().decode('utf-8', 'replace').splitlines()
    except OSError:
        return []


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--vm', required=True, help='the phone folder')
    ap.add_argument('--qemu', help="an emulator to start with this checkout's launcher")
    ap.add_argument('--safe', action='store_true', help='start the phone in safe mode')
    ap.add_argument('--apps', default='com.apple.Preferences,com.apple.mobilesafari',
                    help='bundle IDs to open, comma-separated')
    ap.add_argument('--seconds', type=int, default=15, help='time each app runs before its picture')
    ap.add_argument('--boot-timeout', type=int, default=600)
    ap.add_argument('--out', default=os.path.join(REPO, '_work', 'smoke'))
    a = ap.parse_args()

    vm = os.path.abspath(a.vm)
    if not os.path.isdir(vm):
        sys.exit('no such phone folder: ' + vm)
    if emulators():
        sys.exit('an emulator is already running; shut that phone down first')
    stamp = datetime.datetime.now().strftime('%Y%m%d-%H%M%S')
    out = os.path.join(os.path.abspath(a.out), stamp)
    os.makedirs(out, exist_ok=True)
    launcher = os.path.join(REPO, 'app', 'vphone.ps1') if a.qemu else INSTALLED
    if not os.path.exists(launcher):
        sys.exit('no launcher at %s (install the app, or give --qemu)' % launcher)
    version_file = os.path.join(os.path.dirname(launcher), 'VERSION')
    version = None
    if os.path.exists(version_file):
        with open(version_file, encoding='utf-8') as vf:
            version = vf.read().strip()
    rep = {'phone': vm, 'launcher': launcher, 'qemu': a.qemu, 'safe_mode': a.safe,
           'version': version,
           'started': stamp, 'apps': [], 'failures': []}

    args = ['powershell', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', launcher, '-VM', vm]
    if a.qemu:
        args += ['-Qemu', os.path.abspath(a.qemu)]
    if a.safe:
        args += ['-Safe']
    env = dict(os.environ, REIMS_VGPU_STATS='1')
    start = time.time()
    subprocess.Popen(args, env=env, creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0))

    # iOS is up when its control service answers; the Lock Screen may still be settling then.
    up = None
    while time.time() - start < a.boot_timeout:
        if call('screen.unlock', timeout=10) is not None:
            up = time.time() - start
            break
        time.sleep(5)
    ours = emulators()
    rep['emulator_pids'] = sorted(ours)
    if up is None:
        rep['failures'].append('iOS did not answer within %d s' % a.boot_timeout)
    else:
        rep['ios_answered_after_s'] = round(up)
        # A phone's first start prepares iOS's data behind the Apple logo (20 minutes or more) and
        # the window then skips the setup assistant: wait for both before opening apps.
        while time.time() - start < 3 * a.boot_timeout:
            su = call('setup.status', timeout=20) or {}
            if su.get('data_migration_done') and (su.get('setup_done') or not su.get('pending')):
                break
            time.sleep(15)
        else:
            rep['failures'].append('iOS was still preparing its data after %d s' % (3 * a.boot_timeout))
        rep['ready_after_s'] = round(time.time() - start)
        time.sleep(20)
        call('screen.unlock')
        call('input.button', {'name': 'home'})
        time.sleep(3)
        rep['home_picture'] = picture(os.path.join(out, 'home.jpg'))
        log = os.path.join(vm, 'qemu.err.log')
        for bundle in [b.strip() for b in a.apps.split(',') if b.strip()]:
            app = {'bundle_id': bundle}
            seen = len(log_lines(log))
            r = call('apps.launch', {'bundle_id': bundle}, timeout=60)
            if not r or not r.get('pid'):
                app['opened'] = False
                rep['failures'].append(bundle + ' did not open')
            else:
                app['opened'] = True
                time.sleep(a.seconds)
                app['picture'] = picture(os.path.join(out, bundle + '.jpg'))
                app['running'] = alive(r['pid'])
                if not app['running']:
                    rep['failures'].append(bundle + ' had ended by its picture')
                rates = [float(m.group(1)) for line in log_lines(log)[seen:]
                         for m in [STATS.search(line)] if m]
                if rates:
                    app['frames_per_s_median'] = round(statistics.median(rates), 1)
            rep['apps'].append(app)
            call('input.button', {'name': 'home'})
            time.sleep(2)
        # Shut iOS down from inside, as a user would.
        t = time.time()
        call('system.shutdown', {'force': True})
        while emulators() & ours and time.time() - t < 120:
            time.sleep(2)
        if emulators() & ours:
            rep['failures'].append('the emulator was still running 120 s after the shutdown')
        else:
            rep['shutdown_s'] = round(time.time() - t)
    for pid in emulators() & ours:
        subprocess.run(['taskkill', '/PID', str(pid), '/F'], capture_output=True)

    lines = log_lines(os.path.join(vm, 'qemu.err.log'))
    crashes = [l for l in lines if l.startswith('vphone: crash') or 'crash:' in l]
    # A buffer the import gate keeps out is served from a copy (always so in safe mode): not a fault.
    refused = [l for l in lines if re.search(r'refus', l, re.I) and 'GPU uses a copy' not in l]
    relayed = sorted({m.group(1) for l in lines for m in [re.search(r'relayed \(([a-z0-9-]+)\)', l)] if m})
    devices = sorted({m.group(1) for l in lines for m in [re.search(r'metal2vulkan: the device ([^:]+):', l)] if m})
    rep.update(gpu=devices, crash_lines=len(crashes), refused_lines=len(refused), relayed_kinds=relayed,
               made_without=[l for l in lines if 'made without' in l][:3])
    if crashes:
        rep['failures'].append('%d crash line(s) in the log, first: %s' % (len(crashes), crashes[0][:200]))
    if refused:
        rep['failures'].append('%d refused line(s) in the log, first: %s' % (len(refused), refused[0][:200]))
    rep['result'] = 'FAIL' if rep['failures'] else 'PASS'

    with open(os.path.join(out, 'report.json'), 'w') as f:
        json.dump(rep, f, indent=1)
    md = ['# Smoke test %s: %s' % (stamp, rep['result']), '',
          '- Phone: `%s`; app %s; %s' % (vm, rep['version'] or '?',
                                         'emulator ' + a.qemu if a.qemu else 'installed emulator')
          + ('; safe mode' if a.safe else ''),
          '- GPU: %s' % (', '.join(devices) or 'not named in the log'),
          '- iOS answered after: %s s; ready for apps after: %s s' % (rep.get('ios_answered_after_s', '-'), rep.get('ready_after_s', '-')),
          '- Shutdown from inside iOS took: %s s' % rep.get('shutdown_s', '-'),
          '- Crash lines: %d; refused lines: %d' % (len(crashes), len(refused)),
          '- Passed on, not refused: %s' % (', '.join(relayed) or 'none'), '',
          '| App | Opened | Running at picture | Guest frames/s (median; a still screen sends none) |', '|---|---|---|---|']
    for app in rep['apps']:
        md.append('| %s | %s | %s | %s |' % (app['bundle_id'], app.get('opened'), app.get('running', '-'),
                                             app.get('frames_per_s_median', '-')))
    if rep['failures']:
        md += ['', 'Failures:'] + ['- ' + f for f in rep['failures']]
    with open(os.path.join(out, 'report.md'), 'w') as f:
        f.write('\n'.join(md) + '\n')
    print('\n'.join(md))
    print('\nPictures and report: ' + out)
    return 1 if rep['failures'] else 0


if __name__ == '__main__':
    sys.exit(main())
