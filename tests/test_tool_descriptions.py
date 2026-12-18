"""Offline checks of the build_export_game tool description (no PoB needed). Run:
    python -m pytest tests/test_tool_descriptions.py
"""

import asyncio
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "host"))

from pob_mcp import server  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
ERROR_CODE_SOURCES = [*(ROOT / "bridge" / "PoBMCP").glob("*.lua"), *(ROOT / "host" / "pob_mcp").glob("*.py")]


def _description(name: str) -> str:
    tools = asyncio.run(server.mcp.list_tools())
    return next(t.description for t in tools if t.name == name)


def test_build_export_game_description_is_short():
    assert len(_description("build_export_game")) < 1000


def test_build_export_game_error_codes_exist_in_source():
    desc = _description("build_export_game")
    codes = set(re.findall(r"\b[A-Z][A-Z_]{4,}\b", desc))
    assert {"LEVELS_NEEDED", "FILE_EXISTS"} <= codes
    sources = "\n".join(p.read_text(encoding="utf-8") for p in ERROR_CODE_SOURCES)
    for code in codes:
        assert code in sources, code
