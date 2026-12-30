"""Exercise both modes with inputs only on the project or an unpacked export."""
import argparse
import concurrent.futures
import json
import os
import subprocess
import tempfile


def drive(pair):
    mode, seed = pair
    seconds = args.distance // (48 if mode == 'redline' else 30) + 3
    cmd = [args.game, "--headless", "--fixed-fps", "30", "--",
           "--infinite=" + mode, "--bot=runner", f"--seed={seed}",
           "--quit-on-end", f"--seconds={seconds}"]
    with tempfile.TemporaryDirectory() as home:
        out = subprocess.run(cmd, text=True, capture_output=True,
                             env=dict(os.environ, HOME=home, XDG_DATA_HOME=home))
    if out.returncode or "ERROR:" in out.stderr or "TA_RESULT " not in out.stdout:
        print(out.stderr[:2000], out.stdout[-1000:])
        return False
    result = json.loads(out.stdout.split("TA_RESULT ")[-1].splitlines()[0])
    stats = result["bot"]
    ok = (stats["distance"] >= args.distance and stats["hops"] > 0
          and result["checkpoint"] == 0 and result["attempts"] == 1
          and result["state"] == "RUNNING" and result["deaths"] == 0)
    print(mode, seed, result["state"], result["outcome"], stats, flush=True)
    return ok


parser = argparse.ArgumentParser()
parser.add_argument("--game", default="godot")
parser.add_argument("--seeds", type=int, default=12)
parser.add_argument("--first", type=int, default=1)
parser.add_argument("--distance", type=int, default=1200)
parser.add_argument("--mode", choices=["endless", "redline"])
args = parser.parse_args()
modes = [args.mode] if args.mode else ("endless", "redline")
runs = [(mode, seed) for mode in modes for seed in range(args.first, args.first + args.seeds)]
with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
    failed = [pair for pair, ok in zip(runs, pool.map(drive, runs)) if not ok]
print(f"{len(runs)} runs to {args.distance} m. Failures", failed)
raise SystemExit(bool(failed))
