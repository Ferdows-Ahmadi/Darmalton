"""Run isolated maintenance commands every minute and expose a local health signal."""

import argparse
import json
import os
import subprocess
import sys
import time
from pathlib import Path

HEARTBEAT = Path(os.environ.get("DARMALTON_SCHEDULER_HEARTBEAT", "/tmp/darmalton-scheduler.ok"))


def run_cycle(prune):
    commands = ["run_pharmacy_jobs", "dispatch_account_email"]
    if prune:
        commands.extend(("prune_security_counters", "monitor_pharmacy"))
    success = True
    for command in commands:
        try:
            result = subprocess.run([sys.executable, "manage.py", command], timeout=300)
            ok = result.returncode == 0
        except subprocess.TimeoutExpired:
            ok = False
        print(json.dumps({"event": "scheduled_job", "command": command, "ok": ok}), flush=True)
        success = success and ok
    if success:
        HEARTBEAT.touch(mode=0o600)
    return success


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--check-health", action="store_true")
    parser.add_argument("--once", action="store_true")
    options = parser.parse_args()
    if options.check_health:
        return (
            0 if HEARTBEAT.is_file() and 0 <= time.time() - HEARTBEAT.stat().st_mtime < 360 else 1
        )
    next_prune = 0
    while True:
        started = time.monotonic()
        prune = started >= next_prune
        ok = run_cycle(prune)
        if prune and ok:
            next_prune = started + 3600
        if options.once:
            return 0 if ok else 1
        time.sleep(max(1, 60 - (time.monotonic() - started)))


if __name__ == "__main__":
    sys.exit(main())
