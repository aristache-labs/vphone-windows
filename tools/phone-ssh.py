"""Reach a jailbroken phone's ssh server from this PC.

    python tools/phone-ssh.py [--root] [--port 2222] [--key PATH] [--qmp 4455]

Needs a running phone with Phone > Jailbreak > Install Irisin... done and, in Irisin, the
OwnGoal Bootstrap for vphone package installed (it brings openssh-server). Then:

1. It asks the emulator, over its QMP port, to forward 127.0.0.1:PORT on this PC to the phone's
   port 22. QEMU's user network keeps this until the emulator stops, so run it after each start.
2. It makes an ed25519 key for this purpose if there is none (default
   %USERPROFILE%\\.ssh\\vphone_ed25519) and puts its public half into the authorized_keys of the
   phone's `mobile` user (with --root, of `root`), through the control service. The bootstrap
   gives neither a password, so a key is the way in.
3. It reads the phone's SSH host key through the control service and writes it to
   %USERPROFILE%\\.ssh\\vphone_known_hosts, so ssh checks it strictly. A new bootstrap makes new
   host keys; the entry is rewritten each time.
4. It prints the ssh command.

`root` can run apt; `sudo` as `mobile` asks for a password that does not exist.

Nothing leaves this PC: the forward listens on 127.0.0.1 only.
"""
import argparse, json, os, re, socket, subprocess, sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'app'))
import vphoned  # noqa: E402


class Qmp:
    """The emulator's QMP port, for human monitor commands."""

    def __init__(self, port):
        self.s = socket.create_connection(('127.0.0.1', port), timeout=10)
        self.f = self.s.makefile('rw')
        self._reply()
        self._send({'execute': 'qmp_capabilities'})

    def _reply(self):
        while True:
            line = self.f.readline()
            if not line:
                raise SystemExit('the emulator closed its QMP port')
            m = json.loads(line)
            if 'event' not in m:
                return m

    def _send(self, msg):
        self.f.write(json.dumps(msg) + '\n')
        self.f.flush()
        return self._reply()

    def hmp(self, line):
        return self._send({'execute': 'human-monitor-command', 'arguments': {'command-line': line}}).get('return', '')

    def close(self):
        try:
            self.f.close()
        finally:
            self.s.close()


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--port', type=int, default=2222, help='port on this PC (127.0.0.1 only)')
    ap.add_argument('--qmp', type=int, default=4455, help="the emulator's QMP port (vphone.ps1 -Qmp)")
    ap.add_argument('--key', default=os.path.join(os.path.expanduser('~'), '.ssh', 'vphone_ed25519'))
    ap.add_argument('--root', action='store_true', help='log in as root instead of mobile')
    a = ap.parse_args()

    found = vphoned.rpc('bootstrap.inspect', {})
    roots = found.get('roots') or []
    if not found.get('installed') or not roots:
        sys.exit('No jailbreak on this phone: use Phone > Jailbreak > Install Irisin... first.')
    user, owner = ('root', '0:0') if a.root else ('mobile', '501:501')
    home = roots[0] + '/var/' + user

    q = Qmp(a.qmp)
    net = re.search(r'#net\d+', q.hmp('info network'))
    if not net:
        sys.exit("The emulator's user network was not found.")
    if re.search(r'HOST_FORWARD\]\s+\S+\s+127\.0\.0\.1\s+%d\s' % a.port, q.hmp('info usernet')):
        state = 'already forwarded'
    else:
        r = q.hmp('hostfwd_add %s tcp:127.0.0.1:%d-10.0.2.15:22' % (net.group(0), a.port)).strip()
        if r:
            sys.exit('The forward was refused: ' + r)
        state = 'forwarded'
    q.close()
    print('127.0.0.1:%d -> phone port 22: %s' % (a.port, state))

    if not os.path.exists(a.key):
        os.makedirs(os.path.dirname(a.key), exist_ok=True)
        subprocess.run(['ssh-keygen', '-q', '-t', 'ed25519', '-N', '', '-C', 'vphone', '-f', a.key], check=True)
        print('made the key', a.key)
    with open(a.key + '.pub') as kf:
        pub = kf.read().strip()
    d = home + '/.ssh'
    keys = d + '/authorized_keys'
    try:
        have = vphoned.rpc('files.read', {'path': keys}).get('content', '')
    except (RuntimeError, SystemExit):
        have = ''
    if pub not in have:
        vphoned.rpc('files.mkdir', {'path': d})
        vphoned.rpc('files.write', {'path': keys, 'content': (have.rstrip('\n') + '\n' if have.strip() else '') + pub + '\n'})
    for p, mode in ((d, '700'), (keys, '600')):
        vphoned.rpc('files.chown', {'path': p, 'owner': owner})
        vphoned.rpc('files.chmod', {'path': p, 'mode': mode})
    print('the key is in the phone\'s %s' % keys)

    host_key = ''
    for kind in ('ed25519', 'ecdsa', 'rsa'):
        try:
            host_key = vphoned.rpc('files.read', {'path': roots[0] + '/etc/ssh/ssh_host_%s_key.pub' % kind}).get('content', '').strip()
        except (RuntimeError, SystemExit):
            pass
        if host_key:
            break
    if not host_key:
        sys.exit("The phone's SSH host key was not found: is OwnGoal Bootstrap for vphone installed in Irisin?")
    alias = 'vphone-port%d' % a.port
    known = os.path.join(os.path.dirname(a.key), 'vphone_known_hosts')
    lines = []
    if os.path.exists(known):
        with open(known) as kh:
            lines = [l for l in kh.read().splitlines() if l and not l.startswith(alias + ' ')]
    lines.append('%s %s' % (alias, ' '.join(host_key.split()[:2])))
    with open(known, 'w') as kh:
        kh.write('\n'.join(lines) + '\n')
    print("the phone's host key is in %s" % known)
    print()
    print('ssh -i "%s" -p %d -o HostKeyAlias=%s -o "UserKnownHostsFile=%s" %s@127.0.0.1' % (a.key, a.port, alias, known, user))


if __name__ == '__main__':
    main()
