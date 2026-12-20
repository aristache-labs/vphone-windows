#!/usr/bin/env python3
"""Sample named QEMU CPU threads without elevation (64-bit Windows Python).

python tools/profile-cpu.py --seconds 30 --hz 500 --out _work/profile.json
Options: --pid PID --pattern 'CPU .*[/]TCG' --symbols TOOL_OR_DIRECTORY
         --cycle-threshold 100000 --launch BUNDLE --repeat 100
python tools/profile-cpu.py --self-test

Hz is the total rate, round-robin across selected threads. Busy/waiting is an
interval cycle-delta heuristic, not scheduler tracing or an unwound call stack.
Only the first executable QEMU stack address is reported as a possible caller.
Symbols are resolved after sampling; stripped images retain module+offset names.
"""
import argparse
import bisect
from collections import Counter
import ctypes as C
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import threading
import time

import _win as w

# First match wins. Keep specific helper families before the catch-all helper group.
GROUPS = [(name, re.compile(pattern, re.I)) for name, pattern in [
    ("TB lookup", r"helper_lookup_tb_ptr|tb_lookup|qht|vphone_lookup"),
    ("TLB/page walk", r"tlb_|get_phys_addr|probe_|mmu_lookup|arm_cpu_tlb_fill"),
    ("translation", r"tcg_|gen_|translate|disas|tb_gen_code|liveness|optimize"),
    ("locks/waits", r"qemu_mutex|bql|WaitFor|(?:Nt|Zw).*Wait|cond"),
    ("softfloat", r"softfloat|float(?:16|32|64|128|x80)_"),
    ("pointer authentication", r"pauth|helper_pac|helper_aut|helper_xpac|qarma"),
    ("atomics", r"helper_atomic|cas"),
    ("system registers", r"sysreg|msr|mrs"),
    ("other helpers", r"helper_"),
    ("other", r".*"),
]]


class MemoryInfo(C.Structure):
    _fields_ = [("base", w.PTR), ("allocation", w.PTR), ("allocation_protect", w.W.DWORD),
                ("partition", w.W.WORD), ("size", w.SIZE), ("state", w.W.DWORD),
                ("protect", w.W.DWORD), ("type", w.W.DWORD)]


