from types import SimpleNamespace
from unittest.mock import patch

import scheduler


def test_scheduler_records_health_only_if_all_jobs_succeed(tmp_path, monkeypatch):
    marker = tmp_path / "beat"
    monkeypatch.setattr(scheduler, "HEARTBEAT", marker)
    monkeypatch.delenv("DARMALTON_PENDING_ORDER_HOURS", raising=False)
    with patch("scheduler.subprocess.run", return_value=SimpleNamespace(returncode=0)) as run:
        assert scheduler.run_cycle(prune=True)
        assert [item.args[0][-1] for item in run.call_args_list] == [
            "run_pharmacy_jobs",
            "dispatch_account_email",
            "prune_security_counters",
            "monitor_pharmacy",
        ]
    assert marker.exists()
    before = marker.stat().st_mtime_ns
    with patch("scheduler.subprocess.run", return_value=SimpleNamespace(returncode=1)) as run:
        assert not scheduler.run_cycle(prune=False)
        assert run.call_count == 2
    assert marker.stat().st_mtime_ns == before
