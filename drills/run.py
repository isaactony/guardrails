"""Makes each change in changes.yaml to a copy of the service, runs the real check on it and compares the answer.

usage: uv run drills/run.py ../receipts-service/infra
"""

# /// script
# requires-python = ">=3.12"
# dependencies = ["pyyaml"]
# ///
import os
import re
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import yaml

HERE = Path(__file__).resolve().parent
SERVICE = Path(sys.argv[1]).resolve()


def check(change: dict) -> tuple[bool, str, str]:
    with tempfile.TemporaryDirectory() as work:
        folder = Path(work, "infra")
        shutil.copytree(SERVICE, folder, ignore=shutil.ignore_patterns(".terraform", "out"))
        if swap := change.get("swap"):
            file = folder / swap["file"]
            text = file.read_text()
            assert swap["from"] in text, f"{change['name']}: nothing to replace"
            file.write_text(text.replace(swap["from"], swap["to"]))
        if "add" in change:
            (folder / change.get("add_as", "added.tf")).write_text(change["add"])
        result = subprocess.run(
            [HERE.parent / "checker/check.sh", folder, "receipts", "production"],
            env=os.environ | {"GUARDRAILS": str(HERE.parent), "OUT": f"{work}/out"},
            capture_output=True,
            text=True,
        )
    output = result.stdout + result.stderr
    found = set(re.findall(r"FAIL - .*? - \[([a-z-]+)\]", output))
    expect = change["expect"]
    if expect == "pass":
        good = result.returncode == 0 and not found
    elif isinstance(expect, str) and " " in expect:
        good = result.returncode != 0 and f"BLOCKED: {expect}" in output
    else:
        good = result.returncode != 0 and found == ({expect} if isinstance(expect, str) else set(expect))
    return good, change["name"], output


changes = yaml.safe_load((HERE / "changes.yaml").read_text())
with ThreadPoolExecutor(4) as pool:
    results = list(pool.map(check, changes))
for good, name, output in results:
    print("ok   " if good else "WRONG", name)
    if not good or "-v" in sys.argv:
        print(output)
print(f"\n{sum(good for good, _, _ in results)} of {len(results)} as expected")
sys.exit(not all(good for good, _, _ in results))
