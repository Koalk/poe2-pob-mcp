"""Tool result shape: every tool declares an outputSchema and returns structuredContent, offline (no PoB needed)."""

import asyncio
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "host"))

from pob_mcp import server  # noqa: E402


class FakeBridge:
    def call(self, cmd, args, timeout):
        return {"cmd": cmd}


def test_every_tool_declares_an_output_schema():
    tools = asyncio.run(server.mcp.list_tools())
    missing = [t.name for t in tools if t.output_schema is None]
    assert tools and not missing, missing


def test_tool_result_carries_structured_and_text_content(monkeypatch):
    monkeypatch.setattr(server, "_client", FakeBridge())
    result = asyncio.run(server.mcp.call_tool("pob_state", {}))
    assert result.structured_content == {"cmd": "state"}
    assert result.content
