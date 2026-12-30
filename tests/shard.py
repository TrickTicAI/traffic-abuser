#!/usr/bin/env python3
"""Split the Traffic Abuser suite into shards balanced by measured cost.

  shard.py pick K/N [suite...]   print the suite lines shard K of N runs
  shard.py check                 check the CI matrix covers suite.txt exactly

Suite lines come from tests/suite.txt (as run-headless.sh reads it: words of
the lines not starting with '#'), or from the arguments after K/N. Each test
costs its seconds in tests/weights.txt; a test missing there costs DEFAULT.
The assignment is deterministic: the most costly test first (ties in suite
order) goes to the shard with the least cost so far (ties to the lowest
shard number). Adding a line to suite.txt needs no other edit.

`check` reads the shard count from the full job's matrix in
.github/workflows/ci.yml, asks run-headless.sh itself (TA_LIST_ONLY=1)
which tests each shard runs, and fails unless every suite line runs in
exactly one shard.
"""
import os
import re
import subprocess
import sys
from collections import Counter

HERE = os.path.dirname(os.path.abspath(__file__))
SUITE = os.path.join(HERE, "suite.txt")
WEIGHTS = os.path.join(HERE, "weights.txt")
WORKFLOW = os.path.join(HERE, "..", ".github", "workflows", "ci.yml")
DEFAULT = 60.0  # seconds for a test not yet in weights.txt


def read_suite():
    tests = []
    with open(SUITE) as f:
        for line in f:
            if not line.startswith("#"):
                tests.extend(line.split())
    return tests


def read_weights():
    weights = {}
    with open(WEIGHTS) as f:
        for line in f:
            words = line.split("#", 1)[0].split()
            if len(words) == 2:
                weights[words[0]] = float(words[1])
            elif words:
                sys.exit(f"weights.txt: bad line: {line.rstrip()}")
    return weights


def assign(tests, count):
    weights = read_weights()
    order = sorted(range(len(tests)), key=lambda i: (-weights.get(tests[i], DEFAULT), i))
    loads = [0.0] * count
    shards = [[] for _ in range(count)]
    for i in order:
        k = min(range(count), key=lambda s: (loads[s], s))
        loads[k] += weights.get(tests[i], DEFAULT)
        shards[k].append(i)
    # Each shard runs its tests in suite order.
    return [[tests[i] for i in sorted(s)] for s in shards], loads


def parse_spec(spec):
    m = re.fullmatch(r"(\d+)/(\d+)", spec)
    if not m or not 1 <= int(m.group(1)) <= int(m.group(2)):
        sys.exit(f"shard must be K/N with 1 <= K <= N, got {spec!r}")
    return int(m.group(1)), int(m.group(2))


def workflow_shards():
    """The shard count and matrix list of the full job."""
    with open(WORKFLOW) as f:
        text = f.read()
    job = re.search(r"^  full:\n(.*?)(?=^  \S|\Z)", text, re.M | re.S)
    if not job:
        sys.exit("ci.yml: no full job")
    count = re.search(r"^\s+TA_SHARDS: (\d+)\s*$", job.group(1), re.M)
    matrix = re.search(r"^\s+shard: \[([\d, ]+)\]\s*$", job.group(1), re.M)
    if not count or not matrix:
        sys.exit("ci.yml: the full job needs `TA_SHARDS: N` and `shard: [1, ..., N]`")
    return int(count.group(1)), [int(x) for x in matrix.group(1).split(",")]


def check():
    count, matrix = workflow_shards()
    ok = True
    if matrix != list(range(1, count + 1)):
        print(f"FAIL matrix shard list {matrix} is not 1..{count}")
        ok = False
    suite = read_suite()
    ran = Counter()
    for k in range(1, count + 1):
        env = dict(os.environ, TA_SHARD=f"{k}/{count}", TA_LIST_ONLY="1")
        env.pop("TA_ONLY", None)
        out = subprocess.run([os.path.join(HERE, "run-headless.sh")], env=env,
                             capture_output=True, text=True, check=True).stdout.split()
        print(f"shard {k}/{count}: {' '.join(out)}")
        ran.update(out)
    for test in suite:
        if ran[test] != suite.count(test):
            print(f"FAIL {test} runs in {ran[test]} shards")
            ok = False
    for test in ran:
        if test not in suite:
            print(f"FAIL {test} runs but is not in suite.txt")
            ok = False
    if len(set(suite)) != len(suite):
        print("FAIL suite.txt lists a test twice")
        ok = False
    print(f"{'ok' if ok else 'FAILED'}: {len(suite)} suite lines in {count} shards")
    return 0 if ok else 1


def main(argv):
    if argv[:1] == ["check"] and len(argv) == 1:
        return check()
    if argv[:1] == ["pick"] and len(argv) >= 2:
        k, n = parse_spec(argv[1])
        shards, loads = assign(argv[2:] or read_suite(), n)
        print(f"shard {k}/{n}: about {loads[k - 1]:.0f} s by weights.txt", file=sys.stderr)
        print("\n".join(shards[k - 1]))
        return 0
    sys.exit(__doc__)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
