"""Negative limit arguments are rejected by the host before they reach the bridge (offline)."""

import asyncio
import os
import sys

import pytest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "host"))

from mcp.server.mcpserver.exceptions import ToolError  # noqa: E402

from pob_mcp import server  # noqa: E402

LIMIT_TOOLS = ["build_list", "config_list", "anoint_rank", "tree_search", "stats_search"]


def _tools():
    return {t.name: t for t in asyncio.run(server.mcp.list_tools())}


@pytest.mark.parametrize("name", LIMIT_TOOLS)
def test_limit_schema_is_non_negative(name):
    limit = _tools()[name].input_schema["properties"]["limit"]
    assert limit.get("minimum") == 0, limit


@pytest.mark.parametrize("name", LIMIT_TOOLS)
def test_negative_limit_is_rejected_before_bridge(name, monkeypatch):
    calls = []
    monkeypatch.setattr(server._client, "call", lambda *a, **k: calls.append(a))
    args = {"limit": -1}
    if name in ("tree_search", "stats_search"):
        args["query" if name == "tree_search" else "pattern"] = "x"
    with pytest.raises(ToolError):
        asyncio.run(server.mcp.call_tool(name, args))
    assert calls == []
