"""Pure-Python offline Cyberpunk Neural Cognitive HUD v2 renderer.

Single-file, zero-dependency, pure-function module (Python 3.9+ stdlib only).
Internal architecture is strictly layered inward:
  1. View-Model Normalization (payload -> normalized cognitive snapshot)
  2. HTML / SVG Fragment Builders (all dynamic values escaped via html.escape)
  3. Page Assembler (CSS, escaped JSON snapshot, single ES6 IIFE script)
"""

from __future__ import annotations

import html
import json
import re
from typing import Any, Dict, List, Mapping, Optional, Sequence, Tuple

__all__ = [
    "render_neural_hud_html",
    "build_hud_view_model",
]

# ---------------------------------------------------------------------------
# Layer 1: View-Model Normalization (Pure Functions, zero I/O)
# ---------------------------------------------------------------------------

_CANONICAL_SUBSYSTEMS: Tuple[Tuple[str, str], ...] = (
    ("workflow", "As-Is"),
    ("rag-harness", "As-Is"),
    ("agent-context", "As-Is"),
    ("kev-harness", "To-Be/Shadow"),
    ("mcts-dual-system", "To-Be/Shadow"),
)

_CANONICAL_DIMENSIONS: Tuple[Dict[str, Any], ...] = (
    {
        "id": "perception",
        "zh": "感受",
        "en": "Perception & Routing",
        "repo": "workflow",
        "stage": "As-Is",
        "stage_key": "as-is",
        "x": 140,
        "y": 92,
        "coord": "X:042 Y:092",
    },
    {
        "id": "memory",
        "zh": "記憶",
        "en": "Dual-Layer Memory",
        "repo": "rag-harness + agent-context",
        "stage": "As-Is",
        "stage_key": "as-is",
        "x": 500,
        "y": 92,
        "coord": "X:500 Y:092",
    },
    {
        "id": "reflection",
        "zh": "反射",
        "en": "System 1 Intuition",
        "repo": "kev-harness",
        "stage": "To-Be/Shadow",
        "stage_key": "shadow",
        "x": 130,
        "y": 256,
        "coord": "X:130 Y:256",
    },
    {
        "id": "experience",
        "zh": "經驗",
        "en": "Lifecycle & Approvals",
        "repo": "agent-context + rag-harness",
        "stage": "As-Is",
        "stage_key": "as-is",
        "x": 510,
        "y": 256,
        "coord": "X:510 Y:256",
    },
    {
        "id": "learning",
        "zh": "學習",
        "en": "System 2 MCTS & Distillation",
        "repo": "mcts-dual-system",
        "stage": "To-Be/Shadow",
        "stage_key": "shadow",
        "x": 320,
        "y": 374,
        "coord": "X:320 Y:374",
    },
)

_TOPOLOGY_EDGES: Tuple[Dict[str, str], ...] = (
    {
        "id": "e-perc-mem",
        "from": "perception",
        "to": "memory",
        "stage_key": "as-is",
        "path": "M 224 92 C 292 64, 348 64, 416 92",
        "label": "ROUTE",
    },
    {
        "id": "e-mem-exp",
        "from": "memory",
        "to": "experience",
        "stage_key": "as-is",
        "path": "M 505 138 C 526 172, 526 190, 510 210",
        "label": "LIFECYCLE",
    },
    {
        "id": "e-exp-perc",
        "from": "experience",
        "to": "perception",
        "stage_key": "as-is",
        "path": "M 426 236 C 330 198, 290 156, 218 122",
        "label": "FEEDBACK",
    },
    {
        "id": "e-perc-refl",
        "from": "perception",
        "to": "reflection",
        "stage_key": "shadow",
        "path": "M 136 138 C 114 172, 114 190, 128 210",
        "label": "S1-TAP",
    },
    {
        "id": "e-mem-refl",
        "from": "memory",
        "to": "reflection",
        "stage_key": "shadow",
        "path": "M 422 122 C 330 158, 274 198, 214 236",
        "label": "RECALL",
    },
    {
        "id": "e-refl-exp",
        "from": "reflection",
        "to": "experience",
        "stage_key": "shadow",
        "path": "M 216 258 C 296 244, 344 244, 424 258",
        "label": "CALIBRATE",
    },
    {
        "id": "e-refl-learn",
        "from": "reflection",
        "to": "learning",
        "stage_key": "shadow",
        "path": "M 164 302 C 194 342, 220 364, 240 370",
        "label": "ESCALATE",
    },
    {
        "id": "e-learn-exp",
        "from": "learning",
        "to": "experience",
        "stage_key": "shadow",
        "path": "M 400 370 C 430 356, 464 334, 488 302",
        "label": "DISTILL",
    },
)


def _safe_str(value: Any, default: str = "UNKNOWN") -> str:
    if value is None:
        return default
    text = str(value).strip()
    return text if text else default


def _safe_int(value: Any) -> Optional[int]:
    if isinstance(value, bool):
        return None
    if isinstance(value, int):
        return value
    return None


def _safe_bool(value: Any) -> Optional[bool]:
    if isinstance(value, bool):
        return value
    return None


def _status_tone(status: str) -> str:
    low = status.lower()
    if low in ("available", "healthy", "ok", "count", "zero"):
        return "ok"
    if low == "shadow":
        return "shadow"
    if low in ("degraded", "standalone", "warn", "warning"):
        return "warn"
    if low.startswith("unknown") or low == "unset":
        return "unknown"
    return "off"


def _normalize_pending(payload: Mapping[str, Any]) -> Dict[str, Any]:
    raw = payload.get("pending")
    if not isinstance(raw, Mapping):
        raw = payload.get("pending_approvals")
    if not isinstance(raw, Mapping):
        raw = {}

    state = _safe_str(raw.get("state"), "unknown")
    count = _safe_int(raw.get("count"))
    reason = _safe_str(raw.get("reason"), "")
    source = _safe_str(raw.get("source"), "none")

    raw_line = raw.get("line")
    if isinstance(raw_line, str) and raw_line.strip():
        line = raw_line.strip()
    elif state == "zero":
        line = "Pending RAG Approvals: 0"
    elif state == "count" and count is not None:
        line = f"Pending RAG Approvals: {count}"
    elif state == "unavailable":
        line = "Pending RAG Approvals: unavailable"
    else:
        suffix = f" ({reason})" if reason else ""
        line = f"Pending RAG Approvals: unknown{suffix}"

    if state == "zero" or (state == "count" and count == 0):
        ticker_level = "nominal"
        ticker_count_label = "0"
        ticker_status = "STATUS: NOMINAL // SCANNING..."
    elif state == "count" and count is not None and count > 0:
        ticker_level = "alert"
        ticker_count_label = str(count)
        ticker_status = f"ALERT: {count} PENDING APPROVAL(S) // REVIEW REQUIRED"
    elif state == "unavailable":
        ticker_level = "unavailable"
        ticker_count_label = "UNAVAILABLE"
        ticker_status = (
            f"STATUS: UNAVAILABLE ({reason})" if reason else "STATUS: UNAVAILABLE"
        )
    else:
        ticker_level = "unknown"
        ticker_count_label = "UNKNOWN"
        ticker_status = f"STATUS: UNKNOWN ({reason})" if reason else "STATUS: UNKNOWN"

    return {
        "state": state,
        "count": count,
        "reason": reason,
        "line": line,
        "source": source,
        "ticker_level": ticker_level,
        "ticker_count_label": ticker_count_label,
        "ticker_status": ticker_status,
    }


def _normalize_subsystems(payload: Mapping[str, Any]) -> Dict[str, Dict[str, Any]]:
    raw_subs = payload.get("subsystems")
    if not isinstance(raw_subs, Mapping):
        raw_subs = {}

    normalized: Dict[str, Dict[str, Any]] = {}
    for name, default_stage in _CANONICAL_SUBSYSTEMS:
        entry = raw_subs.get(name)
        if not isinstance(entry, Mapping):
            entry = {}

        stage = _safe_str(entry.get("stage"), default_stage)
        status = _safe_str(entry.get("status"), "UNKNOWN")
        available = _safe_bool(entry.get("available"))
        reason_raw = entry.get("reason")
        reason = _safe_str(reason_raw, "-") if reason_raw not in (None, "") else "-"

        item: Dict[str, Any] = {
            "name": name,
            "stage": stage,
            "status": status,
            "tone": _status_tone(status),
            "available": available,
            "reason": reason,
        }

        if name == "workflow":
            caps = entry.get("capabilities")
            if not isinstance(caps, Mapping):
                caps = {}
            item["capabilities"] = {
                "triage": _safe_str(caps.get("triage"), "UNKNOWN"),
                "circuit_breaker": _safe_str(caps.get("circuit_breaker"), "UNKNOWN"),
                "state_gate": _safe_str(caps.get("state_gate"), "UNKNOWN"),
                "pending_surface": _safe_str(caps.get("pending_surface"), "UNKNOWN"),
            }
        elif name == "rag-harness":
            item["pending_state"] = _safe_str(entry.get("pending_state"), "UNKNOWN")
            item["pending_count"] = _safe_int(entry.get("pending_count"))
        elif name == "agent-context":
            item["memory_lifecycle"] = _safe_str(
                entry.get("memory_lifecycle"), "UNKNOWN"
            )
            item["stale_count"] = _safe_int(entry.get("stale_count"))
            item["conflict_count"] = _safe_int(entry.get("conflict_count"))
            item["draft_candidate_count"] = _safe_int(
                entry.get("draft_candidate_count")
            )
            item["total_entries"] = _safe_int(entry.get("total_entries"))
        elif name == "kev-harness":
            item["l1_enabled"] = _safe_bool(entry.get("l1_enabled"))
            raw_priv = entry.get("private_dir_mode")
            if raw_priv is None or str(raw_priv).strip().lower() in ("", "unset"):
                item["private_dir_mode"] = "UNSET"
            else:
                item["private_dir_mode"] = str(raw_priv).strip()
        elif name == "mcts-dual-system":
            item["engine"] = "L2 MCTS + sleep distillation"

        normalized[name] = item

    return normalized


def _build_health_gauge(
    stale_count: Optional[int], total_entries: Optional[int] = None
) -> Dict[str, Any]:
    """Compute segmented health bar slots.

    When stale_count is a non-negative integer, amber_count equals the exact
    real stale_count (no artificial cap) and total_segments is
    max(total_entries or 0, stale_count, 10). Never fakes an unknown (None)
    value as 0.
    """
    base_total = total_entries if (total_entries is not None and total_entries > 0) else 0
    if stale_count is None or stale_count < 0:
        return {
            "known": False,
            "stale_count": None,
            "amber_count": 0,
            "ok_count": 0,
            "total_segments": max(base_total, 10),
            "label": "STALE: UNKNOWN",
        }
    total_segments = max(base_total, stale_count, 10)
    amber_count = stale_count
    ok_count = total_segments - amber_count
    label = "0 STALE // NOMINAL" if stale_count == 0 else f"{stale_count} STALE"
    return {
        "known": True,
        "stale_count": stale_count,
        "amber_count": amber_count,
        "ok_count": ok_count,
        "total_segments": total_segments,
        "label": label,
    }


def _match_raw_dimensions(
    raw_dims: Any,
) -> Dict[str, Mapping[str, Any]]:
    matched: Dict[str, Mapping[str, Any]] = {}
    if not isinstance(raw_dims, Sequence) or isinstance(raw_dims, (str, bytes)):
        return matched

    by_id: Dict[str, Mapping[str, Any]] = {}
    by_zh: Dict[str, Mapping[str, Any]] = {}
    ordered: List[Mapping[str, Any]] = []
    for item in raw_dims:
        if not isinstance(item, Mapping):
            continue
        ordered.append(item)
        item_id = item.get("id")
        if isinstance(item_id, str) and item_id.strip():
            by_id[item_id.strip().lower()] = item
        item_zh = item.get("zh")
        if isinstance(item_zh, str) and item_zh.strip() and item_zh.strip() not in by_zh:
            by_zh[item_zh.strip()] = item

    for idx, canon in enumerate(_CANONICAL_DIMENSIONS):
        cid = canon["id"]
        czh = canon["zh"]
        if cid in by_id:
            matched[cid] = by_id[cid]
        elif czh in by_zh:
            matched[cid] = by_zh[czh]
        elif idx < len(ordered):
            matched[cid] = ordered[idx]

    return matched


_ALLOWED_OVERRIDE_FLAGS = frozenset({
    "--workflow-root",
    "--rag-root",
    "--ac-root",
    "--kevh-root",
    "--mcts-root",
    "--staging-dir",
    "--rag-db",
    "--ac-python",
    "--ac-memory-dir",
    "--ac-memory-fixture",
    "--roles-conf",
    "--as-of",
    "--routing-telemetry",
    "--routing-telemetry-root",
})

_PENDING_OVERRIDE_FLAGS = frozenset({
    "--workflow-root",
    "--rag-root",
    "--staging-dir",
    "--roles-conf",
})

_DOCTOR_OVERRIDE_FLAGS = frozenset({
    "--workflow-root",
    "--rag-root",
    "--ac-root",
    "--kevh-root",
    "--mcts-root",
    "--staging-dir",
    "--rag-db",
    "--ac-python",
    "--roles-conf",
})

_STATUS_OVERRIDE_FLAGS = _ALLOWED_OVERRIDE_FLAGS


def _is_safe_rel_override(raw: str) -> bool:
    if not raw or raw.startswith("/") or ".." in raw:
        return False
    if "/Users/" in raw or "/home/" in raw:
        return False
    return bool(re.fullmatch(r"[A-Za-z0-9._/\-]+", raw))


