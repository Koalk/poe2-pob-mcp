"""Tool descriptions and instructions, checked offline against the MCP tool list. Run:
    python -m pytest tests/test_tool_descriptions.py
"""

import asyncio
import os
import re
import sys
from pathlib import Path

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "host"))

from pob_mcp import server  # noqa: E402

TOOLS = {t.name: t for t in asyncio.run(server.mcp.list_tools())}
ROOT = Path(__file__).resolve().parent.parent
ERROR_CODE_SOURCES = [*(ROOT / "bridge" / "PoBMCP").glob("*.lua"), *(ROOT / "host" / "pob_mcp").glob("*.py")]
REVEAL_SENTENCE = "Switches PoB to the affected tab unless reveal=false."

ERROR_CODES = {
    "build_open": ["UNSAVED_CHANGES"],
    "build_import": ["UNSAVED_CHANGES"],
    "build_set": ["TREE_RESET_REQUIRED"],
    "character_import": ["UNSAVED_CHANGES", "WOULD_OVERWRITE"],
    "characters_list": ["AUTH_REQUIRED"],
    "build_export_game": ["LEVELS_NEEDED", "FILE_EXISTS"],
}
ASK_FIRST = ["build_open", "build_import", "build_set", "character_import", "build_export_game"]


def test_reveal_tools_document_the_tab_switch():
    reveal_tools = [name for name, t in TOOLS.items() if "reveal" in (t.input_schema or {}).get("properties", {})]
    assert sorted(reveal_tools) == sorted([
        "config_set", "item_add", "skill_group_add", "tree_allocate", "tree_deallocate", "tree_path_to",
    ])
    for name in reveal_tools:
        assert REVEAL_SENTENCE in " ".join(TOOLS[name].description.split()), name


def test_error_codes_and_ask_first_survive_trimming():
    for name, codes in ERROR_CODES.items():
        for code in codes:
            assert code in TOOLS[name].description, f"{name} lost {code}"
    for name in ASK_FIRST:
        assert "ask" in TOOLS[name].description.lower(), f"{name} lost its ask-first wording"


def test_undo_claim_is_limited_to_edits_that_push_undo():
    assert "Ctrl+Z in PoB undoes them" not in server.INSTRUCTIONS
    assert "Ctrl+Z in PoB undoes tree, skill and item edits" in server.INSTRUCTIONS


def test_build_export_game_description_is_short():
    assert len(TOOLS["build_export_game"].description) < 1000


def test_build_export_game_error_codes_exist_in_source():
    codes = set(re.findall(r"\b[A-Z][A-Z_]{4,}\b", TOOLS["build_export_game"].description))
    assert {"LEVELS_NEEDED", "FILE_EXISTS"} <= codes
    sources = "\n".join(p.read_text(encoding="utf-8") for p in ERROR_CODE_SOURCES)
    for code in codes:
        assert code in sources, code
