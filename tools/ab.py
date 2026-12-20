#!/usr/bin/env python3
"""Compare builds on one phone, alternating arm order between boot rounds.

python tools/ab.py --vm FOLDER --arm name=base,qemu=PATH \
    --arm name=pgo,qemu=PATH,env:VPHONE_RAS=0 --boots 3 --settle 240 --launches 6
Use --parts idle,launch,scroll, --out _work/ab/NAME, and --resume as needed.
Normal-user Windows only. Each boot modifies the same phone; caches persist.
Failed runs are saved and skipped by --resume; use a new output for a new experiment.
"""
import argparse
import ctypes as C
import hashlib
import json
import os
from pathlib import Path
import random
import re
import signal
import statistics as stats
import subprocess
import sys
import time

import _win as w
import bench

ROOT = Path(__file__).resolve().parent.parent
# vphone.ps1 sets these unconditionally, so accepting an override would lie.
FIXED_ENV = set("VPHONE_TARGET_PAGE_BITS VPHONE_TLB_RANGE_PAGES VPHONE_XPAGE_LINKS "
                "VPHONE_RET_PREFETCH QEMU_TLB_UNSYNCED VPHONE_XHCI_NONREMOVABLE "
                "REIMS_VGPU_WINDOW REIMS_VGPU_WINDOW_TITLE VPHONE_DROP_FILE PATH".split())


def arm(text):
    row = {"env": {}}
    for field in text.split(","):
        key, sep, value = field.partition("=")
        if not sep or (not value and not key.startswith("env:")):
            raise argparse.ArgumentTypeError("arm fields must be key=value")
        if key.startswith("env:"):
            key = key[4:].upper()
            if not re.fullmatch(r"[A-Z_][A-Z_0-9]*", key) or key in row["env"]:
                raise argparse.ArgumentTypeError("invalid or duplicate environment variable: " + key)
            if key in FIXED_ENV or key == "REIMS_VGPU_STATS":
                raise argparse.ArgumentTypeError("environment variable is set by launcher or ab.py: " + key)
            if key.upper() == "VPHONE_VSOCK_PORT" and value != "4456":
                raise argparse.ArgumentTypeError("launcher uses vsock port 4456")
            row["env"][key] = value
        elif key in ("name", "qemu") and key not in row:
            row[key] = value
        else:
            raise argparse.ArgumentTypeError("unknown or duplicate arm field: " + key)
    if not re.fullmatch(r"[A-Za-z0-9_-]+", row.get("name", "")) or "qemu" not in row:
        raise argparse.ArgumentTypeError("arm needs a simple name and qemu path")
    row["qemu"] = str(Path(row["qemu"]).resolve())
    if not Path(row["qemu"]).is_file():
        raise argparse.ArgumentTypeError("QEMU executable does not exist")
    with open(row["qemu"], "rb") as f:
        row["sha256"] = hashlib.file_digest(f, "sha256").hexdigest()
    return row


def save(path, data):
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(data, indent=2), encoding="utf-8")
    os.replace(tmp, path)


def find_owned(path, since, parent):
    matches = []
    for pid, parent_pid in w.processes(details=True):
        if parent_pid != parent:
            continue
        try:
            exe, created = w.identity(pid)
            if exe == os.path.normcase(os.path.realpath(path)) and created >= since:
                matches.append((pid, created))
        except OSError:
            continue
    if len(matches) > 1:
        raise RuntimeError("multiple new QEMU processes match; ownership ambiguous")
    return matches[0] if matches else None


