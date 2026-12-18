"""Shorter views of list-heavy bridge results: summary=true on a few tools, and the capped affix_rank buckets."""

from __future__ import annotations

from typing import Any

TOP = 10
BUCKET_CAP = 20
_LIST_KEYS = ("keystones", "notables", "ascendancyNodes")


def _top(items: list[Any], n: int = TOP) -> dict[str, Any]:
    return {"count": len(items), "top": items[:n]}


def _group(group: dict[str, Any]) -> dict[str, Any]:
    return {
        "index": group.get("index"),
        "label": group.get("label"),
        "enabled": group.get("enabled"),
        "isMain": group.get("isMain"),
        "gems": [gem.get("name") for gem in group.get("gems") or []],
    }


def _groups(groups: list[dict[str, Any]]) -> dict[str, Any]:
    return {"count": len(groups), "top": [_group(g) for g in groups[:TOP]]}


def tree(res: dict[str, Any]) -> dict[str, Any]:
    out = dict(res)
    for key in _LIST_KEYS:
        out[key] = _top(res.get(key) or [])
    out["jewelSockets"] = _top(sorted(res.get("jewelSockets") or [], key=lambda s: s.get("id", 0)))
    return out


def build_summary(res: dict[str, Any]) -> dict[str, Any]:
    out = dict(res)
    out["warnings"] = _top(res.get("warnings") or [])
    out["skillGroups"] = _groups(res.get("skillGroups") or [])
    return out


def skills(res: dict[str, Any]) -> dict[str, Any]:
    out = dict(res)
    out["groups"] = _groups(res.get("groups") or [])
    return out


def items(res: dict[str, Any]) -> dict[str, Any]:
    entries = res.get("items") or []
    return {
        "itemSet": res.get("itemSet"),
        "count": len(entries),
        "items": [{k: e.get(k) for k in ("slot", "name", "base", "rarity")} for e in entries],
    }


def affix_buckets(res: dict[str, Any]) -> dict[str, Any]:
    out = dict(res)
    for key in ("ranked", "cappedAlready", "noEffect", "notUnderstoodByPoB"):
        entries = res.get(key)
        if entries is None:
            continue
        out[key] = entries[:BUCKET_CAP]
        out[key + "Total"] = len(entries)
    return out
