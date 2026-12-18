"""Offline: requests that fail validation leave the build unchanged. Runs validate_before_mutate.lua under LuaJIT."""

import shutil
import subprocess
from pathlib import Path

import pytest

LUA_TEST = Path(__file__).with_name("validate_before_mutate.lua")


@pytest.mark.skipif(shutil.which("luajit") is None, reason="needs luajit on PATH")
def test_failing_requests_leave_build_unchanged():
    result = subprocess.run(["luajit", str(LUA_TEST)], capture_output=True, text=True, check=False)
    assert result.returncode == 0, result.stdout + result.stderr
