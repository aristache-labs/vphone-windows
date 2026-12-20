#!/usr/bin/env python3
"""Talk to vphoned, the control daemon inside the iPhone, from Windows.

QEMU's virtio-vsock-user-pci device listens on a local TCP port (4456 by
default). Each connection starts with "CONNECT <guest port>\\n"; QEMU answers
"OK <n>\\n" and then relays bytes to the guest. vphoned speaks HTTP/1.1 on
guest port 1339, one request per connection.

    vphoned.py health
    vphoned.py methods
    vphoned.py button home|power|volume-up|volume-down|mute|wake
    vphoned.py unlock
    vphoned.py clock                 # set the guest clock from this PC
    vphoned.py shutdown
    vphoned.py location 37.33 -122.03
    vphoned.py screenshot out.jpg
    vphoned.py top [seconds]         # busiest guest processes
    vphoned.py services trimmed|none [--allow LABEL ...] [--no-weather]
                                    # apply at next boot; keep Weather by default
    vphoned.py install APP.ipa [--launch BUNDLE_ID]
    vphoned.py apps
    vphoned.py uninstall BUNDLE_ID
    vphoned.py put LOCAL GUEST_PATH
    vphoned.py get GUEST_PATH LOCAL
    vphoned.py rpc <method> ['<json params>']
"""
import argparse
import base64
import json
import os
import socket
import sys
import time
from urllib.parse import quote

PORT = int(os.environ.get("VPHONE_VSOCK_PORT", "4456"))
GUEST_PORT = 1339


def rpc_error(message):
    if "force_required" in message:
        message += ("\nThis action requires confirmation. Confirm the action before repeating "
                    "the RPC with force: true; it has not been retried automatically.")
    return RuntimeError(message)


def connect(timeout):
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    s.settimeout(timeout)
    try:
        s.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        s.connect(("127.0.0.1", PORT))
        s.sendall(b"CONNECT %d\n" % GUEST_PORT)
        line = bytearray()
        while True:
            c = s.recv(4096)
            if not c:
                raise ConnectionError("the guest did not accept the connection (is vphoned up yet?)")
            line.extend(c)
            nl = line.find(b"\n")
            if nl >= 0:
                if nl + 1 > 65536:
                    raise RuntimeError("bridge reply too large")
                break
            if len(line) > 65536:
                raise RuntimeError("bridge reply too large")
        if not line.startswith(b"OK"):
            raise ConnectionError("bridge said: %r" % bytes(line[:nl + 1]))
        return s
    except Exception:
        s.close()
        raise


def response(s, target=None):
    # The bridge stays open after replying, so Content-Length is mandatory.
    head = bytearray()
    chunk_size = 65536 if target is not None else 8192
    search_from = 0
    while True:
        c = s.recv(chunk_size)
        if not c:
            raise RuntimeError("incomplete HTTP headers")
        head.extend(c)
        sep = head.find(b"\r\n\r\n", search_from)
        if sep >= 0:
            if sep + 4 > 65536:
                raise RuntimeError("HTTP headers too large")
            break
        if len(head) > 65536:
            raise RuntimeError("HTTP headers too large")
        search_from = max(0, len(head) - 3)
    lines = bytes(head[:sep]).split(b"\r\n")
    status = int(lines[0].split(b" ", 2)[1])
    lengths = [l.split(b":", 1)[1] for l in lines if l.lower().startswith(b"content-length:")]
    if len(lengths) != 1 or not lengths[0].strip().isdigit():
        raise RuntimeError("missing or invalid Content-Length")
    total = int(lengths[0])
    extra = memoryview(head)[sep + 4:]
    take = min(len(extra), total)
    left = total - take
    if target is not None and 200 <= status < 300:
        if take:
            target.write(extra[:take])
        if left:
            buf = bytearray(min(left, 1024 * 1024))
            mv = memoryview(buf)
            while left:
                n = s.recv_into(mv[:min(left, len(buf))])
                if not n:
                    raise RuntimeError("incomplete HTTP body")
                target.write(mv[:n])
                left -= n
        return status, b""
    if left == 0:
        data = bytes(extra[:take])
    elif total <= 64 * 1024 * 1024:
        data = bytearray(total)
        mv = memoryview(data)
        if take:
            mv[:take] = extra[:take]
        pos = take
        while left:
            n = s.recv_into(mv[pos:pos + left])
            if not n:
                raise RuntimeError("incomplete HTTP body")
            pos += n
            left -= n
    else:
        data = bytearray(extra[:take])
        while left:
            chunk = s.recv(min(left, 1024 * 1024))
            if not chunk:
                raise RuntimeError("incomplete HTTP body")
            left -= len(chunk)
            data.extend(chunk)
    if not 200 <= status < 300:
        raise rpc_error("HTTP %d: %s" % (status, data.decode(errors="replace")))
    try:
        return status, json.loads(data)
    except ValueError:
        return status, data if isinstance(data, bytes) else bytes(data)


