import os
import shutil
import subprocess

import pytest

HERE = os.path.dirname(os.path.abspath(__file__))


def test_config_list_caps_list_options():
    luajit = shutil.which("luajit")
    if luajit is None:
        pytest.skip("luajit not on PATH")
    result = subprocess.run([luajit, os.path.join(HERE, "config_list_cap.lua")],
                            capture_output=True, text=True)
    assert result.returncode == 0, result.stdout + result.stderr