class Symbols:
    def __init__(self, h, tool):
        self.h = h
        self.modules = sorted(w.modules(h), key=lambda m: m[0])
        self.mod_bases = [m[0] for m in self.modules]
        self.pages, self.names, self.images = {}, {}, {}
        self.query = w.bind(w.k, "VirtualQueryEx", w.SIZE, w.W.HANDLE, w.PTR, w.PTR, w.SIZE)
        candidate = Path(tool)
        def find(name):
            if candidate.is_file():
                return str(candidate) if name in candidate.stem else None
            path = candidate / (name + ".exe")
            return str(path) if path.is_file() else shutil.which(name)
        self.symbolizer, self.nm = find("llvm-symbolizer"), find("llvm-nm")
        self.env = os.environ.copy()
        for key in ("DEBUGINFOD_URLS", "_NT_SYMBOL_PATH", "_NT_ALT_SYMBOL_PATH", "LLVM_SYMBOLIZER_OPTS"):
            self.env.pop(key, None)
        for base, size, path in self.modules:
            try:
                self.images[path] = w.pe(path)
            except (OSError, ValueError):
                self.images[path] = (0, [])
        self.text = [(base + lo, base + hi) for base, size, path in self.modules
                     if os.path.basename(path).lower() == "qemu-system-aarch64.exe"
                     for lo, hi in self.images[path][1]]

    def location(self, address):
        i = bisect.bisect_right(self.mod_bases, address) - 1
        if i >= 0:
            base, size, path = self.modules[i]
            if address < base + size:
                return path, address - base
        page = address >> 12
        if page not in self.pages:
            m = MemoryInfo()
            ok = self.query(self.h, address, C.byref(m), C.sizeof(m))
            self.pages[page] = bool(ok and m.state == 0x1000 and m.type == 0x20000
                                    and m.protect & 0xf0 and not m.protect & 0x100)
        return ("translated guest code" if self.pages[page] else "unknown memory"), None

    def resolve(self, addresses):
        by_module = {}
        for addr in set(addresses):
            path, rva = self.location(addr)
            if rva is None:
                self.names[addr] = path
            else:
                self.names[addr] = f"{os.path.basename(path)}+0x{rva:x}"
                by_module.setdefault(path, []).append((addr, rva + self.images[path][0]))
        for path, entries in by_module.items():
            if self.symbolizer:
                try:
                    proc = subprocess.run([self.symbolizer, "--obj=" + path, "--functions=linkage",
                        "--no-inlines", "--no-debuginfod", "--output-style=JSON"], env=self.env,
                        input="".join(f"0x{va:x}\n" for _, va in entries),
                        capture_output=True, text=True, timeout=120)
                    lines = [json.loads(line) for line in proc.stdout.splitlines() if line.strip()]
                    if len(lines) != len(entries):
                        if lines and "Error" in lines[0]:
                            lines = [{}] * len(entries)  # Missing PDB; try nm/exports below.
                        else:
                            raise ValueError("unexpected symbolizer response count")
                    for (addr, _), row in zip(entries, lines):
                        symbols = row.get("Symbol", [])
                        name = symbols[0].get("FunctionName") if symbols else None
                        if name and name != "??":
                            self.names[addr] = os.path.basename(path) + "!" + name
                except (OSError, ValueError, subprocess.SubprocessError) as exc:
                    print("symbolizer: " + str(exc), file=sys.stderr)
            if self.nm and any("!" not in self.names[addr] for addr, _ in entries):
                try:
                    proc = subprocess.run([self.nm, "--numeric-sort", "--defined-only", "--demangle", path],
                                          capture_output=True, text=True, timeout=120, check=True)
                    symbols = []
                    for line in proc.stdout.splitlines():
                        match = re.match(r"^([0-9a-fA-F]+)\s+[TtWw]\s+(.+)$", line)
                        if match:
                            symbols.append((int(match[1], 16), match[2]))
                    symbols.sort(); starts = [x[0] for x in symbols]
                    for addr, va in entries:
                        i = bisect.bisect_right(starts, va) - 1
                        if i >= 0 and "!" not in self.names[addr]:
                            self.names[addr] = os.path.basename(path) + "!" + symbols[i][1]
                except (OSError, subprocess.SubprocessError) as exc:
                    print("nm: " + str(exc), file=sys.stderr)
            if any("!" not in self.names[addr] for addr, _ in entries):
                try:
                    exports = w.exports(path)
                    starts = [x[0] for x in exports]
                    for addr, va in entries:
                        rva = va - self.images[path][0]
                        i = bisect.bisect_right(starts, rva) - 1
                        if i >= 0 and "!" not in self.names[addr]:
                            # Export extents are unknown; label the displacement explicitly.
                            start, name = exports[i]
                            self.names[addr] = f"{os.path.basename(path)}!{name}+0x{rva-start:x} (nearest export)"
                except (OSError, ValueError):
                    pass


