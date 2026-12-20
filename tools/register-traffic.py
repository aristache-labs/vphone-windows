#!/usr/bin/env python3
"""Which of the phone's registers the translated code reads and writes in memory, by samples.

Samples the CPU threads like tools/profile-cpu.py, reads the x86 instruction at each sample that
lies in translated code, and sorts moves to and from the CPU state (rbp + offset) by field.
python tools/register-traffic.py --seconds 90 --hz 1500 [--launch a.b.c,d.e.f] [--out FILE.json]

The phone must be running. --launch ends and opens the named apps in turn while sampling.
A sample can land a little after the instruction that cost the time. The offsets are those of
CPUARMState in external/qemu-vphone/target/arm/cpu.h (xregs at 0x40, pc at 0x140, CF VF NF ZF
at 0x210); check them after moving the QEMU pin. Offsets below zero are the fields before the
CPU state: the software TLB's mask and table, and the interrupt check.
"""
import argparse, ctypes as C, importlib.util, json, re, subprocess, sys, threading, time
from collections import Counter
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import _win as w
spec = importlib.util.spec_from_file_location("profile_cpu", ROOT / "tools" / "profile-cpu.py")
pc = importlib.util.module_from_spec(spec); spec.loader.exec_module(pc)

def field(d):
    if d < 0: return "before the CPU state (TLB, interrupt check)"
    if 0x40 <= d < 0x140: return "x%d" % ((d - 0x40) // 8)
    if d == 0x140: return "pc"
    if 0x210 <= d < 0x220: return ("CF", "VF", "NF", "ZF")[(d - 0x210) // 4]
    if 0x148 <= d < 0x210: return "pstate and banked state"
    return "other env +0x%x" % (d & ~0xff)

def decode(b):
    """('store'|'load'|None, disp) for a move between a register or constant and [rbp+disp]."""
    i = 0
    while i < len(b) and b[i] in (0x66, 0xf2, 0xf3, 0x2e, 0x3e): i += 1
    rex = 0
    if i < len(b) and 0x40 <= b[i] <= 0x4f: rex = b[i]; i += 1
    if i + 2 > len(b): return None, 0
    op = b[i]; two = False
    if op == 0x0f and i + 3 <= len(b): two = True; op = b[i + 1]; i += 1
    modrm = b[i + 1]; mod, rm = modrm >> 6, modrm & 7
    if rm != 5 or mod not in (1, 2) or rex & 1: return None, 0
    disp = (C.c_int8(b[i + 2]).value if mod == 1 else
            int.from_bytes(b[i + 2:i + 6], "little", signed=True)) if i + 6 <= len(b) else None
    if disp is None: return None, 0
    if not two and op in (0x89, 0x88, 0xc7, 0xc6): return "store", disp
    if not two and op in (0x8b, 0x8a, 0x63): return "load", disp
    if two and op in (0xb6, 0xb7, 0xbe, 0xbf): return "load", disp
    if two and op in (0x7f, 0x11, 0x29, 0xd6): return "store", disp      # vector moves
    if two and op in (0x6f, 0x10, 0x28, 0x7e): return "load", disp
    if not two and op in (0x03, 0x2b, 0x3b, 0x23, 0x0b, 0x33, 0x85, 0x39, 0x01, 0x29, 0x83, 0x81, 0xff, 0xf7):
        return "use", disp
    return None, 0

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--seconds", type=float, default=60); ap.add_argument("--hz", type=float, default=1500)
    ap.add_argument("--launch", default=""); ap.add_argument("--out", default="")
    a = ap.parse_args()
    pids = w.processes()
    if not pids:
        sys.exit("QEMU is not running; start the phone first")
    pid = pids[0]
    h = w.check(w.OpenProcess(0x0400 | 0x0010, False, pid))
    threads = []
    stop = threading.Event()
    try:
        threads = w.threads(pid, re.compile(r"CPU .*[/]TCG"))
        sampler = pc.Sampler(h); buf = (C.c_ubyte * 16)(); got = w.SIZE()
        if a.launch:
            def work():
                sys.path.insert(0, str(ROOT / "app")); import vphoned
                apps = a.launch.split(","); k = 0
                try: vphoned.rpc("screen.unlock", {}, timeout=10)
                except Exception: pass
                while not stop.is_set():
                    app = apps[k % len(apps)]; k += 1
                    try:
                        vphoned.rpc("apps.terminate", {"bundle_id": app}, timeout=10); stop.wait(.5)
                        vphoned.rpc("apps.launch", {"bundle_id": app}, timeout=10)
                    except Exception: pass
                    stop.wait(6)
            threading.Thread(target=work, daemon=True).start()
        prev = {}; samples = []
        for tid, _, th in threads:
            c = w.U64(); w.QueryThreadCycleTime(th, C.byref(c)); prev[tid] = c.value
        end = time.perf_counter() + a.seconds; i = 0; tick = time.perf_counter()
        while time.perf_counter() < end:
            tid, _, th = threads[i % len(threads)]; i += 1
            try: rip, cyc, _ = sampler.sample(th, read_stack=False)
            except OSError: continue
            busy = cyc - prev[tid] > 100000; prev[tid] = cyc
            if busy:
                got.value = 0
                w.ReadProcessMemory(h, rip, C.byref(buf), 16, C.byref(got))
                samples.append((rip, bytes(buf[:got.value])))
            tick += 1 / a.hz; now = time.perf_counter()
            if tick < now - 1 / a.hz: tick = now
            if tick > now: time.sleep(tick - now)
        stop.set()
        res = pc.Symbols(h, "")
        kinds = Counter(); stores = Counter(); loads = Counter(); uses = Counter(); jit = 0
        for rip, b in samples:
            name = res.location(rip)[0]
            if name != "translated guest code": kinds["outside translated code"] += 1; continue
            jit += 1
            k, d = decode(b)
            if k == "store": stores[field(d)] += 1
            elif k == "load": loads[field(d)] += 1
            elif k == "use": uses[field(d)] += 1
    finally:
        stop.set()
        for _, _, th in threads:
            w.CloseHandle(th)
        w.CloseHandle(h)
    out = dict(busy_samples=len(samples), translated=jit, stores=stores.most_common(), loads=loads.most_common(),
               uses=uses.most_common())
    if a.out: Path(a.out).write_text(json.dumps(out, indent=1))
    pct = lambda n: "%5.1f%%" % (100.0 * n / jit if jit else 0)
    print("busy samples %d, in translated code %d (%.0f%%)" % (len(samples), jit, 100.0 * jit / max(1, len(samples))))
    for title, c in (("writes to the CPU state", stores), ("reads from the CPU state", loads), ("arithmetic on the CPU state in memory", uses)):
        print("\n%s: %s of translated code" % (title, pct(sum(c.values()))))
        x = sum(n for f, n in c.items() if re.fullmatch(r"x\d+", f))
        print("   all x registers %s; flags %s; pc %s" % (pct(x), pct(sum(c[f] for f in ("CF", "VF", "NF", "ZF"))), pct(c["pc"])))
        for f, n in c.most_common(14): print("   %-40s %s" % (f, pct(n)))
    xr = Counter()
    for c in (stores, loads, uses):
        for f, n in c.items():
            if re.fullmatch(r"x\d+", f): xr[f] += n
    run = 0; line = []
    for k, (f, n) in enumerate(xr.most_common(), 1):
        run += n
        if k in (1, 2, 4, 6, 8, 12, 16, 31): line.append("top %d: %s" % (k, pct(run)))
    print("\nx registers by all memory traffic, cumulative share of translated code:\n   " + "; ".join(line))
    print("   order: " + " ".join(f for f, _ in xr.most_common(16)))

if __name__ == "__main__":
    main()
