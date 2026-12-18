"""Tool result shape: every tool declares an outputSchema and returns structuredContent, offline (no PoB needed).
Run: host/.venv/bin/python tests/test_output_policy.py
"""

import asyncio
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "host"))

from pob_mcp import server  # noqa: E402

failures = []


def check(name, ok, detail=""):
    print(("PASS " if ok else "FAIL ") + name + ("" if ok or not detail else f" {detail}"))
    if not ok:
        failures.append(name)


class FakeBridge:
    def call(self, cmd, args, timeout):
        return {"cmd": cmd}


async def main():
    tools = await server.mcp.list_tools()
    missing = [t.name for t in tools if t.output_schema is None]
    check("every tool declares an outputSchema", bool(tools) and not missing, missing)

    real = server._client
    server._client = FakeBridge()
    try:
        result = await server.mcp.call_tool("pob_state", {})
    finally:
        server._client = real
    check("tool result carries structuredContent", result.structured_content == {"cmd": "state"})
    check("tool result carries text content", bool(result.content))

    print(f"\n{len(failures)} failure(s)" if failures else "\nall checks passed")
    sys.exit(1 if failures else 0)


asyncio.run(main())