def http(method, path, body=None, timeout=40):
    with connect(timeout) as s:
        head = "%s %s HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n" % (method, path)
        data = b""
        if body is not None:
            data = json.dumps(body, separators=(",", ":")).encode()
            head += "Content-Type: application/json\r\nContent-Length: %d\r\n" % len(data)
        # No half-close: vphoned drops a connection whose write side is shut.
        s.sendall(head.encode() + b"\r\n" + data)
        return response(s)


def content_path(path):
    return "/v1/files/content?path=" + quote(path, safe="")


def put(local, guest):
    with open(local, "rb") as source, connect(120) as s:
        size = os.fstat(source.fileno()).st_size
        head = ("PUT %s HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n"
                "Content-Type: application/octet-stream\r\nContent-Length: %d\r\n\r\n") % (content_path(guest), size)
        s.sendall(head.encode())
        sent, last = 0, time.monotonic()
        buf = bytearray(min(1024 * 1024, max(4096, size)))
        mv = memoryview(buf)
        while sent < size:
            n = source.readinto(mv[:min(len(buf), size - sent)])
            if not n:
                raise RuntimeError("upload file changed while reading")
            s.sendall(mv[:n])
            sent += n
            now = time.monotonic()
            if now - last >= 1:
                print("Uploaded %d / %d bytes" % (sent, size), file=sys.stderr)
                last = now
        print("Uploaded %d / %d bytes" % (sent, size), file=sys.stderr)
        return response(s)[1]


def get(guest, local):
    # Write beside the target and move it into place only when the whole body has arrived, so a
    # refused or cut-short download leaves an existing file as it was.
    part = local + ".part"
    try:
        with connect(120) as s, open(part, "wb") as target:
            s.sendall(("GET %s HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n" % content_path(guest)).encode())
            response(s, target)
        os.replace(part, local)
    except BaseException:
        try:
            os.remove(part)
        except OSError:
            pass
        raise
    return {"saved": local}


def rpc(method, params=None, timeout=40):
    status, r = http("POST", "/v1/rpc", {"method": method, "params": params or {}, "id": 1}, timeout)
    if not isinstance(r, dict):
        raise RuntimeError("HTTP %d: %r" % (status, r))
    if "error" in r:
        raise rpc_error("%s: %s" % (method, json.dumps(r["error"])))
    return r.get("result", r)


def top(seconds):
    def snap():
        out, cursor = {}, None
        while True:
            p = {"limit": 500}
            if cursor:
                p["cursor"] = cursor
            r = rpc("processes.list", p)
            for x in r.get("processes", []):
                out[x["pid"]] = x
            cursor = r.get("next_cursor") or r.get("cursor")
            if not cursor:
                return out
    a = snap(); t0 = time.time(); time.sleep(seconds); b = snap(); dt = time.time() - t0
    rows = []
    for pid, x in b.items():
        if pid in a:
            rows.append(((x.get("cpu_seconds", 0) - a[pid].get("cpu_seconds", 0)) / dt * 100, x.get("name", "?"), pid))
    rows.sort(reverse=True)
    print("guest CPU over %.1f s (100 = one core)" % dt)
    for pct, name, pid in rows[:15]:
        print("%6.1f  %-32s %d" % (pct, name, pid))
    print("%6.1f  total" % sum(r[0] for r in rows))


