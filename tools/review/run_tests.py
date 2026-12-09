#!/usr/bin/env python3
"""Parallel, sharded headless test runner for Battlefield_Rouge (R3).

Isolates each test's XDG_DATA_HOME / XDG_CONFIG_HOME so concurrent Godot
processes never collide on user:// saves or pollute each other's profiles.
"""

from __future__ import annotations

import argparse
import concurrent.futures
import glob
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from typing import Any

ERR_RE = re.compile(r"^(SCRIPT )?ERROR|^USER ERROR|Parse Error|Failed to load")
LEAK_RE = re.compile(
    r"resources still in use at exit|ObjectDB instances leaked at exit|RID allocations .* leaked at exit"
)
RESULT_RE = re.compile(r"ALL PASSED|FAIL \(|[0-9]+ failed")
FAIL_DETAIL_RE = re.compile(r"\[FAIL\]|SCRIPT ERROR|^ERROR")


def parse_shard(spec: str) -> tuple[int, int]:
    if not spec:
        return (1, 1)
    parts = spec.split("/")
    if len(parts) != 2 or not parts[0].isdigit() or not parts[1].isdigit():
        raise ValueError(f"invalid shard '{spec}', expected INDEX/TOTAL (1-based)")
    idx, total = int(parts[0]), int(parts[1])
    if total < 1 or idx < 1 or idx > total:
        raise ValueError(f"invalid shard '{spec}': index must be in 1..total")
    return (idx, total)


def default_jobs() -> int:
    cpu = os.cpu_count() or 1
    return max(1, min(cpu, 4))


def select_tests(shard_idx: int, shard_total: int, skip_fixture: bool) -> list[str]:
    all_tests = sorted(glob.glob("tests/*_test.tscn"))
    if skip_fixture:
        all_tests = [t for t in all_tests if os.path.basename(t) != "fixture_test.tscn"]
    # Round-robin spreads clustered test families (fear_*, m4_*, sloth_*, wrath_*) evenly.
    return [t for i, t in enumerate(all_tests) if (i % shard_total) == (shard_idx - 1)]