def _normalize_source_overrides(raw_overrides: Any) -> List[Dict[str, Any]]:
    if not isinstance(raw_overrides, Sequence) or isinstance(raw_overrides, (str, bytes)):
        return []
    normalized: List[Dict[str, Any]] = []
    for item in raw_overrides:
        if not isinstance(item, Mapping):
            continue
        flag_raw = item.get("flag")
        if not isinstance(flag_raw, str):
            continue
        flag = flag_raw.strip()
        if flag not in _ALLOWED_OVERRIDE_FLAGS:
            continue
        val_raw = item.get("value")
        if val_raw is None:
            val_raw = item.get("display_value")
        if not isinstance(val_raw, str) or not val_raw.strip():
            continue
        val = val_raw.strip()
        redacted = bool(item.get("redacted", False))
        if flag == "--as-of":
            if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", val):
                continue
            normalized.append({"flag": flag, "value": val, "redacted": False})
        elif not redacted and _is_safe_rel_override(val):
            normalized.append({"flag": flag, "value": val, "redacted": False})
        else:
            normalized.append({"flag": flag, "value": "<path>", "redacted": True})
    return normalized


def _format_audit_cmd(
    subcmd: str,
    is_no_link: bool,
    overrides: Sequence[Mapping[str, Any]],
    allowed_flags: frozenset[str],
) -> Tuple[str, bool]:
    if is_no_link:
        return f"bash scripts/loop-ctl.sh {subcmd} --no-link --json", False
    parts = [f"bash scripts/loop-ctl.sh {subcmd} --json"]
    has_redacted = False
    for ov in overrides:
        flag = ov.get("flag")
        if flag in allowed_flags:
            parts.append(f"{flag} {ov['value']}")
            if ov.get("redacted"):
                has_redacted = True
    return " ".join(parts), has_redacted


_VALID_RT_STATES = frozenset({"available", "unavailable", "unknown", "standalone"})
_RT_ROUTES = ("fast", "standard", "mcts")


def _null_routing_telemetry(state: str, reason: Optional[str]) -> Dict[str, Any]:
    return {
        "state": state,
        "event_count": None,
        "task_count": None,
        "triage_count": None,
        "breaker_event_count": None,
        "outcome_count": None,
        "l0_route_distribution": None,
        "adopted_route_distribution": None,
        "breaker_recommend_count": None,
        "downgrade_violations": None,
        "executed_abort_all_false": None,
        "reason": reason,
    }


def _normalize_route_dist(raw: Any) -> Optional[Dict[str, int]]:
    if not isinstance(raw, Mapping):
        return None
    out: Dict[str, int] = {}
    for route in _RT_ROUTES:
        val = _safe_int(raw.get(route))
        if val is None or val < 0:
            return None
        out[route] = val
    return out


def _normalize_routing_telemetry(
    payload: Mapping[str, Any], mode: str
) -> Dict[str, Any]:
    is_no_link = mode.strip().lower() in ("no-link", "standalone", "offline")
    raw = payload.get("routing_telemetry")
    if not isinstance(raw, Mapping):
        if is_no_link:
            return _null_routing_telemetry("standalone", "no_link_mode")
        return _null_routing_telemetry("unavailable", "routing_telemetry_unconfigured")

    raw_state = raw.get("state")
    state = (
        raw_state.strip().lower()
        if isinstance(raw_state, str) and raw_state.strip().lower() in _VALID_RT_STATES
        else "unknown"
    )
    raw_reason = raw.get("reason")
    reason: Optional[str] = (
        raw_reason.strip()
        if isinstance(raw_reason, str) and raw_reason.strip()
        else None
    )

    if state != "available":
        return _null_routing_telemetry(state, reason)

    event_count = _safe_int(raw.get("event_count"))
    task_count = _safe_int(raw.get("task_count"))
    triage_count = _safe_int(raw.get("triage_count"))
    breaker_event_count = _safe_int(raw.get("breaker_event_count"))
    outcome_count = _safe_int(raw.get("outcome_count"))
    l0_dist = _normalize_route_dist(raw.get("l0_route_distribution"))
    adopted_dist = _normalize_route_dist(raw.get("adopted_route_distribution"))
    breaker_recommend_count = _safe_int(raw.get("breaker_recommend_count"))
    downgrade_violations = _safe_int(raw.get("downgrade_violations"))
    executed_abort_all_false = _safe_bool(raw.get("executed_abort_all_false"))

    if (
        any(
            v is None or v < 0
            for v in (
                event_count,
                task_count,
                triage_count,
                breaker_event_count,
                outcome_count,
                breaker_recommend_count,
                downgrade_violations,
            )
        )
        or l0_dist is None
        or adopted_dist is None
        or executed_abort_all_false is None
    ):
        return _null_routing_telemetry("unknown", "invalid_telemetry_payload")

    return {
        "state": "available",
        "event_count": event_count,
        "task_count": task_count,
        "triage_count": triage_count,
        "breaker_event_count": breaker_event_count,
        "outcome_count": outcome_count,
        "l0_route_distribution": l0_dist,
        "adopted_route_distribution": adopted_dist,
        "breaker_recommend_count": breaker_recommend_count,
        "downgrade_violations": downgrade_violations,
        "executed_abort_all_false": executed_abort_all_false,
        "reason": None,
    }


def _format_routing_telemetry_display(
    rt: Mapping[str, Any],
) -> Tuple[str, str, str, str]:
    state = str(rt.get("state") or "unknown")
    reason = rt.get("reason")
    reason_str = str(reason).strip() if isinstance(reason, str) and reason.strip() else ""
    tone = _status_tone(state)

    if state == "available":
        ev = rt["event_count"]
        tk = rt["task_count"]
        tri = rt["triage_count"]
        brk_ev = rt["breaker_event_count"]
        out_ev = rt["outcome_count"]
        brk_rec = rt["breaker_recommend_count"]
        dg = rt["downgrade_violations"]
        eaf = "true" if rt["executed_abort_all_false"] else "false"
        l0 = rt["l0_route_distribution"]
        ad = rt["adopted_route_distribution"]
        metric_val = f"available (events={ev}, tasks={tk})"
        audit_line = (
            f"routing_telemetry: state=available events={ev} tasks={tk} "
            f"triage={tri} breaker_recommend={brk_rec}"
        )
        bar_summary = (
            f"events={ev}, tasks={tk} · triage={tri} breaker={brk_ev} outcome={out_ev} · "
            f"l0(fast={l0['fast']} standard={l0['standard']} mcts={l0['mcts']}) · "
            f"adopted(fast={ad['fast']} standard={ad['standard']} mcts={ad['mcts']}) · "
            f"breaker_recommend={brk_rec} · downgrade_violations={dg} · "
            f"executed_abort_all_false={eaf}"
        )
        return metric_val, audit_line, bar_summary, tone

    suffix = f" ({reason_str})" if reason_str else ""
    metric_val = f"{state}{suffix}" if (state == "unknown" and reason_str) else state
    audit_line = f"routing_telemetry: state={state}{suffix}"
    bar_summary = f"STATE: {state}{suffix} · METRICS: N/A"
    return metric_val, audit_line, bar_summary, tone


def _normalize_dimensions(
    payload: Mapping[str, Any],
    subsystems: Mapping[str, Mapping[str, Any]],
    pending: Mapping[str, Any],
    as_of: str,
    mode: str = "linked",
    source_overrides: Optional[Sequence[Mapping[str, Any]]] = None,
    routing_telemetry: Optional[Mapping[str, Any]] = None,
) -> List[Dict[str, Any]]:
    matched = _match_raw_dimensions(payload.get("dimensions"))
    is_no_link = mode.strip().lower() in ("no-link", "standalone", "offline")
    overrides = (
        list(source_overrides)
        if source_overrides is not None
        else _normalize_source_overrides(payload.get("source_overrides"))
    )
    wf = subsystems["workflow"]
    rag = subsystems["rag-harness"]
    ac = subsystems["agent-context"]
    kevh = subsystems["kev-harness"]
    mcts = subsystems["mcts-dual-system"]

    rt = (
        routing_telemetry
        if routing_telemetry is not None
        else _normalize_routing_telemetry(payload, mode)
    )
    rt_metric_val, rt_audit_line, _rt_bar_summary, rt_tone = (
        _format_routing_telemetry_display(rt)
    )

    dimensions: List[Dict[str, Any]] = []
    for canon in _CANONICAL_DIMENSIONS:
        cid = canon["id"]
        raw = matched.get(cid, {})
        zh = _safe_str(raw.get("zh"), canon["zh"])
        en = _safe_str(raw.get("en"), canon["en"])
        repo = _safe_str(raw.get("repo"), canon["repo"])
        stage = _safe_str(raw.get("stage"), canon["stage"])
        stage_key = canon["stage_key"]

        if cid == "perception":
            default_status = wf["status"]
            caps = wf["capabilities"]
            default_summary = (
                f"triage={caps['triage']}, "
                f"breaker={caps['circuit_breaker']}, "
                f"state_gate={caps['state_gate']}"
            )
            breakers = [
                {
                    "code": "TRI",
                    "name": "triage",
                    "status": caps["triage"],
                    "tone": _status_tone(caps["triage"]),
                },
                {
                    "code": "BRK",
                    "name": "circuit_breaker",
                    "status": caps["circuit_breaker"],
                    "tone": _status_tone(caps["circuit_breaker"]),
                },
                {
                    "code": "GAT",
                    "name": "state_gate",
                    "status": caps["state_gate"],
                    "tone": _status_tone(caps["state_gate"]),
                },
            ]
            metrics = [
                {"label": "TRIAGE", "value": caps["triage"], "tone": _status_tone(caps["triage"])},
                {"label": "BREAKER", "value": caps["circuit_breaker"], "tone": _status_tone(caps["circuit_breaker"])},
                {"label": "STATE_GATE", "value": caps["state_gate"], "tone": _status_tone(caps["state_gate"])},
                {"label": "PENDING_SURF", "value": caps["pending_surface"], "tone": _status_tone(caps["pending_surface"])},
                {"label": "ROUTING_TELEMETRY", "value": rt_metric_val, "tone": rt_tone},
            ]
            anomalies = [
                f"{b['name']}={b['status']}"
                for b in breakers
                if b["tone"] != "ok"
            ]
            if rt["state"] == "unknown":
                anomalies.append(f"routing_telemetry={rt_metric_val}")
            micro: Dict[str, Any] = {"kind": "circuit_breakers", "breakers": breakers}
            audit_cmd, has_redacted = _format_audit_cmd("doctor", is_no_link, overrides, _DOCTOR_OVERRIDE_FLAGS)
            audit_logs = [
                f"workflow[{wf['status']}]: triage={caps['triage']} breaker={caps['circuit_breaker']} gate={caps['state_gate']}",
                f"workflow.dispatch: stage={stage} reason={wf['reason']}",
                rt_audit_line,
            ]
            if has_redacted:
                audit_logs.append("snapshot.overrides: host absolute paths redacted as <path>")

        elif cid == "memory":
            default_status = (
                "available"
                if (rag["status"] == "available" and ac["status"] == "available")
                else rag["status"]
            )
            default_summary = f"rag={rag['status']} ({pending['line']}); ac={ac['status']}"
            p_val = (
                str(pending["count"])
                if pending["count"] is not None
                else pending["ticker_count_label"]
            )
            metrics = [
                {"label": "L1_RAG", "value": rag["status"], "tone": _status_tone(rag["status"])},
                {"label": "L2_AC", "value": ac["status"], "tone": _status_tone(ac["status"])},
                {"label": "PENDING_QUEUE", "value": p_val, "tone": "warn" if pending["ticker_level"] == "alert" else _status_tone(pending["state"])},
                {"label": "SYNC_MODE", "value": pending["source"], "tone": "ok" if pending["source"] != "none" else "unknown"},
            ]
            anomalies = []
            if _status_tone(rag["status"]) != "ok":
                anomalies.append(f"rag-harness status={rag['status']} ({rag['reason']})")
            if _status_tone(ac["status"]) != "ok":
                anomalies.append(f"agent-context status={ac['status']} ({ac['reason']})")
            if pending["ticker_level"] == "alert":
                anomalies.append(f"pending RAG approvals: {pending['count']}")
            elif pending["ticker_level"] in ("unknown", "unavailable"):
                anomalies.append(f"pending queue state={pending['ticker_count_label']}")
            micro = {
                "kind": "dual_buffer",
                "rag_status": rag["status"],
                "rag_tone": _status_tone(rag["status"]),
                "ac_status": ac["status"],
                "ac_tone": _status_tone(ac["status"]),
                "pending_label": p_val,
                "sync_mode": pending["source"],
            }
            audit_cmd, has_redacted = _format_audit_cmd("status", is_no_link, overrides, _STATUS_OVERRIDE_FLAGS)
            audit_logs = [
                f"rag-harness[{rag['status']}]: {pending['line']}",
                f"agent-context[{ac['status']}]: lifecycle={ac['memory_lifecycle']}",
            ]
            if has_redacted:
                audit_logs.append("snapshot.overrides: host absolute paths redacted as <path>")

        elif cid == "reflection":
            default_status = kevh["status"]
            l1_val = (
                "True"
                if kevh["l1_enabled"] is True
                else ("False" if kevh["l1_enabled"] is False else "UNKNOWN")
            )
            priv_val = kevh["private_dir_mode"]
            default_summary = (
                f"status={kevh['status']}, l1_enabled={l1_val}, private_dir={priv_val}"
            )
            metrics = [
                {"label": "SHADOW_STATE", "value": kevh["status"], "tone": _status_tone(kevh["status"])},
                {"label": "L1_ENABLED", "value": l1_val, "tone": "ok" if l1_val == "True" else "shadow"},
                {"label": "PRIVATE_DIR", "value": priv_val, "tone": "warn" if priv_val == "UNSET" else "ok"},
                {"label": "DETAIL", "value": kevh["reason"], "tone": "shadow"},
            ]
            anomalies = []
            if priv_val == "UNSET":
                anomalies.append("KEV_HARNESS_PRIVATE_DIR is UNSET (dormant shadow boundary)")
            if l1_val == "False":
                anomalies.append("System 1 fast-path L1 reflex is disabled (l1_enabled=False)")
            elif l1_val == "UNKNOWN":
                anomalies.append("System 1 L1 reflex flag is UNKNOWN")
            micro = {
                "kind": "sleep_pulse",
                "status": kevh["status"],
                "l1_enabled": l1_val,
                "private_dir": priv_val,
            }
            audit_cmd, has_redacted = _format_audit_cmd("doctor", is_no_link, overrides, _DOCTOR_OVERRIDE_FLAGS)
            audit_logs = [
                f"kev-harness[{kevh['status']}]: l1_enabled={l1_val} private_dir={priv_val}",
                "kev-harness.mode: To-Be/Shadow dormant pulse active",
            ]
            if has_redacted:
                audit_logs.append("snapshot.overrides: host absolute paths redacted as <path>")

        elif cid == "experience":
            default_status = ac["status"]
            stale_c = ac["stale_count"]
            conf_c = ac["conflict_count"]
            draft_c = ac["draft_candidate_count"]
            total_c = ac["total_entries"]
            stale_txt = str(stale_c) if stale_c is not None else "UNKNOWN"
            conf_txt = str(conf_c) if conf_c is not None else "UNKNOWN"
            draft_txt = str(draft_c) if draft_c is not None else "UNKNOWN"
            total_txt = str(total_c) if total_c is not None else "UNKNOWN"
            p_cnt_suffix = f" ({pending['count']})" if pending["count"] is not None else ""
            default_summary = (
                f"stale={stale_txt}, conflicts={conf_txt}, "
                f"pending={pending['state']}{p_cnt_suffix}"
            )
            gauge = _build_health_gauge(stale_c, total_c)
            metrics = [
                {"label": "STALE_ENTRIES", "value": stale_txt, "tone": "warn" if (stale_c is not None and stale_c > 0) else ("ok" if stale_c == 0 else "unknown")},
                {"label": "CONFLICTS", "value": conf_txt, "tone": "off" if (conf_c is not None and conf_c > 0) else ("ok" if conf_c == 0 else "unknown")},
                {"label": "DRAFT_CANDIDATES", "value": draft_txt, "tone": "ok" if draft_c is not None else "unknown"},
                {"label": "TOTAL_ENTRIES", "value": total_txt, "tone": "ok" if total_c is not None else "unknown"},
                {"label": "PENDING", "value": pending["ticker_count_label"], "tone": "warn" if pending["ticker_level"] == "alert" else _status_tone(pending["state"])},
            ]
            anomalies = []
            if stale_c is not None and stale_c > 0:
                anomalies.append(f"stale={stale_c} memory entries flagged for lifecycle decay review")
            elif stale_c is None:
                anomalies.append("stale_count=UNKNOWN (agent-context lifecycle telemetry unavailable)")
            if conf_c is not None and conf_c > 0:
                anomalies.append(f"conflicts={conf_c} unresolved memory conflicts detected")
            if pending["ticker_level"] == "alert":
                anomalies.append(f"pending={pending['count']} RAG approval item(s) awaiting sign-off")
            micro = {
                "kind": "health_gauge",
                "gauge": gauge,
                "stale_text": stale_txt,
                "conflicts_text": conf_txt,
                "pending_text": pending["ticker_count_label"],
            }
            audit_cmd, has_redacted = _format_audit_cmd("pending", is_no_link, overrides, _PENDING_OVERRIDE_FLAGS)
            audit_logs = [
                f"agent-context[{ac['status']}]: stale={stale_txt} conflicts={conf_txt} total={total_txt}",
                f"rag-harness.queue: {pending['line']}",
            ]
            if has_redacted:
                audit_logs.append("snapshot.overrides: host absolute paths redacted as <path>")

        else:  # learning
            default_status = mcts["status"]
            default_summary = f"status={mcts['status']} (L2 MCTS + sleep distillation)"
            metrics = [
                {"label": "SHADOW_STATE", "value": mcts["status"], "tone": _status_tone(mcts["status"])},
                {"label": "ENGINE", "value": "L2 MCTS + sleep distillation", "tone": "shadow"},
                {"label": "DETAIL", "value": mcts["reason"], "tone": "shadow"},
            ]
            anomalies = []
            if mcts["status"] == "shadow":
                anomalies.append("Running in background To-Be/Shadow simulation (read-only observation)")
            elif _status_tone(mcts["status"]) != "ok":
                anomalies.append(f"mcts-dual-system status={mcts['status']} ({mcts['reason']})")
            micro = {
                "kind": "mcts_tree",
                "status": mcts["status"],
                "engine": "L2 MCTS + sleep distillation",
            }
            audit_cmd, has_redacted = _format_audit_cmd("status", is_no_link, overrides, _STATUS_OVERRIDE_FLAGS)
            audit_logs = [
                f"mcts-dual-system[{mcts['status']}]: L2 MCTS + sleep distillation",
                f"mcts-dual-system.detail: reason={mcts['reason']}",
            ]
            if has_redacted:
                audit_logs.append("snapshot.overrides: host absolute paths redacted as <path>")

        status = _safe_str(raw.get("status"), default_status)
        summary = _safe_str(raw.get("summary"), default_summary)

        dimensions.append(
            {
                "id": cid,
                "zh": zh,
                "en": en,
                "repo": repo,
                "stage": stage,
                "stage_key": stage_key,
                "status": status,
                "tone": _status_tone(status),
                "summary": summary,
                "x": canon["x"],
                "y": canon["y"],
                "coord": canon["coord"],
                "metrics": metrics,
                "anomalies": anomalies,
                "micro": micro,
                "audit_cmd": audit_cmd,
                "audit_logs": audit_logs,
            }
        )

    return dimensions