def run(a, item, row, folder):
    owned = launcher = handle = None
    row.update(status="running", started=time.time())
    try:
        if w.processes():
            raise RuntimeError("QEMU already running; refusing to start")
        env = os.environ.copy()
        env.update(item["env"])
        # env:NAME= (nothing after the sign) takes the variable away.
        for key in [k for k, v in item["env"].items() if not v]:
            env.pop(key, None)
        env["REIMS_VGPU_STATS"] = "1"
        env["VPHONE_VSOCK_PORT"] = "4456"
        since = int((time.time() + 11644473600) * 1e7)
        t0 = time.monotonic()
        with (folder / "launcher.log").open("w", encoding="utf-8") as log:
            launcher = subprocess.Popen(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass",
                "-File", str(ROOT / "app/vphone.ps1"), "-VM", a.vm, "-Qemu", item["qemu"],
                "-NoBar"], env=env, stdout=log, stderr=subprocess.STDOUT, cwd=ROOT)
            deadline = t0 + 90
            while time.monotonic() < deadline:
                owned = find_owned(item["qemu"], since, launcher.pid)
                if owned:
                    break
                if launcher.poll() is not None and launcher.returncode:
                    raise RuntimeError("launcher failed; see launcher.log")
                time.sleep(0.25)
            if not owned:
                raise RuntimeError("new QEMU not found within 90 seconds")
        row["pid"], row["creation_time"] = owned
        handle = w.check(w.OpenProcess(0x1000 | 0x100000 | 1, False, owned[0]))
        if w.creation(handle) != owned[1]:
            w.CloseHandle(handle); handle = None
            raise RuntimeError("QEMU PID was reused")
        deadline = t0 + a.boot_timeout
        while time.monotonic() < deadline:
            if w.WaitForSingleObject(handle, 0) == 0:
                raise RuntimeError("QEMU exited during boot")
            try:
                health = bench.vphoned.http("GET", "/v1/health", timeout=2)[1]
                if isinstance(health, dict) and (health.get("status") == "ok" or health.get("ok") is True):
                    break
            except (OSError, RuntimeError, ValueError):
                pass
            time.sleep(1)
        else:
            raise RuntimeError("health timeout")
        row["boot_s"] = time.monotonic() - t0
        # iOS answers before its lock screen can be dismissed, and may lock itself while settling.
        unlock(180)
        time.sleep(a.settle)
        unlock(180)
        label = "ab-" + folder.parent.name + "-" + folder.name
        with (folder / "bench.log").open("w", encoding="utf-8") as log:
            subprocess.run([sys.executable, str(ROOT / "tools/bench.py"), "--vm", a.vm,
                "--label", label, "--launches", str(a.launches), "--parts", a.parts, "--cpu"],
                env=env, cwd=ROOT, stdout=log, stderr=subprocess.STDOUT, check=True,
                timeout=a.bench_timeout)
        row["bench"] = json.loads((ROOT / "_work/bench" / (label + ".json")).read_text())
        samples = [s for app in row["bench"]["apps"].values()
                   for s in [app["first"]] + app.get("again_all", [app["again"]])]
        if any(s["appeared"] < 0 or s["settled"] < 0 for s in samples):
            raise RuntimeError("one or more launch samples failed; raw results retained")
        if "scroll" in a.parts.split(",") and not row["bench"].get("scroll"):
            raise RuntimeError("scroll statistics missing")
        if w.WaitForSingleObject(handle, 0) == 0:
            raise RuntimeError("QEMU exited before shutdown was requested")
        row["status"] = "ok"
    except (Exception, KeyboardInterrupt) as exc:
        row.update(status="failed", error=str(exc) or type(exc).__name__)
        if isinstance(exc, KeyboardInterrupt):
            raise
    finally:
        old_signal = signal.signal(signal.SIGINT, signal.SIG_IGN)
        try:
            cleanup(item, row, launcher, owned, handle, locals().get("since"))
        finally:
            signal.signal(signal.SIGINT, old_signal)
            row["finished"] = time.time()


def unlock(seconds):
    deadline = time.monotonic() + seconds
    while True:
        try:
            bench.vphoned.rpc("screen.unlock", {})
            return
        except (OSError, RuntimeError, ValueError):
            if time.monotonic() > deadline:
                raise
            time.sleep(3)


def cleanup(item, row, launcher, owned, handle, since):
    try:
        # Stop the launcher before looking for a late child; never use taskkill /T.
        if launcher:
            try:
                launcher.wait(timeout=30)
            except subprocess.TimeoutExpired:
                launcher.terminate(); launcher.wait()
            if not owned:
                owned = find_owned(item["qemu"], since, launcher.pid)
            if owned and not handle:
                candidate = w.OpenProcess(0x1000 | 0x100000 | 1, False, owned[0])
                if candidate and w.creation(candidate) == owned[1]:
                    handle = candidate
                elif candidate:
                    w.CloseHandle(candidate)
        if handle:
            try:
                if w.WaitForSingleObject(handle, 0) != 0:
                    try:
                        bench.vphoned.rpc("system.shutdown", {"force": True}, timeout=15)
                    except (OSError, RuntimeError) as exc:
                        row["shutdown_error"] = str(exc)
                    deadline = time.monotonic() + 180
                    while w.WaitForSingleObject(handle, 1000) != 0 and time.monotonic() < deadline:
                        pass
                    if w.WaitForSingleObject(handle, 0) != 0:
                        row.update(status="failed", forced_kill=True, error="QEMU shutdown timeout")
                        w.check(w.TerminateProcess(handle, 1))
                        w.check(w.WaitForSingleObject(handle, 10000) == 0)
            finally:
                w.CloseHandle(handle)
    except Exception as exc:
        row.update(status="failed", cleanup_error=str(exc))
        raise


def metrics(row):
    b = row.get("bench", {})
    apps = list(b.get("apps", {}).values())
    samples = [s for app in apps for s in app.get("again_all", [app["again"]])]
    def mean(values):
        values = [x for x in values if x is not None and x >= 0]
        return stats.mean(values) if values else None
    return {"relaunch appeared, s": mean([s["appeared"] for s in samples]),
            "relaunch settled, s": mean([s["settled"] for s in samples]),
            "CPU per relaunch, s": mean([s.get("cpu_s") for s in samples]),
            "first appeared, s": mean([app["first"]["appeared"] for app in apps]),
            "idle cores": b.get("idle_cores"), "scroll fps": (b.get("scroll") or {}).get("avg"),
            "boot seconds": row.get("boot_s")}