def main(a):
    if not a:
        print(__doc__); return 2
    c = a[0]
    if c == "health":
        out = http("GET", "/v1/health")[1]
    elif c == "methods":
        out = [m["name"] for m in rpc("methods.list")["methods"]]
    elif c == "button" and a[1] == "mute":
        # The ring/silent switch: each press switches Silent Mode (iOS refuses vphoned's "mute").
        rpc("input.hid", {"page": 11, "usage": 45, "down": True})
        time.sleep(0.1)
        out = rpc("input.hid", {"page": 11, "usage": 45, "down": False})
    elif c == "button":
        out = rpc("input.button", {"name": a[1]})
    elif c == "unlock":
        out = rpc("screen.unlock", {})
    elif c == "clock":
        out = rpc("time.clock", {"time": time.time()})
    elif c == "shutdown":
        out = rpc("system.shutdown", {"force": True})
    elif c == "location":
        rpc("location.services", {"enabled": True})
        # Just after Location Services are turned on, iOS can still answer that they are off.
        for attempt in range(5):
            try:
                out = rpc("location.set", {"latitude": float(a[1]), "longitude": float(a[2])})
                break
            except RuntimeError:
                if attempt == 4:
                    raise
                time.sleep(2)
    elif c == "screenshot":
        r = rpc("screen.screenshot", {})
        with open(a[1], "wb") as f:
            f.write(base64.b64decode(r["data"]))
        out = {k: v for k, v in r.items() if k != "data"}
    elif c == "top":
        top(float(a[1]) if len(a) > 1 else 5); return 0
    elif c == "services":
        parser = argparse.ArgumentParser(prog="vphoned.py services")
        parser.add_argument("profile", choices=["trimmed", "none"])
        parser.add_argument("--allow", nargs="*", action="extend", default=[], metavar="LABEL")
        parser.add_argument("--no-weather", action="store_true")
        args = parser.parse_args(a[1:])
        allow = ["com.apple.generativeexperiencesd"]
        if not args.no_weather:
            allow.append("com.apple.weatherd")
        allow = list(dict.fromkeys(allow + args.allow))
        result = rpc("services.profile.apply",
                     {"profile": args.profile, "allow": allow, "force": True}, timeout=180)
        failed = result.get("failed") or []
        print("service profile %s: %d daemons disabled, %d kept, %d enabled, %d failed" % (
            args.profile, len(result.get("disabled") or []), len(result.get("allowed") or []),
            len(result.get("enabled") or []), len(failed)))
        for failure in failed:
            print("  failed: %s" % failure, file=sys.stderr)
        print("Takes effect at the guest's next boot.")
        return 1 if failed else 0
    elif c == "install":
        parser = argparse.ArgumentParser(prog="vphoned.py install")
        parser.add_argument("ipa")
        parser.add_argument("--launch", metavar="BUNDLE_ID")
        args = parser.parse_args(a[1:])
        if not args.ipa.lower().endswith(".ipa"):
            raise RuntimeError("expected an .ipa file")
        guest = "/var/root/Library/Caches/" + os.path.basename(args.ipa)
        put(args.ipa, guest)
        out = rpc("apps.install", {"path": guest}, timeout=600)
        sys.stdout.buffer.write(json.dumps(out, indent=1, ensure_ascii=False).encode() + b"\n")
        if args.launch:
            try:  # iOS refuses to open an app while locked, and it locks itself when idle
                rpc("screen.unlock", {}); time.sleep(2)
            except RuntimeError:
                pass
            out = rpc("apps.launch", {"bundle_id": args.launch})
        else:
            return 0
    elif c == "apps":
        out = rpc("apps.list")
    elif c == "uninstall":
        out = rpc("apps.uninstall", {"bundle_id": a[1], "force": True})
    elif c == "put":
        out = put(a[1], a[2])
    elif c == "get":
        out = get(a[1], a[2])
    elif c == "rpc":
        out = rpc(a[1], json.loads(a[2]) if len(a) > 2 else {})
    else:
        print(__doc__); return 2
    if isinstance(out, bytes):
        out = out.decode(errors="replace")
    sys.stdout.buffer.write(json.dumps(out, indent=1, ensure_ascii=False).encode() + b"\n")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except (OSError, RuntimeError, ValueError, IndexError) as e:
        print("vphoned: %s" % e, file=sys.stderr); sys.exit(1)
