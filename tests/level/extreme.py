"""Focused campaign proof. Run after godot --headless --import."""
import argparse
import concurrent.futures
import os
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[2]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("checks", help="comma list of validate,bot,standard,full")
parser.add_argument("levels", nargs="*", help="w1/01 w2/05 ... (default all)")
args = parser.parse_args()
stages = set(args.checks.split(","))
if not stages <= {"validate", "bot", "standard", "full", "replay", "1", "2", "3"}:
    parser.error("unknown proof")
if "full" in stages:
    stages.remove("full")
    stages.update(["1", "2", "3", "replay"])
if "bot" in stages:
    stages.remove("bot")
    stages.add("1")
scripts = sorted((ROOT / "levels").glob("w*/*.gd"))
selected = [p for p in scripts if not args.levels or str(p.relative_to(ROOT / "levels"))[:5] in args.levels]
if not selected or (args.levels and len(selected) != len(set(args.levels))):
    parser.error("expected one script per requested level")


def prove(path):
    level = path.relative_to(ROOT)
    dest = ROOT / "build" / "extreme" / level.with_suffix(".log")
    dest.parent.mkdir(parents=True, exist_ok=True)
    passed = True
    recorded = False
    tape = dest.with_suffix(".inputs")
    for stage in ("validate", "standard", "1", "replay", "2", "3"):
        if stage not in stages:
            continue
        if stage == "replay" and "1" in stages and not recorded:
            passed = False
            continue
        result = subprocess.run([
            os.environ.get("GODOT", "godot"), "--headless", "--fixed-fps", "140" if stage != "standard" else "120",
            "--script", "res://tests/level/extreme_run.gd", "--", f"res://{level}", stage, str(tape),
        ], cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        log = result.stdout
        dest.with_suffix(f".{stage}.log").write_text(log)
        errors = [s for s in log.splitlines() if "ERROR:" in s and "resources still in use at exit" not in s]
        ok = result.returncode == 0 and not errors and '"failures":0' in log and "PASS " in log
        if stage == "1":
            recorded = ok
        if not ok:
            passed = False
            print("\n".join(line[:240] for line in log.splitlines()
                            if line.startswith(("FAIL", "  extreme", "  standard", "  easy", "  brutal", "SCRIPT ERROR", "ERROR")))[:1250], flush=True)
    print(level, "OK" if passed else "FAILED", flush=True)
    return passed


with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
    results = list(pool.map(prove, selected))
print(f"Extreme {args.checks}: {sum(results)}/{len(results)}")
raise SystemExit(0 if all(results) else 1)
