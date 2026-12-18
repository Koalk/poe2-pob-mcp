import asyncio
import json
import os
import sys
from pathlib import Path

import jsonschema
import pytest

from pob_mcp.buildplanner import BuildPlannerError, file_stem, write_builds

HOST = Path(__file__).resolve().parents[2] / "host"


def test_file_stem_reserved_separators_and_length():
    assert file_stem("CON") == "_CON"
    assert file_stem(" a/b:c. ") == "a-b-c"
    assert file_stem("") == "Unnamed"
    assert len(file_stem("x" * 500)) == 120


def test_write_builds_round_trip_and_traversal_guard(monkeypatch, tmp_path):
    monkeypatch.setenv("POB_MCP_BUILDPLANNER_DIR", str(tmp_path))
    entry = {"build": {"name": "../../escape", "passives": ["a1"], "skills": []}, "loadout": "x"}
    out = write_builds([entry], overwrite=False)
    written = Path(out["written"][0]["file"])
    assert written.parent == tmp_path
    assert json.loads(written.read_text(encoding="utf-8")) == {"name": "../../escape", "passives": ["a1"], "skills": []}
    with pytest.raises(BuildPlannerError) as e:
        write_builds([{"build": {"name": "../../escape"}}], overwrite=False)
    assert e.value.code == "FILE_EXISTS"


def test_tools_list_over_stdio_without_bridge():
    from mcp import StdioServerParameters
    from mcp.client.client import Client

    params = StdioServerParameters(
        command=sys.executable, args=["-m", "pob_mcp"], cwd=str(HOST),
        env={**os.environ, "POB_MCP_AUTOLAUNCH": "0"})

    async def list_tools():
        async with Client(params) as client:
            return (await client.list_tools()).tools

    tools = asyncio.run(list_tools())
    assert len(tools) == 44
    for t in tools:
        jsonschema.Draft202012Validator.check_schema(t.output_schema)