def build_hud_view_model(payload: Mapping[str, Any]) -> Dict[str, Any]:
    """Normalize a raw loop-dashboard/1 payload into a pure HUD view-model."""
    mode = _safe_str(payload.get("mode"), "UNKNOWN")
    as_of = _safe_str(payload.get("as_of"), "UNKNOWN")
    pending = _normalize_pending(payload)
    subsystems = _normalize_subsystems(payload)
    source_overrides = _normalize_source_overrides(payload.get("source_overrides"))
    routing_telemetry = _normalize_routing_telemetry(payload, mode)
    dimensions = _normalize_dimensions(
        payload,
        subsystems,
        pending,
        as_of,
        mode,
        source_overrides=source_overrides,
        routing_telemetry=routing_telemetry,
    )

    audit_feed: List[Dict[str, str]] = []
    for dim in dimensions:
        audit_feed.append({"kind": "cmd", "node_id": dim["id"], "text": dim["audit_cmd"]})
        for line in dim["audit_logs"]:
            audit_feed.append({"kind": "out", "node_id": dim["id"], "text": f"> [{as_of}] {line}"})

    return {
        "mode": mode,
        "as_of": as_of,
        "pending": pending,
        "routing_telemetry": routing_telemetry,
        "subsystems": subsystems,
        "subsystem_order": [name for name, _ in _CANONICAL_SUBSYSTEMS],
        "dimensions": dimensions,
        "edges": list(_TOPOLOGY_EDGES),
        "default_node_id": "experience",
        "audit_feed": audit_feed,
    }


# ---------------------------------------------------------------------------
# Layer 2: HTML / SVG Fragments (strict html.escape for every dynamic value)
# ---------------------------------------------------------------------------


def _esc(value: Any) -> str:
    return html.escape(str(value), quote=True)


def _tone_badge_class(tone: str) -> str:
    return {
        "ok": "badge-ok",
        "shadow": "badge-shadow",
        "warn": "badge-warn",
        "unknown": "badge-unknown",
        "off": "badge-off",
    }.get(tone, "badge-unknown")


def _render_header(vm: Mapping[str, Any]) -> str:
    mode_esc = _esc(vm["mode"])
    as_of_esc = _esc(vm["as_of"])
    return (
        "<header class=\"hud-banner\">"
        "<div class=\"banner-left\">"
        "<span class=\"status-led\" aria-hidden=\"true\">[●]</span>"
        "<div class=\"title-stack\">"
        "<h1 class=\"hud-title\" data-text=\"AI-AGENT-LOOP // NEURAL COGNITIVE HUD\">"
        "AI-AGENT-LOOP // NEURAL COGNITIVE HUD</h1>"
        "<div class=\"hud-sub\">READ-ONLY 5-REPO NEURAL TELEMETRY DECK · "
        "<span class=\"hud-tag\">MEM_ALLOC // 0x7F</span></div>"
        "</div>"
        "</div>"
        "<div class=\"banner-right\">"
        "<div class=\"meta-badges\">"
        f"<span class=\"meta-pill\"><span class=\"meta-k\">MODE</span><strong>{mode_esc}</strong></span>"
        f"<span class=\"meta-pill\"><span class=\"meta-k\">AS-OF</span><strong>{as_of_esc}</strong></span>"
        "</div>"
        "<div class=\"mode-switch\" role=\"tablist\" aria-label=\"Cognitive Layer Filter\">"
        "<button type=\"button\" class=\"mode-btn is-active\" role=\"tab\" "
        "data-filter=\"all\" aria-selected=\"true\" aria-pressed=\"true\">[ ALL ]</button>"
        "<button type=\"button\" class=\"mode-btn\" role=\"tab\" "
        "data-filter=\"as-is\" aria-selected=\"false\" aria-pressed=\"false\">[ AS-IS ACTIVE ]</button>"
        "<button type=\"button\" class=\"mode-btn\" role=\"tab\" "
        "data-filter=\"shadow\" aria-selected=\"false\" aria-pressed=\"false\">[ SHADOW SIM ]</button>"
        "</div>"
        "</div>"
        "</header>"
    )