class Sampler:
    def __init__(self, handle):
        # AMD64 CONTEXT: 1232 bytes, aligned to 16, CONTROL flag at byte 48,
        # Rsp at 152 and Rip at 248 (Windows SDK winnt.h).
        self.storage = C.create_string_buffer(1232 + 15)
        self.context = (C.c_ubyte * 1232).from_address((C.addressof(self.storage) + 15) & ~15)
        C.c_uint32.from_buffer(self.context, 48).value = 0x100001
        self.rip = w.U64.from_buffer(self.context, 248)
        self.rsp = w.U64.from_buffer(self.context, 152)
        self.stack = (w.U64 * 64)()
        self.read, self.cycles = w.SIZE(), w.U64()
        self.cp, self.sp = C.byref(self.context), C.byref(self.stack)
        self.rp, self.yp = C.byref(self.read), C.byref(self.cycles)
        self.handle = handle

    def sample(self, thread, read_stack=True):
        # All buffers/pointers already exist. No symbolization, I/O, or buffer
        # allocation until ResumeThread. SIGINT is deferred by collect().
        suspended = False
        self.read.value = 0
        try:
            if w.SuspendThread(thread) == 0xffffffff:
                w.check(False)
            suspended = True
            ok = w.GetThreadContext(thread, self.cp)
            if ok and read_stack:
                w.ReadProcessMemory(self.handle, self.rsp.value, self.sp, 512, self.rp)
            cycle_ok = w.QueryThreadCycleTime(thread, self.yp)
        finally:
            if suspended and w.ResumeThread(thread) == 0xffffffff:
                # A failed resume is fatal; never continue sampling a stuck target.
                w.check(False)
        w.check(ok); w.check(cycle_ok)
        return self.rip.value, self.cycles.value, tuple(self.stack[:self.read.value // 8]) if read_stack else ()


def collect(pid, pattern, seconds, hz, threshold, symbols, stop):
    h = w.check(w.OpenProcess(0x0400 | 0x0010, False, pid))
    threads = []
    interrupted = [False]
    old = signal.signal(signal.SIGINT, lambda *_: interrupted.__setitem__(0, True))
    try:
        threads = w.threads(pid, re.compile(pattern))
        if not threads:
            raise RuntimeError("no matching threads; try --pattern or inspect thread-cpu.ps1")
        resolver = Symbols(h, symbols)
        sampler = Sampler(h)
        previous, samples, errors = {}, [], Counter()
        for tid, _, thread in threads:
            cycles = w.U64()
            w.check(w.QueryThreadCycleTime(thread, C.byref(cycles)))
            previous[tid] = cycles.value
        start = time.perf_counter(); deadline = start + seconds; tick = start; index = 0
        while time.perf_counter() < deadline and not interrupted[0]:
            tid, name, thread = threads[index % len(threads)]; index += 1
            try:
                rip, cycle, stack = sampler.sample(thread)
            except OSError as exc:
                errors[str(exc)] += 1
                # An exited thread is harmless. A live but unresumable one is not.
                if w.WaitForSingleObject(thread, 0) != 0:
                    raise
                continue
            busy = cycle - previous[tid] > threshold
            previous[tid] = cycle
            loc_path, loc_rva = resolver.location(rip)  # Cache private-memory classification while it is still mapped.
            caller = (next((addr for addr in stack if any(lo <= addr < hi for lo, hi in resolver.text)), None)
                      if resolver.text and loc_rva is not None and "ntdll" in os.path.basename(loc_path).lower()
                      else None)
            samples.append((tid, rip, busy, caller))
            tick += 1 / hz
            now = time.perf_counter()
            if tick < now - 1 / hz:
                tick = now  # Do not burst to catch up after scheduler delays.
            if tick > now:
                time.sleep(tick - now)
        elapsed = time.perf_counter() - start
        stop.set()
        resolver.resolve([rip for _, rip, _, _ in samples] + [c for _, _, _, c in samples if c])
        # A thread that woke up briefly passes the cycle test but may still be asleep when sampled:
        # the system call it sits in says so.
        asleep = re.compile(r"ntdll.*!(Zw|Nt)(Wait|Delay|Remove|SignalAndWait)", re.I)
        samples = [(tid, rip, busy and not asleep.search(resolver.names[rip]), caller)
                   for tid, rip, busy, caller in samples]
        busy_functions, waiting, groups = Counter(), Counter(), Counter()
        thread_total, thread_busy = Counter(), Counter()
        for tid, rip, busy, caller in samples:
            thread_total[tid] += 1
            name = resolver.names[rip]
            if busy:
                thread_busy[tid] += 1
                busy_functions[name] += 1
                group = ("translated guest code" if name == "translated guest code" else
                         next(group for group, regex in GROUPS if regex.search(name)))
                groups[group] += 1
            else:
                label = name
                if "ntdll" in name.lower() and caller:
                    label += " <- possible caller " + resolver.names[caller]
                waiting[label] += 1
        per_thread = {
            str(tid): dict(name=name, samples=thread_total[tid], busy=thread_busy[tid],
                           busy_share=thread_busy[tid] / thread_total[tid] if thread_total[tid] else None)
            for tid, name, _ in threads
        }
        total, busy_n = len(samples), sum(busy_functions.values())
        return dict(pid=pid, seconds=elapsed, requested_hz=hz, achieved_hz=total / elapsed,
                    cycle_threshold=threshold, samples=total, on_cpu_samples=busy_n,
                    waiting_share=(total - busy_n) / total if total else None,
                    interrupted=interrupted[0], errors=dict(errors), threads=per_thread,
                    groups={name: {"samples": groups[name], "share": groups[name] / busy_n if busy_n else None}
                            for name in ["translated guest code"] + [g for g, _ in GROUPS]},
                    functions=busy_functions.most_common(40), waiting_functions=waiting.most_common(40),
                    symbolizer=resolver.symbolizer, nm=resolver.nm)
    finally:
        stop.set()
        signal.signal(signal.SIGINT, old)
        for _, _, thread in threads:
            w.CloseHandle(thread)
        w.CloseHandle(h)


def workload(bundle, repeat, stop, result):
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "app"))
    import vphoned
    try:
        vphoned.rpc("screen.unlock", {}, timeout=10)
        for _ in range(repeat):
            if stop.is_set():
                break
            vphoned.rpc("apps.terminate", {"bundle_id": bundle}, timeout=10)
            if stop.wait(.5):
                break
            vphoned.rpc("apps.launch", {"bundle_id": bundle}, timeout=10)
            result["completed"] += 1
            if stop.wait(1):
                break
    except Exception as exc:
        result["error"] = str(exc)


