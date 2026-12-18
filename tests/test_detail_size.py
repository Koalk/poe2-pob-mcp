"""summary=true on tree_get, build_summary, skills_list and items_equipped, and capped affix_rank buckets, through the
real MCP host against a fake bridge (no Path of Building needed). Run from the repo root:
    host/.venv/bin/python -m pytest tests/test_detail_size.py
"""

import asyncio
import json
import os
import socket
import sys
import threading
from pathlib import Path

import pytest

HOST_DIR = Path(__file__).resolve().parent.parent / "host"
sys.path.insert(0, str(HOST_DIR))

from mcp import StdioServerParameters  # noqa: E402
from mcp.client.client import Client  # noqa: E402

TOP = 10
TOKEN = "fake-token"


def fixture_results():
    notables = [f"Notable {i:02d}" for i in range(1, 38)]
    keystones = [f"Keystone {i:02d}" for i in range(1, 13)]
    groups = []
    for i in range(1, 15):
        gems = [{"name": f"Gem {i}-{j}", "level": 20, "quality": 0, "enabled": True, "support": j > 0}
                for j in range(4)]
        groups.append({"index": i, "label": f"Group {i}", "enabled": True, "includeInFullDPS": i == 1,
                       "isMain": i == 1, "gems": gems})
    warnings = [f"Warning {i:02d}" for i in range(1, 14)]
    items = []
    for i, slot in enumerate(["Weapon 1", "Helmet", "Body Armour", "Gloves", "Boots", "Amulet", "Ring 1", "Ring 2",
                              "Belt", "Flask 1", "Flask 2", "Flask 3", "Flask 4"]):
        items.append({"id": i + 1, "slot": slot, "name": f"Item {i + 1}", "base": f"Base {i + 1}", "rarity": "RARE",
                      "type": "Armour", "levelReq": 60, "attrReq": {"str": 100, "dex": 0, "int": 0}, "quality": 0,
                      "implicits": ["+20 to Strength"], "explicits": [f"Mod {i}-{k}" for k in range(5)],
                      "runes": [], "enchants": [], "unsupported": [], "raw": "Rarity: RARE\n" + "x" * 200})
    rank = [{"affix": f"Affix {i:02d}", "line": f"+{i} line", "group": "offence", "dpsPct": 40 - i * 0.5,
             "ehpPct": 1.0} for i in range(45)]
    return {
        "tree_get": {"class": "Warrior", "ascendancy": "Titan", "treeVersion": "0_4", "allocatedNodes": 80,
                     "pointsUsed": 79, "ascendancyPointsUsed": 8, "keystones": keystones, "notables": notables,
                     "ascendancyNodes": ["Ascendant A", "Ascendant B", "Ascendant C", "Ascendant D"],
                     "jewelSockets": [{"id": 100 + i, "jewel": f"Jewel {i}" if i % 2 else None} for i in range(4)]},
        "build_summary": {"name": "fixture", "class": "Warrior", "ascendancy": "Titan", "level": 90,
                          "mainSkill": "Shockwave Totem", "sidebar": [{"label": "Life", "value": "5000"}],
                          "warnings": warnings, "headline": {"dps": 1000}, "skillGroups": groups,
                          "sets": {"tree": [{"id": 1, "title": "Default", "active": True}]},
                          "passivePoints": {"used": 79, "ascendancyUsed": 8}},
        "skills_list": {"mainSocketGroup": 1, "groups": groups},
        "items_equipped": {"itemSet": "Default", "items": items},
        "affix_rank": {"carrierSlot": "Amulet", "baseline": {"dps": 1000.0, "dpsMetric": "DPS", "ehp": 5000},
                       "ranked": rank, "cappedAlready": [f"Resist {i}" for i in range(23)],
                       "noEffect": [f"No effect {i}" for i in range(3)],
                       "note": "fixture"},
    }


class FakeBridge:
    """Answers the host's JSON-line requests on 127.0.0.1 with canned results, one per command."""

    def __init__(self, results):
        self.results = results
        self.requests = []
        self._srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        self._srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        self._srv.bind(("127.0.0.1", 0))
        self._srv.listen(4)
        self.port = self._srv.getsockname()[1]
        threading.Thread(target=self._accept, daemon=True).start()

    def _accept(self):
        while True:
            try:
                conn, _ = self._srv.accept()
            except OSError:
                return
            threading.Thread(target=self._serve, args=(conn,), daemon=True).start()

    def _serve(self, conn):
        buf = b""
        with conn:
            while True:
                chunk = conn.recv(1 << 16)
                if not chunk:
                    return
                buf += chunk
                while b"\n" in buf:
                    line, buf = buf.split(b"\n", 1)
                    req = json.loads(line)
                    self.requests.append(req)
                    if req.get("token") != TOKEN:
                        resp = {"id": req["id"], "ok": False, "code": "AUTH", "error": "bad token"}
                    elif req["cmd"] in self.results:
                        resp = {"id": req["id"], "ok": True, "result": self.results[req["cmd"]]}
                    else:
                        resp = {"id": req["id"], "ok": False, "code": "NOT_FOUND", "error": req["cmd"]}
                    conn.sendall(json.dumps(resp).encode() + b"\n")

    def close(self):
        self._srv.close()