def _render_svg_micro(dim: Mapping[str, Any]) -> str:
    """Render compact SVG micro-visualization centered inside a 168x92 node box."""
    micro = dim["micro"]
    kind = micro["kind"]

    if kind in ("circuit_breakers", "breakers"):
        parts: List[str] = ["<g class=\"svg-micro svg-micro-breakers\" transform=\"translate(-68, 10)\">"]
        for idx, brk in enumerate(micro["breakers"]):
            ox = idx * 46
            is_on = brk["tone"] == "ok"
            fill_cls = "brk-on" if is_on else ("brk-warn" if brk["tone"] == "warn" else "brk-off")
            knob_x = ox + (24 if is_on else 6)
            parts.append(
                f"<rect class=\"brk-track {fill_cls}\" x=\"{ox}\" y=\"0\" width=\"38\" height=\"14\" rx=\"2\"/>"
                f"<rect class=\"brk-knob {fill_cls}\" x=\"{knob_x}\" y=\"2\" width=\"10\" height=\"10\" rx=\"1\"/>"
                f"<text class=\"svg-micro-lbl\" x=\"{ox + 19}\" y=\"24\" text-anchor=\"middle\">{_esc(brk['code'])}</text>"
            )
        parts.append("</g>")
        return "".join(parts)

    if kind in ("dual_buffer", "buffer"):
        rag_cls = "buf-ok" if micro["rag_tone"] == "ok" else "buf-warn"
        ac_cls = "buf-ok" if micro["ac_tone"] == "ok" else "buf-warn"
        return (
            "<g class=\"svg-micro svg-micro-buffer\" transform=\"translate(-70, 8)\">"
            f"<rect class=\"buf-bar {rag_cls}\" x=\"0\" y=\"0\" width=\"62\" height=\"9\" rx=\"1\"/>"
            f"<rect class=\"buf-bar {ac_cls}\" x=\"0\" y=\"13\" width=\"62\" height=\"9\" rx=\"1\"/>"
            "<text class=\"svg-micro-lbl\" x=\"31\" y=\"7\" text-anchor=\"middle\">L1 RAG</text>"
            "<text class=\"svg-micro-lbl\" x=\"31\" y=\"20\" text-anchor=\"middle\">L2 AC</text>"
            "<polyline class=\"buf-heartbeat\" points=\"72,12 84,12 90,3 97,21 104,7 110,12 138,12\"/>"
            "</g>"
        )

    if kind in ("sleep_pulse", "dormant"):
        priv = micro["private_dir"]
        priv_cls = "svg-pill-warn" if priv == "UNSET" else "svg-pill-ok"
        return (
            "<g class=\"svg-micro svg-micro-dormant\" transform=\"translate(-70, 8)\">"
            "<circle class=\"dormant-ring\" cx=\"18\" cy=\"12\" r=\"10\"/>"
            "<circle class=\"dormant-core\" cx=\"18\" cy=\"12\" r=\"3\"/>"
            f"<rect class=\"{priv_cls}\" x=\"38\" y=\"3\" width=\"96\" height=\"18\" rx=\"2\"/>"
            f"<text class=\"svg-micro-lbl\" x=\"86\" y=\"15\" text-anchor=\"middle\">DIR:{_esc(priv[:10])}</text>"
            "</g>"
        )

    if kind == "health_gauge":
        gauge = micro["gauge"]
        total = max(1, int(gauge["total_segments"]))
        amber = int(gauge["amber_count"]) if gauge["known"] else 0
        if total <= 10:
            cols = total
            rows = 1
            gap_x = 3.0
            gap_y = 0.0
            cell_h = 12.0
        elif total <= 24:
            rows = 2
            cols = (total + rows - 1) // rows
            gap_x = 2.0
            gap_y = 2.0
            cell_h = 6.5
        else:
            rows = min(6, max(3, (total + 23) // 24))
            cols = (total + rows - 1) // rows
            gap_x = 1.2
            gap_y = 1.5
            cell_h = max(1.5, (16.0 - (rows - 1) * gap_y) / rows)

        cell_w = max(1.5, (138.0 - max(0, cols - 1) * gap_x) / cols)
        parts = ["<g class=\"svg-micro svg-micro-gauge\" transform=\"translate(-70, 9)\">"]
        for i in range(total):
            col = i % cols
            row = i // cols
            rx = round(col * (cell_w + gap_x), 2)
            ry = round(row * (cell_h + gap_y), 2)
            if not gauge["known"]:
                seg_cls = "svg-seg-unk"
                seg_kind = "unknown"
            elif i < amber:
                seg_cls = "svg-seg-warn"
                seg_kind = "stale"
            else:
                seg_cls = "svg-seg-ok"
                seg_kind = "ok"
            parts.append(
                f"<rect class=\"svg-seg {seg_cls}\" data-seg=\"{seg_kind}\" "
                f"x=\"{rx}\" y=\"{ry}\" width=\"{round(cell_w, 2)}\" height=\"{round(cell_h, 2)}\" rx=\"1\"/>"
            )
        parts.append(
            f"<text class=\"svg-micro-lbl\" x=\"69\" y=\"27\" text-anchor=\"middle\">{_esc(gauge['label'])}</text>"
            "</g>"
        )
        return "".join(parts)

    # learning: miniature MCTS search tree
    return (
        "<g class=\"svg-micro svg-micro-mcts\" transform=\"translate(-70, 6)\">"
        "<line class=\"mcts-edge\" x1=\"34\" y1=\"4\" x2=\"16\" y2=\"16\"/>"
        "<line class=\"mcts-edge mcts-edge-hot\" x1=\"34\" y1=\"4\" x2=\"52\" y2=\"16\"/>"
        "<line class=\"mcts-edge\" x1=\"16\" y1=\"16\" x2=\"8\" y2=\"26\"/>"
        "<line class=\"mcts-edge\" x1=\"16\" y1=\"16\" x2=\"24\" y2=\"26\"/>"
        "<line class=\"mcts-edge\" x1=\"52\" y1=\"16\" x2=\"44\" y2=\"26\"/>"
        "<line class=\"mcts-edge mcts-edge-hot\" x1=\"52\" y1=\"16\" x2=\"60\" y2=\"26\"/>"
        "<circle class=\"mcts-node mcts-node-hot\" cx=\"34\" cy=\"4\" r=\"3\"/>"
        "<circle class=\"mcts-node\" cx=\"16\" cy=\"16\" r=\"2.5\"/>"
        "<circle class=\"mcts-node mcts-node-hot\" cx=\"52\" cy=\"16\" r=\"2.5\"/>"
        "<circle class=\"mcts-node\" cx=\"8\" cy=\"26\" r=\"2\"/>"
        "<circle class=\"mcts-node\" cx=\"24\" cy=\"26\" r=\"2\"/>"
        "<circle class=\"mcts-node\" cx=\"44\" cy=\"26\" r=\"2\"/>"
        "<circle class=\"mcts-node mcts-node-hot\" cx=\"60\" cy=\"26\" r=\"2.5\"/>"
        "<text class=\"svg-micro-lbl\" x=\"104\" y=\"18\" text-anchor=\"middle\">L2 MCTS</text>"
        "</g>"
    )


def _render_topology_svg(vm: Mapping[str, Any]) -> str:
    edges_svg: List[str] = []
    for edge in vm["edges"]:
        is_shadow = edge["stage_key"] == "shadow"
        edge_cls = "edge-shadow" if is_shadow else "edge-asis"
        marker = "url(#arrow-purple)" if is_shadow else "url(#arrow-cyan)"
        eid = _esc(edge["id"])
        efrom = _esc(edge["from"])
        eto = _esc(edge["to"])
        epath = _esc(edge["path"])
        edges_svg.append(
            f"<g class=\"topo-edge {edge_cls}\" data-edge-id=\"{eid}\" "
            f"data-from=\"{efrom}\" data-to=\"{eto}\" data-stage=\"{_esc(edge['stage_key'])}\">"
            f"<path class=\"edge-base\" d=\"{epath}\" marker-end=\"{marker}\"/>"
        )
        if not is_shadow:
            edges_svg.append(
                f"<path class=\"edge-stream\" d=\"{epath}\"/>"
            )
        edges_svg.append("</g>")

    nodes_svg: List[str] = []
    default_id = vm["default_node_id"]
    for dim in vm["dimensions"]:
        did = _esc(dim["id"])
        stage_key = _esc(dim["stage_key"])
        is_shadow = dim["stage_key"] == "shadow"
        sel_cls = " is-selected" if dim["id"] == default_id else ""
        stage_cls = "node-shadow" if is_shadow else "node-asis"
        tone_cls = f"tone-{_esc(dim['tone'])}"
        zh = _esc(dim["zh"])
        en = _esc(dim["en"])
        status = _esc(dim["status"])
        aria = _esc(f"{dim['zh']} {dim['en']} ({dim['stage']}, {dim['status']})")
        hatch_layer = (
            "<polygon class=\"node-hatch\" points=\"-80,-44 70,-44 82,-32 82,44 -70,44 -82,32\"/>"
            if is_shadow
            else ""
        )
        nodes_svg.append(
            f"<g class=\"topo-node {stage_cls} {tone_cls}{sel_cls}\" "
            f"transform=\"translate({dim['x']}, {dim['y']})\" "
            f"tabindex=\"0\" role=\"button\" aria-label=\"{aria}\" "
            f"data-node-id=\"{did}\" data-stage=\"{stage_key}\">"
            "<polygon class=\"node-frame\" points=\"-82,-46 70,-46 84,-32 84,46 -70,46 -84,32\"/>"
            f"{hatch_layer}"
            f"<circle class=\"node-led {tone_cls}\" cx=\"-68\" cy=\"-30\" r=\"4\"/>"
            f"<text class=\"node-zh\" x=\"-58\" y=\"-25\">{zh}</text>"
            f"<text class=\"node-status\" x=\"72\" y=\"-26\" text-anchor=\"end\">{status[:12]}</text>"
            f"<text class=\"node-en\" x=\"-70\" y=\"-10\">{en[:24]}</text>"
            "<line class=\"node-sep\" x1=\"-72\" y1=\"-2\" x2=\"72\" y2=\"-2\"/>"
            f"{_render_svg_micro(dim)}"
            "</g>"
        )

    return (
        "<div class=\"topology-wrap\">"
        "<svg class=\"neural-svg\" viewBox=\"0 0 640 440\" role=\"img\" "
        "aria-label=\"AI-AGENT-LOOP 5-Dimension Neural Cognitive Topology\">"
        "<defs>"
        "<filter id=\"glow-cyan\" x=\"-30%\" y=\"-30%\" width=\"160%\" height=\"160%\">"
        "<feGaussianBlur stdDeviation=\"2.6\" result=\"blur\"/>"
        "<feMerge><feMergeNode in=\"blur\"/><feMergeNode in=\"SourceGraphic\"/></feMerge>"
        "</filter>"
        "<filter id=\"glow-purple\" x=\"-30%\" y=\"-30%\" width=\"160%\" height=\"160%\">"
        "<feGaussianBlur stdDeviation=\"2.8\" result=\"blur\"/>"
        "<feMerge><feMergeNode in=\"blur\"/><feMergeNode in=\"SourceGraphic\"/></feMerge>"
        "</filter>"
        "<pattern id=\"shadow-hatch\" width=\"8\" height=\"8\" patternUnits=\"userSpaceOnUse\" patternTransform=\"rotate(45)\">"
        "<line x1=\"0\" y1=\"0\" x2=\"0\" y2=\"8\" stroke=\"rgba(185,103,255,0.28)\" stroke-width=\"2\"/>"
        "</pattern>"
        "<marker id=\"arrow-cyan\" viewBox=\"0 0 10 10\" refX=\"8\" refY=\"5\" markerWidth=\"6\" markerHeight=\"6\" orient=\"auto-start-reverse\">"
        "<path d=\"M 0 1 L 10 5 L 0 9 z\" fill=\"#00f0ff\"/>"
        "</marker>"
        "<marker id=\"arrow-purple\" viewBox=\"0 0 10 10\" refX=\"8\" refY=\"5\" markerWidth=\"6\" markerHeight=\"6\" orient=\"auto-start-reverse\">"
        "<path d=\"M 0 1 L 10 5 L 0 9 z\" fill=\"#b967ff\"/>"
        "</marker>"
        "</defs>"
        "<g class=\"svg-hud-decor\" aria-hidden=\"true\">"
        "<text class=\"hud-coord\" x=\"12\" y=\"18\">+ X:042 Y:118</text>"
        "<text class=\"hud-coord\" x=\"628\" y=\"18\" text-anchor=\"end\">NET://5-NODE MESH +</text>"
        "<text class=\"hud-coord\" x=\"12\" y=\"432\">+ SOLID=As-Is // DASHED=To-Be/Shadow</text>"
        "<text class=\"hud-coord\" x=\"628\" y=\"432\" text-anchor=\"end\">MEM_ALLOC // 0x7F +</text>"
        "</g>"
        f"<g class=\"edges-layer\">{''.join(edges_svg)}</g>"
        f"<g class=\"nodes-layer\">{''.join(nodes_svg)}</g>"
        "</svg>"
        "</div>"
    )


def _render_static_dim_strip(vm: Mapping[str, Any]) -> str:
    cards: List[str] = []
    default_id = vm["default_node_id"]
    for dim in vm["dimensions"]:
        did = _esc(dim["id"])
        sel_cls = " is-selected" if dim["id"] == default_id else ""
        stage_cls = "strip-shadow" if dim["stage_key"] == "shadow" else "strip-asis"
        b_cls = _tone_badge_class(dim["tone"])
        cards.append(
            f"<article class=\"dim-strip-card {stage_cls}{sel_cls}\" "
            f"data-node-id=\"{did}\" data-stage=\"{_esc(dim['stage_key'])}\" tabindex=\"0\">"
            "<div class=\"strip-head\">"
            f"<span class=\"strip-title\">{_esc(dim['zh'])} · {_esc(dim['en'])}</span>"
            f"<span class=\"badge {b_cls}\">{_esc(dim['status'])}</span>"
            "</div>"
            f"<div class=\"strip-meta\"><code>{_esc(dim['repo'])}</code> · <strong>{_esc(dim['stage'])}</strong></div>"
            f"<p class=\"strip-summary\">{_esc(dim['summary'])}</p>"
            "</article>"
        )
    return f"<div class=\"dim-strip-grid\">{''.join(cards)}</div>"


def _render_inspector_health_gauge(gauge: Mapping[str, Any]) -> str:
    segs: List[str] = []
    if not gauge["known"]:
        for _ in range(gauge["total_segments"]):
            segs.append("<span class=\"health-seg seg-unknown\" data-seg=\"unknown\"></span>")
    else:
        for _ in range(gauge["amber_count"]):
            segs.append("<span class=\"health-seg seg-amber\" data-seg=\"stale\"></span>")
        for _ in range(gauge["ok_count"]):
            segs.append("<span class=\"health-seg seg-ok\" data-seg=\"ok\"></span>")
    return (
        "<div class=\"gauge-box\">"
        "<div class=\"gauge-head\">"
        "<span class=\"gauge-title\">&gt; HEALTH GAUGE</span>"
        f"<span class=\"gauge-label\">{_esc(gauge['label'])}</span>"
        "</div>"
        f"<div class=\"health-bar\" role=\"img\" aria-label=\"{_esc(gauge['label'])}\">{''.join(segs)}</div>"
        "</div>"
    )


def _render_inspector(vm: Mapping[str, Any]) -> str:
    target = vm["dimensions"][0]
    for dim in vm["dimensions"]:
        if dim["id"] == vm["default_node_id"]:
            target = dim
            break

    b_cls = _tone_badge_class(target["tone"])
    visual_html = ""
    if target["micro"]["kind"] == "health_gauge":
        visual_html = _render_inspector_health_gauge(target["micro"]["gauge"])

    kv_items: List[str] = []
    for metric in target["metrics"]:
        m_tone = _esc(metric["tone"])
        kv_items.append(
            f"<div class=\"kv-cell tone-{m_tone}\">"
            f"<dt>{_esc(metric['label'])}</dt>"
            f"<dd>{_esc(metric['value'])}</dd>"
            "</div>"
        )

    anomalies = target["anomalies"]
    if anomalies:
        anom_items = "".join(f"<li>{_esc(a)}</li>" for a in anomalies)
    else:
        anom_items = "<li class=\"anom-ok\">No active anomalies detected in snapshot.</li>"

    return (
        "<section class=\"hud-panel inspector-panel\" aria-label=\"Diagnostic Inspector\">"
        "<div class=\"panel-head\">"
        "<span class=\"panel-tag\">DIAG://INSPECTOR</span>"
        "<span class=\"hud-marker\">+ LOCKED TARGET</span>"
        "</div>"
        "<div class=\"inspector-title-row\">"
        f"<h2 id=\"insp-target\" class=\"insp-target\">&gt; TARGET: {_esc(target['zh'])} · {_esc(target['en'])}</h2>"
        f"<span id=\"insp-status\" class=\"badge {b_cls}\">{_esc(target['status'])}</span>"
        "</div>"
        "<div class=\"insp-meta\">"
        f"<span>&gt; REPO: <code id=\"insp-repo\">{_esc(target['repo'])}</code></span>"
        f"<span>STAGE: <strong id=\"insp-stage\">{_esc(target['stage'])}</strong></span>"
        "</div>"
        f"<div id=\"insp-visual\" class=\"insp-visual\">{visual_html}</div>"
        f"<dl id=\"insp-metrics\" class=\"kv-grid\">{''.join(kv_items)}</dl>"
        f"<p id=\"insp-summary\" class=\"insp-summary\">{_esc(target['summary'])}</p>"
        "<div class=\"insp-anom-block\">"
        "<div class=\"anom-head\">&gt; DIAGNOSTIC SIGNALS</div>"
        f"<ul id=\"insp-anomalies\" class=\"anomaly-list\">{anom_items}</ul>"
        "</div>"
        "</section>"
    )


def _render_audit_console(vm: Mapping[str, Any]) -> str:
    lines: List[str] = []
    for entry in vm["audit_feed"]:
        cls = "term-cmd" if entry["kind"] == "cmd" else "term-out"
        lines.append(
            f"<div class=\"term-line {cls}\" data-node-id=\"{_esc(entry['node_id'])}\">{_esc(entry['text'])}</div>"
        )
    return (
        "<section class=\"hud-panel console-panel\" aria-label=\"Mini Audit Console\">"
        "<div class=\"panel-head\">"
        "<span class=\"panel-tag\">AUDIT://CONSOLE</span>"
        "<span class=\"hud-marker\">READ-ONLY TTY0</span>"
        "</div>"
        f"<div id=\"audit-log\" class=\"term-body\" role=\"log\" aria-live=\"polite\">{''.join(lines)}</div>"
        "</section>"
    )


def _render_ticker(vm: Mapping[str, Any]) -> str:
    p = vm["pending"]
    level_cls = f"ticker-{_esc(p['ticker_level'])}"
    return (
        f"<section class=\"hud-panel ticker-bar {level_cls}\" aria-label=\"Pending RAG Approvals Queue\">"
        "<div class=\"ticker-left\">"
        "<span class=\"panel-tag\">QUEUE://02</span>"
        f"<span class=\"ticker-count\">PENDING RAG APPROVALS: [ <strong>{_esc(p['ticker_count_label'])}</strong> ]</span>"
        "</div>"
        "<div class=\"ticker-mid\">"
        f"<span class=\"ticker-status\">{_esc(p['ticker_status'])}</span>"
        "</div>"
        "<div class=\"ticker-right\">"
        f"<span class=\"ticker-line\">{_esc(p['line'])}</span>"
        f"<span class=\"ticker-src\">SRC:{_esc(p['source'])}</span>"
        "</div>"
        "</section>"
    )


def _render_routing_telemetry_bar(vm: Mapping[str, Any]) -> str:
    rt = vm["routing_telemetry"]
    _metric_val, _audit_line, bar_summary, tone = _format_routing_telemetry_display(rt)
    b_cls = _tone_badge_class(tone)
    return (
        f"<section class=\"hud-panel routing-bar tone-{_esc(tone)}\" aria-label=\"Routing Telemetry\">"
        "<div class=\"routing-left\">"
        "<span class=\"panel-tag\">ROUTING_TELEMETRY</span>"
        f"<span class=\"badge {b_cls}\">{_esc(rt['state'])}</span>"
        "</div>"
        "<div class=\"routing-right\">"
        f"<span class=\"routing-summary\">{_esc(bar_summary)}</span>"
        "</div>"
        "</section>"
    )


def _render_subsystems_table(vm: Mapping[str, Any]) -> str:
    rows: List[str] = []
    for name in vm["subsystem_order"]:
        sub = vm["subsystems"][name]
        b_cls = _tone_badge_class(sub["tone"])
        rows.append(
            "<tr>"
            f"<td><code>{_esc(sub['name'])}</code></td>"
            f"<td>{_esc(sub['stage'])}</td>"
            f"<td><span class=\"badge {b_cls}\">{_esc(sub['status'])}</span></td>"
            f"<td>{_esc(sub['reason'])}</td>"
            "</tr>"
        )
    return (
        "<section class=\"hud-panel nodes-panel\" aria-label=\"Subsystem Inventory\">"
        "<div class=\"panel-head\">"
        "<span class=\"panel-tag\">NODES://03 · SUBSYSTEM MATRIX</span>"
        "<span class=\"hud-marker\">+ 5 REPOSITORIES</span>"
        "</div>"
        "<div class=\"table-wrap\">"
        "<table class=\"sub-table\">"
        "<thead><tr><th>Subsystem</th><th>Stage</th><th>Status</th><th>Detail</th></tr></thead>"
        f"<tbody>{''.join(rows)}</tbody>"
        "</table>"
        "</div>"
        "</section>"
    )


# ---------------------------------------------------------------------------
# Layer 3: Page Assembler (Safe JSON, Offline CSS, Single ES6 IIFE)
# ---------------------------------------------------------------------------


def _json_for_script(data: Any) -> str:
    """Serialize JSON safely for embedding inside a <script> tag."""
    raw = json.dumps(data, ensure_ascii=False, separators=(",", ":"))
    return (
        raw.replace("&", "\\u0026")
        .replace("<", "\\u003c")
        .replace(">", "\\u003e")
        .replace("\u2028", "\\u2028")
        .replace("\u2029", "\\u2029")
    )


_HUD_CSS = """
:root {
  --bg: #07080f;
  --panel: #0d1021;
  --panel-alt: #121730;
  --border: rgba(0, 240, 255, 0.34);
  --border-purple: rgba(185, 103, 255, 0.45);
  --neon-cyan: #00f0ff;
  --neon-magenta: #ff2a85;
  --neon-yellow: #fcee0a;
  --neon-purple: #b967ff;
  --neon-amber: #ffae00;
  --text: #e6faff;
  --muted: #8ab4c9;
  --font-hud: "Orbitron", "Michroma", "Taipei Sans TC", "GenSekiGothic TW", sans-serif;
  --font-title: "Chakra Petch", "Rajdhani", "GenSekiGothic TW", "Taipei Sans TC", sans-serif;
  --font-mono: "Share Tech Mono", "JetBrains Mono", ui-monospace, SFMono-Regular, Menlo, monospace;
}
* { box-sizing: border-box; }
html, body {
  margin: 0;
  padding: 0;
  min-height: 100vh;
  background-color: var(--bg);
  color: var(--text);
  font-family: var(--font-title);
  line-height: 1.45;
}
body {
  padding: 18px 20px 28px;
  background-image:
    radial-gradient(circle at 12% 8%, rgba(0, 240, 255, 0.12), transparent 38%),
    radial-gradient(circle at 88% 12%, rgba(255, 42, 133, 0.10), transparent 36%),
    radial-gradient(circle at 50% 96%, rgba(185, 103, 255, 0.10), transparent 40%),
    repeating-linear-gradient(0deg, rgba(0, 240, 255, 0.03) 0px, rgba(0, 240, 255, 0.03) 1px, transparent 1px, transparent 32px),
    repeating-linear-gradient(90deg, rgba(0, 240, 255, 0.03) 0px, rgba(0, 240, 255, 0.03) 1px, transparent 1px, transparent 32px);
  position: relative;
}
.scanlines {
  position: fixed;
  inset: 0;
  pointer-events: none;
  z-index: 900;
  background: repeating-linear-gradient(
    180deg,
    rgba(0, 240, 255, 0.04) 0px,
    rgba(0, 240, 255, 0.04) 1px,
    rgba(7, 8, 15, 0.05) 1px,
    rgba(7, 8, 15, 0.05) 3px
  );
  opacity: 0.7;
}
.vignette {
  position: fixed;
  inset: 0;
  pointer-events: none;
  z-index: 899;
  background: radial-gradient(circle at 50% 50%, transparent 58%, rgba(3, 4, 10, 0.72) 100%);
}
.hud-shell {
  max-width: 1520px;
  margin: 0 auto;
  display: flex;
  flex-direction: column;
  gap: 14px;
  position: relative;
  z-index: 2;
}
.hud-banner {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
  padding: 12px 18px;
  background: linear-gradient(135deg, rgba(13, 16, 33, 0.96), rgba(18, 23, 48, 0.92));
  border: 1px solid var(--border);
  clip-path: polygon(0 0, calc(100% - 14px) 0, 100% 14px, 100% 100%, 14px 100%, 0 calc(100% - 14px));
  box-shadow: 0 0 20px rgba(0, 240, 255, 0.12), inset 0 0 18px rgba(0, 240, 255, 0.06);
}
.banner-left {
  display: flex;
  align-items: center;
  gap: 12px;
}
.status-led {
  font-family: var(--font-mono);
  color: var(--neon-cyan);
  font-size: 1rem;
  text-shadow: 0 0 10px var(--neon-cyan);
  animation: hudPulse 2.4s ease-in-out infinite;
}
.hud-title {
  margin: 0;
  font-family: var(--font-hud);
  font-size: clamp(0.95rem, 1.55vw, 1.32rem);
  letter-spacing: 0.1em;
  color: var(--text);
  text-shadow: 1px 0 0 rgba(255, 42, 133, 0.78), -1px 0 0 rgba(0, 240, 255, 0.82);
  animation: titleGlitch 12s infinite;
}
.hud-sub {
  font-family: var(--font-mono);
  font-size: 0.72rem;
  color: var(--muted);
  letter-spacing: 0.06em;
}
.hud-tag { color: var(--neon-cyan); }
.banner-right {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 10px;
}
.meta-badges {
  display: flex;
  gap: 8px;
  font-family: var(--font-mono);
  font-size: 0.76rem;
}
.meta-pill {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 4px 10px;
  background: rgba(7, 8, 15, 0.78);
  border: 1px solid rgba(0, 240, 255, 0.35);
  color: var(--text);
}
.meta-k { color: var(--muted); font-size: 0.68rem; }
.mode-switch {
  display: inline-flex;
  gap: 4px;
  padding: 3px;
  background: rgba(7, 8, 15, 0.85);
  border: 1px solid var(--border);
}
.mode-btn {
  appearance: none;
  background: transparent;
  border: 1px solid transparent;
  color: var(--muted);
  font-family: var(--font-mono);
  font-size: 0.74rem;
  padding: 5px 10px;
  cursor: pointer;
  letter-spacing: 0.05em;
  transition: background-color 0.15s ease, color 0.15s ease, border-color 0.15s ease;
}
.mode-btn:hover, .mode-btn:focus-visible {
  color: var(--neon-cyan);
  border-color: rgba(0, 240, 255, 0.45);
  outline: none;
}
.mode-btn.is-active {
  background: rgba(0, 240, 255, 0.16);
  border-color: var(--neon-cyan);
  color: var(--neon-cyan);
  box-shadow: 0 0 10px rgba(0, 240, 255, 0.25);
}
.mode-btn[data-filter="shadow"].is-active {
  background: rgba(185, 103, 255, 0.2);
  border-color: var(--neon-purple);
  color: #e9d5ff;
  box-shadow: 0 0 12px rgba(185, 103, 255, 0.35);
}
.command-deck {
  display: grid;
  grid-template-columns: minmax(0, 1.38fr) minmax(320px, 1fr);
  gap: 14px;
  align-items: stretch;
}
.deck-right {
  display: flex;
  flex-direction: column;
  gap: 14px;
  min-width: 0;
}
.hud-panel {
  background: linear-gradient(160deg, rgba(13, 16, 33, 0.94), rgba(10, 13, 26, 0.96));
  border: 1px solid var(--border);
  padding: 14px 16px;
  position: relative;
  clip-path: polygon(0 0, calc(100% - 12px) 0, 100% 12px, 100% 100%, 12px 100%, 0 calc(100% - 12px));
  box-shadow: 0 0 16px rgba(0, 240, 255, 0.08);
}
.panel-head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  margin-bottom: 10px;
  padding-bottom: 6px;
  border-bottom: 1px solid rgba(0, 240, 255, 0.18);
}
.panel-tag {
  font-family: var(--font-hud);
  font-size: 0.78rem;
  letter-spacing: 0.1em;
  color: var(--neon-cyan);
}
.hud-marker {
  font-family: var(--font-mono);
  font-size: 0.7rem;
  color: var(--muted);
}
.topology-wrap {
  background: radial-gradient(circle at 50% 45%, rgba(18, 26, 52, 0.75), rgba(7, 8, 15, 0.92));
  border: 1px solid rgba(0, 240, 255, 0.22);
  padding: 6px;
  margin-bottom: 12px;
}
.neural-svg {
  width: 100%;
  height: auto;
  display: block;
}
.hud-coord {
  font-family: var(--font-mono);
  font-size: 9px;
  fill: rgba(138, 180, 201, 0.65);
  letter-spacing: 0.08em;
}
.topo-edge { transition: opacity 0.18s ease; }
.edge-base {
  fill: none;
  stroke-width: 2;
  stroke-linecap: round;
}
.edge-asis .edge-base {
  stroke: rgba(0, 240, 255, 0.68);
  filter: url(#glow-cyan);
}
.edge-stream {
  fill: none;
  stroke: #a8fbff;
  stroke-width: 2.6;
  stroke-dasharray: 7 24;
  stroke-linecap: round;
  animation: streamFlow 2.6s linear infinite;
}
.edge-shadow .edge-base {
  stroke: rgba(185, 103, 255, 0.76);
  stroke-dasharray: 6 5;
  filter: url(#glow-purple);
  animation: shadowPulse 3.2s ease-in-out infinite;
}
.topo-node {
  cursor: pointer;
  transition: opacity 0.18s ease, transform 0.18s ease;
  outline: none;
}
.node-frame {
  fill: #0d1021;
  stroke-width: 1.6;
}
.node-asis .node-frame {
  stroke: rgba(0, 240, 255, 0.75);
}
.node-shadow .node-frame {
  stroke: rgba(185, 103, 255, 0.85);
  stroke-dasharray: 5 3;
}
.node-hatch {
  fill: url(#shadow-hatch);
  pointer-events: none;
}
.topo-node:hover .node-frame,
.topo-node:focus-visible .node-frame,
.topo-node.is-selected .node-frame {
  stroke-width: 2.6;
  filter: url(#glow-cyan);
}
.topo-node.node-shadow.is-selected .node-frame {
  filter: url(#glow-purple);
}
.node-led.tone-ok { fill: var(--neon-cyan); }
.node-led.tone-shadow { fill: var(--neon-purple); }
.node-led.tone-warn { fill: var(--neon-yellow); }
.node-led.tone-unknown, .node-led.tone-off { fill: var(--neon-magenta); }
.node-zh {
  font-family: var(--font-title);
  font-size: 13px;
  font-weight: 700;
  fill: var(--text);
}
.node-en {
  font-family: var(--font-mono);
  font-size: 9px;
  fill: var(--muted);
}
.node-status {
  font-family: var(--font-mono);
  font-size: 8.5px;
  fill: var(--neon-cyan);
  text-transform: uppercase;
}
.node-shadow .node-status { fill: #d8b4fe; }
.node-sep { stroke: rgba(0, 240, 255, 0.22); stroke-width: 1; }
.svg-micro-lbl {
  font-family: var(--font-mono);
  font-size: 7.5px;
  fill: var(--text);
}
.brk-track.brk-on { fill: rgba(0, 240, 255, 0.22); stroke: var(--neon-cyan); stroke-width: 1; }
.brk-track.brk-warn { fill: rgba(252, 238, 10, 0.2); stroke: var(--neon-yellow); stroke-width: 1; }
.brk-track.brk-off { fill: rgba(255, 42, 133, 0.2); stroke: var(--neon-magenta); stroke-width: 1; }
.brk-knob.brk-on { fill: var(--neon-cyan); }
.brk-knob.brk-warn { fill: var(--neon-yellow); }
.brk-knob.brk-off { fill: var(--neon-magenta); }
.buf-bar.buf-ok { fill: rgba(0, 240, 255, 0.25); stroke: var(--neon-cyan); stroke-width: 1; }
.buf-bar.buf-warn { fill: rgba(255, 42, 133, 0.22); stroke: var(--neon-magenta); stroke-width: 1; }
.buf-heartbeat {
  fill: none;
  stroke: var(--neon-cyan);
  stroke-width: 1.5;
  stroke-dasharray: 84;
  animation: heartbeatDraw 2.8s linear infinite;
}
.dormant-ring {
  fill: none;
  stroke: var(--neon-purple);
  stroke-width: 1.5;
  stroke-dasharray: 3 2;
  animation: shadowPulse 2.8s ease-in-out infinite;
}
.dormant-core { fill: var(--neon-purple); }
.svg-pill-warn { fill: rgba(255, 174, 0, 0.2); stroke: var(--neon-amber); stroke-width: 1; }
.svg-pill-ok { fill: rgba(185, 103, 255, 0.2); stroke: var(--neon-purple); stroke-width: 1; }
.svg-seg-warn { fill: var(--neon-amber); }
.svg-seg-ok { fill: rgba(0, 240, 255, 0.35); stroke: rgba(0, 240, 255, 0.65); stroke-width: 0.6; }
.svg-seg-unk { fill: rgba(255, 42, 133, 0.25); stroke: rgba(255, 42, 133, 0.6); stroke-width: 0.6; }
.mcts-edge { stroke: rgba(185, 103, 255, 0.45); stroke-width: 1.1; }
.mcts-edge-hot { stroke: var(--neon-purple); stroke-width: 1.6; animation: shadowPulse 2.2s ease-in-out infinite; }
.mcts-node { fill: rgba(185, 103, 255, 0.45); }
.mcts-node-hot { fill: #f3e8ff; animation: shadowPulse 2.2s ease-in-out infinite; }
.is-dimmed { opacity: 0.18 !important; }
.is-connected .edge-base { stroke-width: 3; opacity: 1; }
.command-deck[data-mode="as-is"] .node-shadow,
.command-deck[data-mode="as-is"] .edge-shadow,
.command-deck[data-mode="as-is"] .strip-shadow { opacity: 0.16; }
.command-deck[data-mode="shadow"] .node-asis,
.command-deck[data-mode="shadow"] .edge-asis,
.command-deck[data-mode="shadow"] .strip-asis { opacity: 0.16; }
.command-deck[data-mode="shadow"] .node-shadow .node-frame {
  stroke: #e9d5ff;
  filter: url(#glow-purple);
}
.dim-strip-grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(150px, 1fr));
  gap: 8px;
}
.dim-strip-card {
  background: rgba(7, 8, 15, 0.72);
  border: 1px solid rgba(0, 240, 255, 0.24);
  padding: 8px 10px;
  cursor: pointer;
  transition: border-color 0.15s ease, opacity 0.18s ease;
}
.dim-strip-card.strip-shadow { border-color: var(--border-purple); }
.dim-strip-card.is-selected,
.dim-strip-card:hover {
  border-color: var(--neon-cyan);
  box-shadow: 0 0 10px rgba(0, 240, 255, 0.18);
}
.strip-head {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 6px;
  margin-bottom: 4px;
}
.strip-title { font-size: 0.78rem; font-weight: 700; }
.strip-meta { font-family: var(--font-mono); font-size: 0.68rem; color: var(--muted); }
.strip-summary {
  margin: 4px 0 0;
  font-family: var(--font-mono);
  font-size: 0.68rem;
  color: #cbefff;
  word-break: break-word;
}
.inspector-title-row {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 8px;
  flex-wrap: wrap;
}
.insp-target {
  margin: 0;
  font-family: var(--font-title);
  font-size: 1.05rem;
  color: var(--neon-cyan);
  text-shadow: 0 0 10px rgba(0, 240, 255, 0.35);
}
.insp-meta {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  gap: 8px;
  margin: 6px 0 10px;
  font-family: var(--font-mono);
  font-size: 0.76rem;
  color: var(--muted);
}
.insp-meta code { color: var(--text); }
.gauge-box {
  background: rgba(7, 8, 15, 0.8);
  border: 1px solid rgba(0, 240, 255, 0.24);
  padding: 10px 12px;
  margin-bottom: 10px;
}
.gauge-head {
  display: flex;
  justify-content: space-between;
  align-items: center;
  font-family: var(--font-mono);
  font-size: 0.76rem;
  margin-bottom: 8px;
}
.gauge-title { color: var(--muted); }
.gauge-label { color: var(--neon-amber); font-weight: 700; }
.health-bar {
  display: flex;
  flex-wrap: wrap;
  gap: 4px;
}
.health-seg {
  flex: 1 0 14px;
  height: 14px;
  border-radius: 1px;
}
.seg-amber {
  background: linear-gradient(180deg, #ffd166, #ff9f1c);
  box-shadow: 0 0 8px rgba(255, 174, 0, 0.65);
}
.seg-ok {
  background: rgba(0, 240, 255, 0.22);
  border: 1px solid rgba(0, 240, 255, 0.55);
}
.seg-unknown {
  background: rgba(255, 42, 133, 0.22);
  border: 1px solid rgba(255, 42, 133, 0.6);
}
.viz-box {
  background: rgba(7, 8, 15, 0.8);
  border: 1px solid rgba(0, 240, 255, 0.24);
  padding: 10px 12px;
  margin-bottom: 10px;
}
.viz-head {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 8px;
  font-family: var(--font-mono);
  font-size: 0.74rem;
  margin-bottom: 8px;
}
.viz-title { color: var(--muted); }
.viz-meta { color: var(--neon-cyan); font-weight: 700; }
.viz-brk-list {
  display: flex;
  flex-direction: column;
  gap: 6px;
}
.viz-brk-row {
  display: grid;
  grid-template-columns: 10px minmax(92px, 1fr) 36px auto;
  align-items: center;
  gap: 8px;
  font-family: var(--font-mono);
  font-size: 0.74rem;
  padding: 4px 6px;
  background: rgba(13, 16, 33, 0.75);
  border: 1px solid rgba(0, 240, 255, 0.16);
}
.viz-led {
  width: 8px;
  height: 8px;
  border-radius: 50%;
  display: inline-block;
}
.viz-led.tone-ok { background: var(--neon-cyan); box-shadow: 0 0 6px var(--neon-cyan); }
.viz-led.tone-warn { background: var(--neon-yellow); box-shadow: 0 0 6px var(--neon-yellow); }
.viz-led.tone-shadow { background: var(--neon-purple); box-shadow: 0 0 6px var(--neon-purple); }
.viz-led.tone-unknown, .viz-led.tone-off { background: var(--neon-magenta); box-shadow: 0 0 6px var(--neon-magenta); }
.viz-brk-name { color: var(--text); }
.viz-brk-switch {
  display: inline-flex;
  align-items: center;
  width: 34px;
  height: 14px;
  padding: 2px;
  border: 1px solid rgba(0, 240, 255, 0.45);
  background: rgba(0, 240, 255, 0.12);
}
.viz-brk-switch.tone-ok { justify-content: flex-end; }
.viz-brk-switch.tone-warn { justify-content: flex-start; border-color: var(--neon-yellow); background: rgba(252, 238, 10, 0.14); }
.viz-brk-switch.tone-off, .viz-brk-switch.tone-unknown { justify-content: flex-start; border-color: var(--neon-magenta); background: rgba(255, 42, 133, 0.16); }
.viz-brk-knob {
  width: 10px;
  height: 8px;
  background: var(--neon-cyan);
  display: inline-block;
}
.viz-brk-switch.tone-warn .viz-brk-knob { background: var(--neon-yellow); }
.viz-brk-switch.tone-off .viz-brk-knob,
.viz-brk-switch.tone-unknown .viz-brk-knob { background: var(--neon-magenta); }
.viz-brk-state { color: var(--muted); text-transform: uppercase; font-size: 0.7rem; }
.viz-buf-slots {
  display: flex;
  flex-direction: column;
  gap: 6px;
  margin-bottom: 8px;
}
.viz-buf-row {
  display: grid;
  grid-template-columns: 56px 1fr auto;
  align-items: center;
  gap: 8px;
  font-family: var(--font-mono);
  font-size: 0.72rem;
}
.viz-buf-tag { color: var(--text); font-weight: 700; }
.viz-buf-track {
  height: 10px;
  background: rgba(7, 8, 15, 0.9);
  border: 1px solid rgba(0, 240, 255, 0.25);
  position: relative;
  overflow: hidden;
}
.viz-buf-fill {
  display: block;
  height: 100%;
  width: 82%;
  background: rgba(0, 240, 255, 0.5);
}
.viz-buf-fill.tone-warn { width: 55%; background: rgba(252, 238, 10, 0.55); }
.viz-buf-fill.tone-off, .viz-buf-fill.tone-unknown { width: 30%; background: rgba(255, 42, 133, 0.55); }
.viz-buf-val { color: var(--neon-cyan); text-transform: uppercase; }
.viz-hb-row {
  display: flex;
  align-items: center;
  gap: 8px;
  font-family: var(--font-mono);
  font-size: 0.7rem;
  color: var(--muted);
}
.viz-hb-track {
  flex: 1;
  height: 6px;
  background: rgba(0, 240, 255, 0.12);
  border: 1px solid rgba(0, 240, 255, 0.25);
  position: relative;
  overflow: hidden;
}
.viz-hb-pulse {
  display: block;
  width: 38%;
  height: 100%;
  background: linear-gradient(90deg, transparent, var(--neon-cyan), transparent);
}
.viz-pulse-row {
  display: flex;
  align-items: center;
  gap: 8px;
  margin-bottom: 8px;
  font-family: var(--font-mono);
  font-size: 0.72rem;
}
.viz-pulse-dot {
  width: 10px;
  height: 10px;
  border-radius: 50%;
  background: var(--neon-purple);
  box-shadow: 0 0 8px var(--neon-purple);
}
.viz-pulse-bar {
  flex: 1;
  height: 8px;
  border: 1px solid var(--border-purple);
  background: rgba(185, 103, 255, 0.12);
  overflow: hidden;
}
.viz-pulse-wave {
  display: block;
  width: 55%;
  height: 100%;
  background: linear-gradient(90deg, rgba(185, 103, 255, 0.2), rgba(185, 103, 255, 0.75));
}
.viz-pulse-lbl { color: #d8b4fe; }
.viz-sleep-flags {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(130px, 1fr));
  gap: 8px;
}
.viz-flag {
  display: flex;
  justify-content: space-between;
  align-items: center;
  padding: 5px 8px;
  background: rgba(13, 16, 33, 0.78);
  border: 1px solid var(--border-purple);
  font-family: var(--font-mono);
  font-size: 0.72rem;
}
.viz-flag-k { color: var(--muted); }
.viz-flag-v { color: #e9d5ff; font-weight: 700; }
.viz-flag-v.tone-warn { color: var(--neon-amber); }
.viz-flag-v.tone-ok { color: var(--neon-cyan); }
.viz-mcts-tree {
  display: flex;
  flex-direction: column;
  gap: 6px;
}
.viz-mcts-node {
  display: grid;
  grid-template-columns: 10px 26px 1fr auto;
  align-items: center;
  gap: 8px;
  padding: 5px 8px;
  font-family: var(--font-mono);
  font-size: 0.72rem;
  background: rgba(13, 16, 33, 0.78);
  border: 1px solid var(--border-purple);
}
.viz-mcts-node.is-branch { margin-left: 14px; }
.viz-mcts-node.is-leaf { margin-left: 28px; border-style: dashed; }
.viz-mcts-dot {
  width: 7px;
  height: 7px;
  border-radius: 50%;
  background: #e9d5ff;
  box-shadow: 0 0 6px var(--neon-purple);
}
.viz-mcts-tag { color: var(--muted); }
.viz-mcts-name { color: var(--text); }
.viz-mcts-state { color: #d8b4fe; font-size: 0.68rem; text-transform: uppercase; }
.kv-grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(120px, 1fr));
  gap: 8px;
  margin: 0 0 10px;
}
.kv-cell {
  background: rgba(7, 8, 15, 0.76);
  border: 1px solid rgba(0, 240, 255, 0.2);
  padding: 6px 8px;
  font-family: var(--font-mono);
}
.kv-cell dt { font-size: 0.66rem; color: var(--muted); margin-bottom: 2px; }
.kv-cell dd { margin: 0; font-size: 0.84rem; color: var(--text); word-break: break-word; }
.kv-cell.tone-warn { border-color: rgba(255, 174, 0, 0.65); }
.kv-cell.tone-warn dd { color: var(--neon-yellow); }
.kv-cell.tone-shadow { border-color: var(--border-purple); }
.kv-cell.tone-shadow dd { color: #d8b4fe; }
.kv-cell.tone-off dd, .kv-cell.tone-unknown dd { color: var(--neon-magenta); }
.insp-summary {
  margin: 0 0 10px;
  font-family: var(--font-mono);
  font-size: 0.76rem;
  color: #cbefff;
  padding: 6px 8px;
  background: rgba(18, 23, 48, 0.65);
  border-left: 2px solid var(--neon-cyan);
}
.anom-head {
  font-family: var(--font-mono);
  font-size: 0.72rem;
  color: var(--muted);
  margin-bottom: 4px;
}
.anomaly-list {
  margin: 0;
  padding-left: 18px;
  font-family: var(--font-mono);
  font-size: 0.74rem;
  color: #ffd166;
}
.anomaly-list li.anom-ok { color: var(--neon-cyan); }
.console-panel { flex: 1; display: flex; flex-direction: column; }
.term-body {
  flex: 1;
  min-height: 150px;
  max-height: 220px;
  overflow-y: auto;
  background: #05060c;
  border: 1px solid rgba(0, 240, 255, 0.25);
  padding: 10px 12px;
  font-family: var(--font-mono);
  font-size: 0.74rem;
  line-height: 1.5;
}
.term-line { margin-bottom: 3px; word-break: break-word; }
.term-cmd { color: var(--neon-cyan); }
.term-cmd::before { content: "$ "; opacity: 0.72; }
.term-out { color: #a8d8ea; }
.term-line.is-focus { color: var(--neon-yellow); }
.ticker-bar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 10px;
  font-family: var(--font-mono);
  font-size: 0.82rem;
  padding: 10px 16px;
}
.ticker-left, .ticker-right {
  display: flex;
  align-items: center;
  gap: 12px;
  flex-wrap: wrap;
}
.ticker-nominal {
  border-color: rgba(0, 240, 255, 0.55);
  background: linear-gradient(90deg, rgba(0, 240, 255, 0.08), rgba(13, 16, 33, 0.96) 35%, rgba(0, 240, 255, 0.08));
}
.ticker-nominal .ticker-status { color: var(--neon-cyan); }
.ticker-alert {
  border-color: var(--neon-magenta);
  background: linear-gradient(90deg, rgba(255, 42, 133, 0.24), rgba(252, 238, 10, 0.14), rgba(255, 42, 133, 0.24));
  box-shadow: 0 0 18px rgba(255, 42, 133, 0.35);
  animation: alertFlash 1.6s ease-in-out infinite;
}
.ticker-alert .ticker-status,
.ticker-alert .ticker-count strong { color: var(--neon-yellow); text-shadow: 0 0 8px rgba(255, 42, 133, 0.8); }
.ticker-unavailable, .ticker-unknown {
  border-color: rgba(255, 42, 133, 0.6);
  background: linear-gradient(90deg, rgba(255, 42, 133, 0.14), rgba(13, 16, 33, 0.96));
}
.ticker-unavailable .ticker-status,
.ticker-unknown .ticker-status { color: #ff77b7; }
.ticker-src { color: var(--muted); font-size: 0.72rem; }
.routing-bar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 10px;
  font-family: var(--font-mono);
  font-size: 0.78rem;
  padding: 9px 16px;
}
.routing-left, .routing-right {
  display: flex;
  align-items: center;
  gap: 10px;
  flex-wrap: wrap;
}
.routing-summary { color: #cbefff; word-break: break-word; }
.table-wrap { overflow-x: auto; }
.sub-table {
  width: 100%;
  border-collapse: collapse;
  font-family: var(--font-mono);
  font-size: 0.78rem;
}
.sub-table th, .sub-table td {
  text-align: left;
  padding: 7px 10px;
  border-bottom: 1px solid rgba(0, 240, 255, 0.16);
}
.sub-table th { color: var(--muted); font-weight: 600; }
.badge {
  display: inline-block;
  padding: 2px 8px;
  font-family: var(--font-mono);
  font-size: 0.7rem;
  border: 1px solid;
  text-transform: uppercase;
  letter-spacing: 0.04em;
}
.badge-ok { background: rgba(0, 240, 255, 0.12); color: var(--neon-cyan); border-color: rgba(0, 240, 255, 0.75); }
.badge-shadow { background: rgba(185, 103, 255, 0.16); color: #d8b4fe; border-color: rgba(185, 103, 255, 0.78); }
.badge-warn { background: rgba(252, 238, 10, 0.14); color: var(--neon-yellow); border-color: rgba(252, 238, 10, 0.8); }
.badge-unknown { background: rgba(255, 42, 133, 0.14); color: #ff77b7; border-color: rgba(255, 42, 133, 0.75); }
.badge-off { background: rgba(255, 42, 133, 0.22); color: #ff4d94; border-color: rgba(255, 42, 133, 0.9); }
.hud-footer {
  display: flex;
  justify-content: space-between;
  flex-wrap: wrap;
  gap: 8px;
  font-family: var(--font-mono);
  font-size: 0.72rem;
  color: var(--muted);
  padding: 4px 2px;
}
@keyframes hudPulse {
  0%, 100% { opacity: 1; }
  50% { opacity: 0.4; }
}
@keyframes titleGlitch {
  0%, 97.5%, 100% { transform: translateX(0); }
  98.2% { transform: translateX(-2px); }
  98.9% { transform: translateX(2px); }
  99.4% { transform: translateX(-1px); }
}
@keyframes streamFlow {
  from { stroke-dashoffset: 31; }
  to { stroke-dashoffset: 0; }
}
@keyframes shadowPulse {
  0%, 100% { opacity: 0.92; }
  50% { opacity: 0.36; }
}
@keyframes heartbeatDraw {
  0% { stroke-dashoffset: 84; }
  100% { stroke-dashoffset: 0; }
}
@keyframes alertFlash {
  0%, 100% { box-shadow: 0 0 18px rgba(255, 42, 133, 0.4); }
  50% { box-shadow: 0 0 26px rgba(252, 238, 10, 0.55); }
}
@media (max-width: 980px) {
  .command-deck { grid-template-columns: 1fr; }
}
@media (prefers-reduced-motion: reduce) {
  *, *::before, *::after {
    animation: none !important;
    transition: none !important;
  }
  .scanlines { display: none; }
}
""".strip()

_HUD_JS = """
(() => {
  const snapEl = document.getElementById("hud-snapshot");
  if (!snapEl) return;
  let vm;
  try {
    vm = JSON.parse(snapEl.textContent || "{}");
  } catch (_err) {
    return;
  }
  const dims = Array.isArray(vm.dimensions) ? vm.dimensions : [];
  const edges = Array.isArray(vm.edges) ? vm.edges : [];
  const dimById = {};
  dims.forEach((d) => { dimById[d.id] = d; });

  const reducedMotion = Boolean(
    window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches
  );

  const deck = document.querySelector(".command-deck");
  const topoNodes = Array.from(document.querySelectorAll(".topo-node"));
  const topoEdges = Array.from(document.querySelectorAll(".topo-edge"));
  const stripCards = Array.from(document.querySelectorAll(".dim-strip-card"));
  const modeBtns = Array.from(document.querySelectorAll(".mode-btn"));

  const inspTarget = document.getElementById("insp-target");
  const inspStatus = document.getElementById("insp-status");
  const inspRepo = document.getElementById("insp-repo");
  const inspStage = document.getElementById("insp-stage");
  const inspVisual = document.getElementById("insp-visual");
  const inspMetrics = document.getElementById("insp-metrics");
  const inspSummary = document.getElementById("insp-summary");
  const inspAnomalies = document.getElementById("insp-anomalies");
  const auditLog = document.getElementById("audit-log");

  const toneClass = (tone) => {
    const map = {
      ok: "badge-ok",
      shadow: "badge-shadow",
      warn: "badge-warn",
      unknown: "badge-unknown",
      off: "badge-off"
    };
    return map[tone] || "badge-unknown";
  };

  let scrambleTimer = null;
  const scrambleText = (el, finalText) => {
    if (!el) return;
    if (scrambleTimer !== null) {
      window.clearInterval(scrambleTimer);
      scrambleTimer = null;
    }
    if (reducedMotion) {
      el.textContent = finalText;
      return;
    }
    const glyphs = "01#@$%&*+=/:<>";
    const totalFrames = 6;
    let frame = 0;
    scrambleTimer = window.setInterval(() => {
      frame += 1;
      if (frame >= totalFrames) {
        window.clearInterval(scrambleTimer);
        scrambleTimer = null;
        el.textContent = finalText;
        return;
      }
      const reveal = Math.floor((frame / totalFrames) * finalText.length);
      let out = "";
      for (let i = 0; i < finalText.length; i += 1) {
        const ch = finalText.charAt(i);
        if (i < reveal || ch === " ") {
          out += ch;
        } else {
          out += glyphs.charAt((frame * 7 + i * 3) % glyphs.length);
        }
      }
      el.textContent = out;
    }, 25);
  };

  const makeEl = (tag, className, text) => {
    const node = document.createElement(tag);
    if (className) node.className = className;
    if (text !== undefined && text !== null) node.textContent = String(text);
    return node;
  };

  const renderInspectorVisual = (dim) => {
    if (!inspVisual) return;
    while (inspVisual.firstChild) {
      inspVisual.removeChild(inspVisual.firstChild);
    }
    const micro = dim.micro || {};
    const kind = String(micro.kind || "");

    if (kind === "circuit_breakers" || kind === "breakers") {
      const box = makeEl("div", "viz-box viz-breakers");
      const head = makeEl("div", "viz-head");
      head.appendChild(makeEl("span", "viz-title", "> CIRCUIT BREAKERS"));
      head.appendChild(makeEl("span", "viz-meta", "WORKFLOW // 3-GATE"));
      box.appendChild(head);

      const list = makeEl("div", "viz-brk-list");
      const breakers = Array.isArray(micro.breakers) && micro.breakers.length > 0
        ? micro.breakers
        : [
            { code: "TRI", name: "triage", status: "UNKNOWN", tone: "unknown" },
            { code: "BRK", name: "circuit_breaker", status: "UNKNOWN", tone: "unknown" },
            { code: "GAT", name: "state_gate", status: "UNKNOWN", tone: "unknown" }
          ];
      breakers.forEach((brk) => {
        const tone = String(brk.tone || "unknown");
        const row = makeEl("div", "viz-brk-row tone-" + tone);
        row.appendChild(makeEl("span", "viz-led tone-" + tone));
        row.appendChild(makeEl("span", "viz-brk-name", String(brk.name || brk.code || "")));
        const sw = makeEl("span", "viz-brk-switch tone-" + tone);
        sw.appendChild(makeEl("span", "viz-brk-knob"));
        row.appendChild(sw);
        row.appendChild(makeEl("span", "viz-brk-state", String(brk.status || "UNKNOWN")));
        list.appendChild(row);
      });
      box.appendChild(list);
      inspVisual.appendChild(box);
      return;
    }

    if (kind === "dual_buffer" || kind === "buffer") {
      const box = makeEl("div", "viz-box viz-buffer");
      const head = makeEl("div", "viz-head");
      head.appendChild(makeEl("span", "viz-title", "> DUAL MEMORY BUFFER"));
      head.appendChild(makeEl("span", "viz-meta", "PENDING: " + String(micro.pending_label || "UNKNOWN")));
      box.appendChild(head);

      const slots = makeEl("div", "viz-buf-slots");
      const entries = [
        { tag: "L-RAG", status: micro.rag_status, tone: micro.rag_tone },
        { tag: "L-AC", status: micro.ac_status, tone: micro.ac_tone }
      ];
      entries.forEach((entry) => {
        const tone = String(entry.tone || "unknown");
        const row = makeEl("div", "viz-buf-row tone-" + tone);
        row.appendChild(makeEl("span", "viz-buf-tag", entry.tag));
        const track = makeEl("span", "viz-buf-track");
        track.appendChild(makeEl("span", "viz-buf-fill tone-" + tone));
        row.appendChild(track);
        row.appendChild(makeEl("span", "viz-buf-val", String(entry.status || "UNKNOWN")));
        slots.appendChild(row);
      });
      box.appendChild(slots);

      const hbRow = makeEl("div", "viz-hb-row");
      hbRow.appendChild(makeEl("span", "viz-hb-lbl", "SYNC HEARTBEAT"));
      const hbTrack = makeEl("span", "viz-hb-track");
      hbTrack.appendChild(makeEl("span", "viz-hb-pulse"));
      hbRow.appendChild(hbTrack);
      hbRow.appendChild(makeEl("span", "viz-hb-mode", String(micro.sync_mode || "snapshot")));
      box.appendChild(hbRow);

      inspVisual.appendChild(box);
      return;
    }

    if (kind === "sleep_pulse" || kind === "dormant") {
      const box = makeEl("div", "viz-box viz-sleep");
      const head = makeEl("div", "viz-head");
      head.appendChild(makeEl("span", "viz-title", "> SLEEP PULSE // SHADOW"));
      head.appendChild(makeEl("span", "viz-meta", String(micro.status || "UNKNOWN")));
      box.appendChild(head);

      const pulseRow = makeEl("div", "viz-pulse-row");
      pulseRow.appendChild(makeEl("span", "viz-pulse-dot"));
      const pulseBar = makeEl("span", "viz-pulse-bar");
      pulseBar.appendChild(makeEl("span", "viz-pulse-wave"));
      pulseRow.appendChild(pulseBar);
      pulseRow.appendChild(makeEl("span", "viz-pulse-lbl", "DORMANT PULSE"));
      box.appendChild(pulseRow);

      const flags = makeEl("div", "viz-sleep-flags");
      const l1Val = String(micro.l1_enabled || "UNKNOWN");
      const f1 = makeEl("div", "viz-flag");
      f1.appendChild(makeEl("span", "viz-flag-k", "L1_ENABLED"));
      f1.appendChild(makeEl("span", "viz-flag-v " + (l1Val === "True" ? "tone-ok" : ""), l1Val));
      flags.appendChild(f1);

      const privVal = String(micro.private_dir || "UNSET");
      const f2 = makeEl("div", "viz-flag");
      f2.appendChild(makeEl("span", "viz-flag-k", "PRIVATE_DIR"));
      f2.appendChild(makeEl("span", "viz-flag-v " + (privVal === "UNSET" ? "tone-warn" : "tone-ok"), privVal));
      flags.appendChild(f2);
      box.appendChild(flags);

      inspVisual.appendChild(box);
      return;
    }

    if (kind === "mcts_tree" || kind === "mcts") {
      const box = makeEl("div", "viz-box viz-mcts");
      const head = makeEl("div", "viz-head");
      head.appendChild(makeEl("span", "viz-title", "> MCTS SEARCH TREE"));
      head.appendChild(makeEl("span", "viz-meta", String(micro.status || "UNKNOWN")));
      box.appendChild(head);

      const tree = makeEl("div", "viz-mcts-tree");
      const levels = [
        { tag: "L0", name: "Root", state: String(micro.status || "shadow"), cls: "is-root" },
        { tag: "L1", name: "System 2 Expansion", state: String(micro.engine || "L2 MCTS"), cls: "is-branch" },
        { tag: "L2", name: "Sleep Distillation Shadow", state: "SHADOW SIM", cls: "is-leaf" }
      ];
      levels.forEach((lv) => {
        const node = makeEl("div", "viz-mcts-node " + lv.cls);
        node.appendChild(makeEl("span", "viz-mcts-dot"));
        node.appendChild(makeEl("span", "viz-mcts-tag", lv.tag));
        node.appendChild(makeEl("span", "viz-mcts-name", lv.name));
        node.appendChild(makeEl("span", "viz-mcts-state", lv.state));
        tree.appendChild(node);
      });
      box.appendChild(tree);
      inspVisual.appendChild(box);
      return;
    }

    if (kind !== "health_gauge" || !micro.gauge) {
      return;
    }
    const gauge = micro.gauge;
    const box = makeEl("div", "gauge-box");

    const head = makeEl("div", "gauge-head");
    head.appendChild(makeEl("span", "gauge-title", "> HEALTH GAUGE"));
    head.appendChild(makeEl("span", "gauge-label", String(gauge.label || "")));

    const bar = makeEl("div", "health-bar");
    bar.setAttribute("role", "img");
    bar.setAttribute("aria-label", String(gauge.label || ""));
    if (!gauge.known) {
      for (let i = 0; i < (gauge.total_segments || 10); i += 1) {
        const seg = makeEl("span", "health-seg seg-unknown");
        seg.setAttribute("data-seg", "unknown");
        bar.appendChild(seg);
      }
    } else {
      for (let i = 0; i < (gauge.amber_count || 0); i += 1) {
        const seg = makeEl("span", "health-seg seg-amber");
        seg.setAttribute("data-seg", "stale");
        bar.appendChild(seg);
      }
      for (let i = 0; i < (gauge.ok_count || 0); i += 1) {
        const seg = makeEl("span", "health-seg seg-ok");
        seg.setAttribute("data-seg", "ok");
        bar.appendChild(seg);
      }
    }
    box.appendChild(head);
    box.appendChild(bar);
    inspVisual.appendChild(box);
  };

  const appendAudit = (dim) => {
    if (!auditLog) return;
    const prevFocus = auditLog.querySelectorAll(".is-focus");
    prevFocus.forEach((el) => el.classList.remove("is-focus"));

    const cmdLine = document.createElement("div");
    cmdLine.className = "term-line term-cmd is-focus";
    cmdLine.textContent = String(dim.audit_cmd || "");
    auditLog.appendChild(cmdLine);

    const logs = Array.isArray(dim.audit_logs) ? dim.audit_logs : [];
    logs.forEach((line) => {
      const outLine = document.createElement("div");
      outLine.className = "term-line term-out is-focus";
      outLine.textContent = "> [" + String(vm.as_of || "") + "] " + String(line);
      auditLog.appendChild(outLine);
    });
    while (auditLog.children.length > 24) {
      auditLog.removeChild(auditLog.firstChild);
    }
    auditLog.scrollTop = auditLog.scrollHeight;
  };

  const selectNode = (nodeId, withAudit) => {
    const dim = dimById[nodeId];
    if (!dim) return;

    topoNodes.forEach((n) => {
      n.classList.toggle("is-selected", n.getAttribute("data-node-id") === nodeId);
    });
    stripCards.forEach((c) => {
      c.classList.toggle("is-selected", c.getAttribute("data-node-id") === nodeId);
    });

    scrambleText(inspTarget, "> TARGET: " + dim.zh + " · " + dim.en);
    if (inspStatus) {
      inspStatus.className = "badge " + toneClass(dim.tone);
      inspStatus.textContent = String(dim.status || "");
    }
    if (inspRepo) inspRepo.textContent = String(dim.repo || "");
    if (inspStage) inspStage.textContent = String(dim.stage || "");
    if (inspSummary) inspSummary.textContent = String(dim.summary || "");

    renderInspectorVisual(dim);

    if (inspMetrics) {
      while (inspMetrics.firstChild) inspMetrics.removeChild(inspMetrics.firstChild);
      (dim.metrics || []).forEach((m) => {
        const cell = document.createElement("div");
        cell.className = "kv-cell tone-" + String(m.tone || "unknown");
        const dt = document.createElement("dt");
        dt.textContent = String(m.label || "");
        const dd = document.createElement("dd");
        dd.textContent = String(m.value || "");
        cell.appendChild(dt);
        cell.appendChild(dd);
        inspMetrics.appendChild(cell);
      });
    }

    if (inspAnomalies) {
      while (inspAnomalies.firstChild) inspAnomalies.removeChild(inspAnomalies.firstChild);
      const list = Array.isArray(dim.anomalies) ? dim.anomalies : [];
      if (list.length === 0) {
        const li = document.createElement("li");
        li.className = "anom-ok";
        li.textContent = "No active anomalies detected in snapshot.";
        inspAnomalies.appendChild(li);
      } else {
        list.forEach((txt) => {
          const li = document.createElement("li");
          li.textContent = String(txt);
          inspAnomalies.appendChild(li);
        });
      }
    }

    if (withAudit) {
      appendAudit(dim);
    }
  };

  const highlightHover = (nodeId) => {
    if (!nodeId) {
      topoNodes.forEach((n) => n.classList.remove("is-dimmed"));
      topoEdges.forEach((e) => {
        e.classList.remove("is-dimmed");
        e.classList.remove("is-connected");
      });
      return;
    }
    const related = {};
    related[nodeId] = true;
    edges.forEach((e) => {
      if (e.from === nodeId || e.to === nodeId) {
        related[e.from] = true;
        related[e.to] = true;
      }
    });
    topoNodes.forEach((n) => {
      const id = n.getAttribute("data-node-id");
      n.classList.toggle("is-dimmed", !related[id]);
    });
    topoEdges.forEach((e) => {
      const from = e.getAttribute("data-from");
      const to = e.getAttribute("data-to");
      const hit = from === nodeId || to === nodeId;
      e.classList.toggle("is-connected", hit);
      e.classList.toggle("is-dimmed", !hit);
    });
  };

  topoNodes.forEach((node) => {
    const id = node.getAttribute("data-node-id");
    node.addEventListener("mouseenter", () => highlightHover(id));
    node.addEventListener("mouseleave", () => highlightHover(null));
    node.addEventListener("focus", () => highlightHover(id));
    node.addEventListener("blur", () => highlightHover(null));
    node.addEventListener("click", () => selectNode(id, true));
    node.addEventListener("keydown", (ev) => {
      if (ev.key === "Enter" || ev.key === " ") {
        ev.preventDefault();
        selectNode(id, true);
      }
    });
  });

  stripCards.forEach((card) => {
    const id = card.getAttribute("data-node-id");
    card.addEventListener("click", () => selectNode(id, true));
    card.addEventListener("keydown", (ev) => {
      if (ev.key === "Enter" || ev.key === " ") {
        ev.preventDefault();
        selectNode(id, true);
      }
    });
  });

  modeBtns.forEach((btn) => {
    btn.addEventListener("click", () => {
      const mode = btn.getAttribute("data-filter") || "all";
      if (deck) deck.setAttribute("data-mode", mode);
      modeBtns.forEach((b) => {
        const active = b === btn;
        b.classList.toggle("is-active", active);
        b.setAttribute("aria-selected", active ? "true" : "false");
        b.setAttribute("aria-pressed", active ? "true" : "false");
      });
    });
  });
})();
""".strip()


def render_neural_hud_html(payload: Mapping[str, Any]) -> str:
    """Render a standalone, offline Cyberpunk Neural Cognitive HUD HTML page."""
    vm = build_hud_view_model(payload)
    snapshot_json = _json_for_script(vm)

    return (
        "<!DOCTYPE html>\n"
        "<html lang=\"zh-Hant\">\n"
        "<head>\n"
        "<meta charset=\"utf-8\">\n"
        "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n"
        "<title>AI-AGENT-LOOP // NEURAL COGNITIVE HUD</title>\n"
        "<style>\n"
        f"{_HUD_CSS}\n"
        "</style>\n"
        "</head>\n"
        "<body>\n"
        "<div class=\"scanlines\" aria-hidden=\"true\"></div>\n"
        "<div class=\"vignette\" aria-hidden=\"true\"></div>\n"
        "<main class=\"hud-shell\">\n"
        f"{_render_header(vm)}\n"
        "<div class=\"command-deck\" data-mode=\"all\">\n"
        "<section class=\"hud-panel topology-panel\" aria-label=\"Neural Cognitive Topology\">\n"
        "<div class=\"panel-head\">"
        "<span class=\"panel-tag\">SYS://01 · NEURAL COGNITIVE TOPOLOGY</span>"
        "<span class=\"hud-marker\">+ HOVER PATH // CLICK INSPECT</span>"
        "</div>\n"
        f"{_render_topology_svg(vm)}\n"
        f"{_render_static_dim_strip(vm)}\n"
        "</section>\n"
        "<div class=\"deck-right\">\n"
        f"{_render_inspector(vm)}\n"
        f"{_render_audit_console(vm)}\n"
        "</div>\n"
        "</div>\n"
        f"{_render_ticker(vm)}\n"
        f"{_render_routing_telemetry_bar(vm)}\n"
        f"{_render_subsystems_table(vm)}\n"
        "<footer class=\"hud-footer\">"
        "<span>AI-AGENT-LOOP // READ-ONLY NEURAL COGNITIVE HUD v2</span>"
        f"<span>SNAPSHOT MODE: {_esc(vm['mode'])} · AS-OF: {_esc(vm['as_of'])}</span>"
        "</footer>\n"
        "</main>\n"
        f"<script id=\"hud-snapshot\" type=\"application/json\">{snapshot_json}</script>\n"
        "<script>\n"
        f"{_HUD_JS}\n"
        "</script>\n"
        "</body>\n"
        "</html>\n"
    )
