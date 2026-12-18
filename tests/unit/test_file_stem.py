import os
import sys

import pytest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "..", "host"))

from pob_mcp.buildplanner import file_stem  # noqa: E402


@pytest.mark.parametrize("name", [
    "COM1.x", "NUL.tar", "nul.txt", "LPT9.backup", "AUX.v2", "con.x", "COM\u00b9", "COM\u00b2.x", "lpt\u00b3",
])
def test_reserved_device_names_with_extension_are_rejected(name):
    assert file_stem(name) == "_" + name


@pytest.mark.parametrize("name", ["nullify", "com-build", "Console", "my nul build"])
def test_ordinary_names_pass_through(name):
    assert file_stem(name) == name
