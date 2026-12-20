#!/usr/bin/env python3
"""Install an .ipa, open it, and report whether it stays alive and what it draws.

    python tools/try-app.py APP.ipa [--seconds 60] [--tap X,Y ...] [--out DIR] [--bundle ID]

Writes screenshots (start, middle, end) and a JSON result next to them. Taps are in
fractions of the picture as the app shows it (0.5,0.5 is the centre; 0,0 is the top left
of a landscape picture too) and are sent ten seconds after launch. The phone dims and locks
after about a minute without a touch unless the app keeps it awake, so a late screenshot
can be dark.
"""
import argparse, json, os, re, sys, time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'app'))
import vphoned


def tap(x, y):
    vphoned.rpc('input.touch_sequence', {'events': [
        {'phase': 'down', 'x': x, 'y': y, 'delay_ms': 0},
        {'phase': 'up', 'x': x, 'y': y, 'delay_ms': 80}]})


def landscape():
    """Whether the picture is wider than high now."""
    try:
        r = vphoned.rpc('screen.screenshot', {})
        return r.get('width', 0) > r.get('height', 0)
    except (RuntimeError, SystemExit):
        return False


def process(pid):
    cursor = None
    while True:
        r = vphoned.rpc('processes.list', {'cursor': cursor} if cursor else {})
        for p in r.get('processes', []):
            if p['pid'] == pid:
                return p
        cursor = r.get('next_cursor')
        if not cursor:
            return None


def shot(path):
    try:
        vphoned.main(['screenshot', path])
    except (RuntimeError, SystemExit):
        pass


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('ipa')
    ap.add_argument('--seconds', type=int, default=60)
    ap.add_argument('--tap', action='append', default=[])
    ap.add_argument('--out', default='.')
    ap.add_argument('--bundle')
    a = ap.parse_args()
    name = os.path.splitext(os.path.basename(a.ipa))[0]
    os.makedirs(a.out, exist_ok=True)
    res = {'ipa': os.path.basename(a.ipa), 'size': os.path.getsize(a.ipa)}

    guest = '/var/root/Library/Caches/' + os.path.basename(a.ipa)
    t = time.time()
    vphoned.put(a.ipa, guest)
    try:
        r = vphoned.rpc('apps.install', {'path': guest}, timeout=900)
    except RuntimeError as e:
        res.update(installs=False, error=str(e))
        print(json.dumps(res, indent=1)); return 1
    res['install_seconds'] = round(time.time() - t, 1)
    m = re.search(r'Installed (\S+) as', r.get('msg', ''))
    bundle = a.bundle or (m.group(1) if m else None)
    res.update(installs=True, bundle_id=bundle)
    info = vphoned.rpc('apps.info', {'bundle_id': bundle})
    res.update(version=info.get('build'), encrypted=info.get('encrypted'))

    try:
        vphoned.rpc('screen.unlock', {}, timeout=30); time.sleep(2)
    except (RuntimeError, SystemExit, OSError):
        pass
    try:
        r = vphoned.rpc('apps.launch', {'bundle_id': bundle})
    except RuntimeError as e:
        res.update(starts=False, error=str(e))
        print(json.dumps(res, indent=1)); return 1
    pid = r.get('pid')
    res.update(starts=True, pid=pid)
    start = time.time()
    samples = []
    marks = {10: 'a', a.seconds // 2: 'b', a.seconds: 'c'}
    tapped = False
    for sec in range(1, a.seconds + 1):
        time.sleep(max(0, start + sec - time.time()))
        if sec == 10 and a.tap and not tapped:
            # The control service takes touches in the phone's upright coordinates.
            turned = landscape()
            for xy in a.tap:
                x, y = (float(v) for v in xy.split(','))
                if turned:
                    x, y = 1 - y, x
                tap(x, y); time.sleep(1.5)
            tapped = True
        if sec % 5 == 0:
            p = process(pid)
            samples.append((sec, p['cpu_seconds'] if p else None, p['footprint_bytes'] if p else None))
            if not p:
                res['died_after_seconds'] = sec
                break
        if sec in marks:
            shot(os.path.join(a.out, '%s-%s.jpg' % (name, marks[sec])))
    alive = [s for s in samples if s[1] is not None]
    res['alive_at_end'] = bool(samples) and samples[-1][1] is not None
    if len(alive) >= 2:
        res['guest_cpus_used'] = round((alive[-1][1] - alive[0][1]) / (alive[-1][0] - alive[0][0]), 2)
        res['memory_mb'] = round(alive[-1][2] / 1048576)
    with open(os.path.join(a.out, name + '.json'), 'w') as jf:
        json.dump(res, jf, indent=1)
    print(json.dumps(res, indent=1))
    return 0


if __name__ == '__main__':
    sys.exit(main())
