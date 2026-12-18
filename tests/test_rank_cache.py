"""Offline check of the anoint_rank and affix_rank result cache, run with stubbed PoB objects under LuaJIT."""

import shutil
import subprocess
from pathlib import Path

import pytest

TESTS = Path(__file__).resolve().parent
ANALYSIS = TESTS.parent / "bridge" / "PoBMCP" / "Analysis.lua"


@pytest.mark.skipif(shutil.which("luajit") is None, reason="needs luajit")
def test_rank_cache():
    r = subprocess.run(["luajit", str(TESTS / "rank_cache_check.lua"), str(ANALYSIS)],
                       capture_output=True, text=True, timeout=120)
    assert r.returncode == 0, r.stdout + r.stderr
