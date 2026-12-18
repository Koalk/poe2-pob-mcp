import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def test_ci_workflow_covers_both_oses_and_pythons_and_builds_the_wheel():
    workflow = (ROOT / ".github" / "workflows" / "ci.yml").read_text()
    for expected in ("ubuntu-latest", "macos-latest", "'3.10'", "'3.13'", "--locked", "tests/unit", "--wheel host"):
        assert expected in workflow, expected


def test_uv_lock_pins_mcp_2_3():
    lock = (ROOT / "host" / "uv.lock").read_text()
    assert re.search(r'name = "mcp"\nversion = "2\.3\.\d+"', lock)


def test_dev_extra_declares_pytest():
    assert 'dev = ["pytest>=8", "jsonschema>=4"]' in (ROOT / "host" / "pyproject.toml").read_text()