@pytest.fixture
def bridge(tmp_path, monkeypatch):
    data = tmp_path / "appdata" / "pob-mcp"
    data.mkdir(parents=True)
    (data / "token").write_text(TOKEN, encoding="ascii")
    fake = FakeBridge(fixture_results())
    monkeypatch.setenv("POB_MCP_PORT", str(fake.port))
    monkeypatch.setenv("POB_MCP_AUTOLAUNCH", "0")
    monkeypatch.setenv("APPDATA", str(tmp_path / "appdata"))
    yield fake
    fake.close()


def host_params():
    return StdioServerParameters(command=sys.executable, args=["-m", "pob_mcp"], cwd=str(HOST_DIR),
                                 env={**os.environ})


async def _session(tool_args):
    async with Client(host_params()) as c:
        listing = await c.list_tools()
        results = {}
        for name, args in tool_args:
            res = await c.call_tool(name, args)
            assert not res.is_error, res.content
            results[name] = res.structured_content
        return listing, results, c.instructions or ""


def run_calls(*calls):
    return asyncio.run(_session(list(calls)))


def test_default_output_is_the_bridge_result(bridge):
    expected = fixture_results()
    _, got, _ = run_calls(("tree_get", {}), ("build_summary", {}), ("skills_list", {}), ("items_equipped", {}))
    for name in ("tree_get", "build_summary", "skills_list", "items_equipped"):
        assert json.dumps(got[name]) == json.dumps(expected[name]), name


def test_summary_tree_get_counts_and_top_entries(bridge):
    full = fixture_results()["tree_get"]
    _, got, _ = run_calls(("tree_get", {"summary": True}))
    s = got["tree_get"]
    assert s["allocatedNodes"] == full["allocatedNodes"] and s["pointsUsed"] == full["pointsUsed"]
    for key in ("keystones", "notables", "ascendancyNodes", "jewelSockets"):
        assert s[key]["count"] == len(full[key]), key
        assert s[key]["top"] == full[key][:TOP], key
        assert len(s[key]["top"]) <= TOP, key


def test_summary_build_summary_caps_warnings_and_groups(bridge):
    full = fixture_results()["build_summary"]
    _, got, _ = run_calls(("build_summary", {"summary": True}))
    s = got["build_summary"]
    assert s["sidebar"] == full["sidebar"] and s["headline"] == full["headline"] and s["sets"] == full["sets"]
    assert s["warnings"] == {"count": len(full["warnings"]), "top": full["warnings"][:TOP]}
    groups = s["skillGroups"]
    assert groups["count"] == len(full["skillGroups"])
    assert len(groups["top"]) == TOP
    first = groups["top"][0]
    assert first == {"index": 1, "label": "Group 1", "enabled": True, "isMain": True,
                     "gems": [g["name"] for g in full["skillGroups"][0]["gems"]]}


def test_summary_skills_list_counts_and_top_groups(bridge):
    full = fixture_results()["skills_list"]
    _, got, _ = run_calls(("skills_list", {"summary": True}))
    s = got["skills_list"]
    assert s["mainSocketGroup"] == full["mainSocketGroup"]
    assert s["groups"]["count"] == len(full["groups"])
    assert [g["index"] for g in s["groups"]["top"]] == [g["index"] for g in full["groups"][:TOP]]
    assert all(isinstance(gem, str) for g in s["groups"]["top"] for gem in g["gems"])


def test_summary_items_equipped_drops_mod_lines_and_raw_text(bridge):
    full = fixture_results()["items_equipped"]
    _, got, _ = run_calls(("items_equipped", {"summary": True, "full": True}))
    s = got["items_equipped"]
    assert s["itemSet"] == "Default"
    assert s["count"] == len(full["items"])
    assert [i["slot"] for i in s["items"]] == [i["slot"] for i in full["items"]]
    for entry in s["items"]:
        assert set(entry) == {"slot", "name", "base", "rarity"}


def test_affix_rank_buckets_are_capped_with_totals(bridge):
    full = fixture_results()["affix_rank"]
    _, got, _ = run_calls(("affix_rank", {}))
    r = got["affix_rank"]
    assert r["ranked"] == full["ranked"][:20]
    assert r["rankedTotal"] == len(full["ranked"])
    assert r["cappedAlready"] == full["cappedAlready"][:20]
    assert r["cappedAlreadyTotal"] == len(full["cappedAlready"])
    assert r["noEffect"] == full["noEffect"] and r["noEffectTotal"] == 3
    assert "notUnderstoodByPoB" not in r and "notUnderstoodByPoBTotal" not in r


def test_summary_param_is_declared_and_mentioned_in_instructions(bridge):
    listing, _, instructions = run_calls()
    tools = {t.name: t for t in listing.tools}
    for name in ("tree_get", "build_summary", "skills_list", "items_equipped"):
        props = tools[name].input_schema.get("properties", {})
        assert "summary" in props, name
        assert props["summary"].get("default") is False, name
    assert "summary=true" in instructions