def child():
    w.check(w.SetThreadDescription(w.GetCurrentThread(), "CPU 0/TCG") >= 0)
    ready = threading.Event()
    def sleeper():
        w.SetThreadDescription(w.GetCurrentThread(), "CPU 1/TCG")
        ready.set()
        while True:
            time.sleep(.1)
    threading.Thread(target=sleeper, daemon=True).start()
    ready.wait()
    print("ready", flush=True)
    while True:
        sum(i * i for i in range(10000))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--pid", type=int)
    ap.add_argument("--seconds", type=float, default=30)
    ap.add_argument("--hz", type=float, default=500)
    ap.add_argument("--pattern", default=r"CPU \d+/TCG")
    ap.add_argument("--cycle-threshold", type=int, default=100000)
    ap.add_argument("--symbols", default="D:/msys64/clang64/bin")
    ap.add_argument("--out", type=Path)
    ap.add_argument("--launch")
    ap.add_argument("--repeat", type=int, default=1000000)
    ap.add_argument("--self-test", action="store_true")
    ap.add_argument("--busy-child", action="store_true", help=argparse.SUPPRESS)
    a = ap.parse_args()
    if a.busy_child:
        child(); return 0
    if a.seconds <= 0 or a.hz <= 0 or a.repeat <= 0 or a.cycle_threshold < 0:
        ap.error("seconds, hz and repeat must be positive; threshold must be nonnegative")
    if a.self_test and (a.pid or a.launch):
        ap.error("self-test cannot use --pid or --launch")
    child_process = worker = None
    stop, work = threading.Event(), {"completed": 0}
    try:
        if a.self_test:
            child_process = subprocess.Popen([sys.executable, __file__, "--busy-child"],
                                              stdout=subprocess.PIPE, text=True)
            if child_process.stdout.readline().strip() != "ready":
                raise RuntimeError("busy child did not start")
            a.pid, a.seconds = child_process.pid, min(a.seconds, 3)
        elif a.pid is None:
            pids = w.processes()
            if len(pids) != 1:
                ap.error("expected exactly one QEMU; specify --pid")
            a.pid = pids[0]
        if a.pid == os.getpid():
            ap.error("cannot sample this profiler's own threads")
        if a.launch:
            worker = threading.Thread(target=workload, args=(a.launch, a.repeat, stop, work))
            worker.start()
        result = collect(a.pid, a.pattern, a.seconds, a.hz, a.cycle_threshold, a.symbols, stop)
        stop.set()
        if worker:
            worker.join(); result["workload"] = work
        if a.self_test:
            busy = next(t for t in result["threads"].values() if t["name"] == "CPU 0/TCG")
            waiting = next(t for t in result["threads"].values() if t["name"] == "CPU 1/TCG")
            assert result["samples"] > 20 and busy["busy_share"] > .5, result
            assert waiting["busy_share"] < .5 and not result["errors"], result
            # A fresh cycle query must still advance after collection (resume check).
            ts = w.threads(a.pid, re.compile(r"CPU 0/TCG"))
            try:
                cycles = w.U64(); w.check(w.QueryThreadCycleTime(ts[0][2], C.byref(cycles)))
                before = cycles.value; time.sleep(.1)
                w.check(w.QueryThreadCycleTime(ts[0][2], C.byref(cycles)))
                assert cycles.value > before, "child remained suspended"
            finally:
                for _, _, h in ts:
                    w.CloseHandle(h)
            result["self_test"] = "passed"
        if a.out:
            a.out.parent.mkdir(parents=True, exist_ok=True)
            a.out.write_text(json.dumps(result, indent=2), encoding="utf-8")
        print(f"{result['samples']} samples, {result['achieved_hz']:.1f}/s; waiting share {result['waiting_share']}")
        print("On-CPU groups (sample shares):")
        for name, row in result["groups"].items():
            print(f"  {name}: {row['share']}")
        print("Top on-CPU functions:")
        for name, n in result["functions"]:
            print(f"  {n / max(1, result['on_cpu_samples']):7.2%} {name}")
        print("Waiting leaf / possible caller (sample counts):")
        for name, n in result["waiting_functions"]:
            print(f"  {n:6d} {name}")
        for tid, row in result["threads"].items():
            print(f"Thread {tid} {row['name']}: busy share {row['busy_share']}")
        if a.self_test:
            print("Self-test passed")
        return int(bool(work.get("error")))
    finally:
        stop.set()
        if worker:
            worker.join()
        if child_process:
            child_process.terminate(); child_process.wait(); child_process.stdout.close()


if __name__ == "__main__":
    sys.exit(main())
