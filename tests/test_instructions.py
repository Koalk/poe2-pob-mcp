import asyncio
import os
import re
import sys

os.environ.setdefault("POB_MCP_AUTOLAUNCH", "0")
HOST = os.path.join(os.path.dirname(__file__), "..", "host")
sys.path.insert(0, HOST)

from mcp import StdioServerParameters  # noqa: E402
from mcp.client.client import Client  # noqa: E402

from pob_mcp.server import INSTRUCTIONS  # noqa: E402

IDENT = re.compile(r"\b[a-z]+(?:_[a-z0-9]+)+\b")


def _tool_names_and_params():
    async def run():
        p = StdioServerParameters(command=sys.executable, args=["-m", "pob_mcp"], cwd=HOST,
                                  env={**os.environ, "POB_MCP_AUTOLAUNCH": "0"})
        async with Client(p) as c:
            return (await c.list_tools()).tools
    names, params = set(), set()
    for t in asyncio.run(run()):
        names.add(t.name)
        params.update((t.input_schema or {}).get("properties", {}).keys())
    return names, params


def test_instructions_size_and_orientation():
    assert len(INSTRUCTIONS) <= 1000
    assert IDENT.findall(INSTRUCTIONS)[0] == "pob_state"


def test_instructions_never_saved_case():
    assert "A never-saved build can't be saved that way: use build_save with saveAs first." in INSTRUCTIONS


def test_instructions_identifiers_are_real():
    names, params = _tool_names_and_params()
    unknown = sorted(set(IDENT.findall(INSTRUCTIONS)) - names - params)
    assert unknown == []