def report(data):
    names = [a["name"] for a in data["config"]["arms"]]
    rows = data["runs"]
    print("| Metric | Arm | Boots | Mean | SD between boots | Difference to first, % (95% CI) |")
    print("|---|---|---:|---:|---:|---|")
    result = {}
    row_metrics = [(r["arm"], r["round"], metrics(r)) for r in rows if r["status"] == "ok"]
    for metric in metrics({}):
        values = {name: {} for name in names}
        for arm_name, rnd, m in row_metrics:
            if arm_name in values and m[metric] is not None:
                values[arm_name][rnd] = m[metric]
        result[metric] = {}
        for name in names:
            v = list(values[name].values())
            mean = stats.mean(v) if v else None
            sd = stats.stdev(v) if len(v) > 1 else None
            paired = sorted(values[name].keys() & values[names[0]].keys())
            diff = ci = None
            if paired:
                def delta(indices):
                    base = stats.mean(values[names[0]][i] for i in indices)
                    return 100 * (stats.mean(values[name][i] for i in indices) / base - 1) if base else None
                diff = delta(paired)
                if len(paired) > 1 and diff is not None:
                    rng = random.Random(0)
                    draws = [delta(rng.choices(paired, k=len(paired))) for _ in range(10000)]
                    draws = sorted(x for x in draws if x is not None)
                    if draws:
                        ci = [draws[int(.025 * (len(draws)-1))], draws[int(.975 * (len(draws)-1))]]
            result[metric][name] = dict(n=len(v), mean=mean, sd=sd, paired_boots=len(paired),
                                       difference_pct=diff, ci95_pct=ci)
            fmt = lambda x: "n/a" if x is None else f"{x:.3f}"
            interval = "n/a" if ci is None else f"[{ci[0]:.2f}, {ci[1]:.2f}]"
            print(f"| {metric} | {name} | {len(v)} | {fmt(mean)} | {fmt(sd)} | {fmt(diff)} ({interval}) |")
    for r in rows:
        if r["status"] != "ok":
            print(f"Failed round {r['round'] + 1}, {r['arm']}: {r.get('error', r['status'])}")
    return result


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--vm", required=True)
    ap.add_argument("--arm", type=arm, action="append", required=True)
    ap.add_argument("--boots", type=int, default=3)
    ap.add_argument("--settle", type=float, default=240)
    ap.add_argument("--launches", type=int, default=6)
    ap.add_argument("--parts", default="idle,launch,scroll")
    ap.add_argument("--boot-timeout", type=float, default=900)
    ap.add_argument("--bench-timeout", type=float, default=7200)
    ap.add_argument("--out", type=Path, default=ROOT / "_work/ab" / time.strftime("%Y%m%d-%H%M%S"))
    ap.add_argument("--resume", action="store_true")
    a = ap.parse_args()
    if len(a.arm) < 2 or len({x["name"] for x in a.arm}) != len(a.arm):
        ap.error("use at least two uniquely named arms")
    if min(a.boots, a.launches, a.boot_timeout, a.bench_timeout) <= 0 or a.settle < 0:
        ap.error("counts/timeouts must be positive; settle must be nonnegative")
    if not set(a.parts.split(",")) <= {"idle", "launch", "scroll"}:
        ap.error("invalid --parts")
    a.vm = str(Path(a.vm).resolve())
    a.out.mkdir(parents=True, exist_ok=True)
    config = dict(vm=a.vm, arms=a.arm, boots=a.boots, settle=a.settle, launches=a.launches,
                  parts=a.parts, boot_timeout=a.boot_timeout, bench_timeout=a.bench_timeout)
    path = a.out / "results.json"
    if path.exists():
        if not a.resume:
            ap.error("output already exists; use --resume or a new --out")
        data = json.loads(path.read_text())
        if data["config"] != config:
            ap.error("resume configuration differs from saved experiment")
    else:
        data = {"config": config, "runs": []}
    try:
        for round_ in range(a.boots):
            for item in (a.arm if round_ % 2 == 0 else list(reversed(a.arm))):
                row = next((r for r in data["runs"] if r["round"] == round_ and r["arm"] == item["name"]), None)
                if row and "finished" in row:
                    continue
                if row is None:
                    row = dict(round=round_, arm=item["name"]); data["runs"].append(row)
                else:
                    row.clear(); row.update(round=round_, arm=item["name"])
                folder = a.out / f"{round_ + 1}-{item['name']}"
                folder.mkdir(exist_ok=True)
                row["status"] = "running"; save(path, data)
                try:
                    run(a, item, row, folder)
                finally:
                    save(path, data)
    finally:
        data["summary"] = report(data)
        save(path, data)
    return int(any(r["status"] != "ok" for r in data["runs"]))


if __name__ == "__main__":
    sys.exit(main())