def run_one(test_path: str, godot: str, log_dir: str, timeout_s: int) -> dict[str, Any]:
    name = os.path.basename(test_path)[:-5]
    cmd = [godot, "--headless"]
    if name == "fixture_test":
        cmd += ["--fixed-fps", "60"]
    cmd += ["--path", ".", f"res://{test_path}"]

    tmp_dir = tempfile.mkdtemp(prefix=f"godot_r3_{name}_")
    env = os.environ.copy()
    env["XDG_DATA_HOME"] = os.path.join(tmp_dir, "data")
    env["XDG_CONFIG_HOME"] = os.path.join(tmp_dir, "config")
    os.makedirs(env["XDG_DATA_HOME"], exist_ok=True)
    os.makedirs(env["XDG_CONFIG_HOME"], exist_ok=True)

    log_path = os.path.join(log_dir, f"{name}.log")
    t0 = time.monotonic()
    rc = 0
    timed_out = False
    try:
        with open(log_path, "w", encoding="utf-8", errors="replace") as log_file:
            proc = subprocess.Popen(
                cmd,
                stdout=log_file,
                stderr=subprocess.STDOUT,
                env=env,
                start_new_session=(os.name != "nt"),
            )
            try:
                rc = proc.wait(timeout=timeout_s)
            except subprocess.TimeoutExpired:
                timed_out = True
                rc = 124
                if os.name != "nt":
                    try:
                        os.killpg(proc.pid, signal.SIGKILL)
                    except ProcessLookupError:
                        pass
                else:
                    proc.kill()
                proc.wait()
    finally:
        shutil.rmtree(tmp_dir, ignore_errors=True)

    elapsed = round(time.monotonic() - t0, 2)
    with open(log_path, "r", encoding="utf-8", errors="replace") as f:
        lines = f.read().splitlines()

    err_lines = [ln for ln in lines if ERR_RE.search(ln) and not LEAK_RE.search(ln)]
    result_lines = [ln for ln in lines if RESULT_RE.search(ln)]
    last_line = result_lines[-1][:120] if result_lines else ""
    if timed_out:
        last_line = f"timed out after {timeout_s}s"
    fail_details = [ln[:160] for ln in lines if FAIL_DETAIL_RE.search(ln)][:8]

    return {
        "name": name,
        "path": test_path,
        "rc": rc,
        "elapsed": elapsed,
        "err_count": len(err_lines),
        "last": last_line,
        "fail_details": fail_details,
        "log": log_path,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Run headless Godot tests (R3).")
    parser.add_argument("--godot", required=True, help="Path to Godot binary")
    parser.add_argument("--log-dir", required=True, help="Directory for test logs")
    parser.add_argument("--jobs", type=int, default=0, help="Concurrent test workers (0=auto)")
    parser.add_argument("--shard", default="", help="Shard slice INDEX/TOTAL (1-based)")
    parser.add_argument("--timeout", type=int, default=240, help="Per-test timeout in seconds")
    parser.add_argument("--skip-fixture", action="store_true", help="Exclude fixture_test (covered by R4)")
    parser.add_argument("--summary-json", default="", help="Optional path to write JSON timing summary")
    args = parser.parse_args()

    try:
        shard_idx, shard_total = parse_shard(args.shard)
    except ValueError as exc:
        print(f"FAIL  {exc}", flush=True)
        return 2

    os.makedirs(args.log_dir, exist_ok=True)
    tests = select_tests(shard_idx, shard_total, args.skip_fixture)
    jobs = args.jobs if args.jobs > 0 else default_jobs()
    jobs = max(1, min(jobs, len(tests) or 1))

    shard_label = f"shard {shard_idx}/{shard_total}, " if shard_total > 1 else ""
    print(f"      running {len(tests)} test scenes ({shard_label}jobs={jobs}, timeout={args.timeout}s)", flush=True)

    t_wall = time.monotonic()
    results: list[dict[str, Any]] = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=jobs) as pool:
        futures = [pool.submit(run_one, t, args.godot, args.log_dir, args.timeout) for t in tests]
        for fut in concurrent.futures.as_completed(futures):
            results.append(fut.result())

    wall_s = round(time.monotonic() - t_wall, 2)
    results.sort(key=lambda r: r["name"])

    passed = 0
    fails = 0
    warns = 0
    for r in results:
        if r["rc"] == 0:
            passed += 1
            if r["err_count"] > 0:
                warns += 1
                print(
                    f"WARN  {r['name']} passed but printed {r['err_count']} error lines (log: {r['log']})",
                    flush=True,
                )
        else:
            fails += 1
            msg = r["last"] or "no result line"
            print(f"FAIL  {r['name']} exit {r['rc']}: {msg} ({r['elapsed']:.0f}s)", flush=True)
            for detail in r["fail_details"]:
                print(f"      {detail}", flush=True)

    sum_s = round(sum(r["elapsed"] for r in results), 2)
    slowest = sorted(results, key=lambda r: -r["elapsed"])[:5]
    slowest_str = ", ".join(f"{r['name']}={r['elapsed']:.1f}s" for r in slowest)
    print(f"ok    {passed}/{len(results)} test scenes passed in {wall_s:.1f}s wall ({sum_s:.1f}s cpu)", flush=True)
    if slowest_str:
        print(f"      slowest: {slowest_str}", flush=True)

    if args.summary_json:
        with open(args.summary_json, "w", encoding="utf-8") as f:
            json.dump(
                {
                    "shard": f"{shard_idx}/{shard_total}",
                    "jobs": jobs,
                    "total": len(results),
                    "passed": passed,
                    "failed": fails,
                    "warned": warns,
                    "wall_s": wall_s,
                    "cpu_s": sum_s,
                    "results": results,
                },
                f,
                indent=2,
            )

    return 0 if fails == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
