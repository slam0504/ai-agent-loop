#!/usr/bin/env bash
# Unified read-only control plane and offline cognitive dashboard for ai-agent-loop.
# Compatible with macOS built-in /bin/bash 3.2+ and Python 3.9+ standard library.

set -euo pipefail

export LC_ALL=C
export PYTHONDONTWRITEBYTECODE=1

_loop_resolve_script_dir() {
  local target="$1"
  local dir link
  while [ -L "$target" ]; do
    dir=$(cd -P "$(dirname "$target")" && pwd) || return 1
    link=$(readlink "$target") || return 1
    case "$link" in
      /*) target="$link" ;;
      *) target="${dir%/}/${link}" ;;
    esac
  done
  cd -P "$(dirname "$target")" && pwd
}

SCRIPT_DIR=$(_loop_resolve_script_dir "${BASH_SOURCE[0]}")
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/.." && pwd)

usage() {
  printf '%s\n' \
    'Usage: scripts/loop-ctl.sh <subcommand> [OPTIONS]' \
    '' \
    'Subcommands:' \
    '  status      Aggregate cognitive status across all 5 repositories (read-only)' \
    '  doctor      Read-only health check of required scripts and entrypoints' \
    '  pending     Surface Pending RAG Approvals in 4-state contract (non-blocking)' \
    '  dashboard   Generate offline single-page HTML cognitive dashboard (zero external CDN)' \
    '' \
    'Options:' \
    '  --json                       Emit structured JSON output' \
    '  --deep                       Run deep lifecycle and backlog probes (doctor)' \
    '  --no-link                    Standalone mode: do not read sibling repos or roles.conf' \
    '  --out <html_path>            Write dashboard HTML to path (rejects /tmp and .private)' \
    '  --workflow-root <dir>        Override workflow repository root' \
    '  --rag-root <dir>             Override rag-harness repository root' \
    '  --ac-root <dir>              Override agent-context-mcp-server repository root' \
    '  --kevh-root <dir>            Override kev-harness repository root' \
    '  --mcts-root <dir>            Override mcts-dual-system repository root' \
    '  --staging-dir <dir>          Override rag-harness staging directory' \
    '  --rag-db <file>              Optional read-only rag.sqlite path' \
    '  --ac-python <bin>            Optional Python executable for agent-context' \
    '  --ac-memory-dir <dir>        Optional local memory markdown directory (read-only)' \
    '  --ac-memory-fixture <file>   Optional local memory JSON fixture (read-only)' \
    '  --roles-conf <file>          Optional roles.conf override path' \
    '  --as-of <YYYY-MM-DD>         Reference date for memory lifecycle evaluation' \
    '  --routing-telemetry <file>   Optional read-only routing-telemetry/1 JSONL file' \
    '  --routing-telemetry-root <dir> Optional allowed root for routing telemetry' \
    '  -h, --help                   Show this help message and exit 0' \
    '' \
    'Exit codes:' \
    '  0   Success (including graceful unavailable/unknown degradation and --no-link)' \
    '  2   Hard security/boundary block (e.g., --out targeting /tmp or .private)' \
    '  64  CLI usage error (unknown subcommand, invalid flag, or malformed option)'
}

_loop_find_python() {
  local name cand
  for name in python3 python; do
    cand=$(command -v "$name" 2>/dev/null || true)
    if [ -n "$cand" ] && "$cand" -B -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 9) else 1)' >/dev/null 2>&1; then
      printf '%s\n' "$cand"
      return 0
    fi
  done
  return 1
}

_require_opt_val() {
  local opt="$1"
  local argc="$2"
  local val="${3:-}"
  if [ "$argc" -lt 2 ] || [ -z "$val" ]; then
    printf 'Error: %s requires a non-empty value\n' "$opt" >&2
    exit 64
  fi
}

SUBCMD=""
JSON_MODE=0
DEEP_MODE=0
NO_LINK=0
OUT_PATH=""
OUT_SET=0
WORKFLOW_ROOT=""
WORKFLOW_SET=0
RAG_ROOT=""
RAG_SET=0
AC_ROOT=""
AC_SET=0
KEVH_ROOT=""
KEVH_SET=0
MCTS_ROOT=""
MCTS_SET=0
STAGING_DIR=""
STAGING_SET=0
RAG_DB=""
RAG_DB_SET=0
AC_PYTHON=""
AC_PYTHON_SET=0
AC_MEMORY_DIR=""
AC_MEMORY_DIR_SET=0
AC_MEMORY_FIXTURE=""
AC_MEMORY_FIXTURE_SET=0
ROLES_CONF=""
ROLES_CONF_SET=0
AS_OF=""
AS_OF_SET=0
ROUTING_TELEMETRY=""
ROUTING_TELEMETRY_SET=0
ROUTING_TELEMETRY_ROOT=""
ROUTING_TELEMETRY_ROOT_SET=0
SHOW_HELP=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    -h|--help)
      SHOW_HELP=1
      shift
      ;;
    --json)
      JSON_MODE=1
      shift
      ;;
    --deep)
      DEEP_MODE=1
      shift
      ;;
    --no-link)
      NO_LINK=1
      shift
      ;;
    --out)
      if [ "$#" -lt 2 ]; then
        printf 'Error: --out requires a path argument\n' >&2
        exit 64
      fi
      if [ -z "${2:-}" ]; then
        printf 'Error: --out path must not be empty\n' >&2
        exit 2
      fi
      OUT_PATH="$2"
      OUT_SET=1
      shift 2
      ;;
    --workflow-root)
      _require_opt_val "$1" "$#" "${2:-}"
      WORKFLOW_ROOT="$2"
      WORKFLOW_SET=1
      shift 2
      ;;
    --rag-root)
      _require_opt_val "$1" "$#" "${2:-}"
      RAG_ROOT="$2"
      RAG_SET=1
      shift 2
      ;;
    --ac-root)
      _require_opt_val "$1" "$#" "${2:-}"
      AC_ROOT="$2"
      AC_SET=1
      shift 2
      ;;
    --kevh-root)
      _require_opt_val "$1" "$#" "${2:-}"
      KEVH_ROOT="$2"
      KEVH_SET=1
      shift 2
      ;;
    --mcts-root)
      _require_opt_val "$1" "$#" "${2:-}"
      MCTS_ROOT="$2"
      MCTS_SET=1
      shift 2
      ;;
    --staging-dir)
      _require_opt_val "$1" "$#" "${2:-}"
      STAGING_DIR="$2"
      STAGING_SET=1
      shift 2
      ;;
    --rag-db)
      _require_opt_val "$1" "$#" "${2:-}"
      RAG_DB="$2"
      RAG_DB_SET=1
      shift 2
      ;;
    --ac-python)
      _require_opt_val "$1" "$#" "${2:-}"
      AC_PYTHON="$2"
      AC_PYTHON_SET=1
      shift 2
      ;;
    --ac-memory-dir)
      _require_opt_val "$1" "$#" "${2:-}"
      AC_MEMORY_DIR="$2"
      AC_MEMORY_DIR_SET=1
      shift 2
      ;;
    --ac-memory-fixture)
      _require_opt_val "$1" "$#" "${2:-}"
      AC_MEMORY_FIXTURE="$2"
      AC_MEMORY_FIXTURE_SET=1
      shift 2
      ;;
    --roles-conf)
      _require_opt_val "$1" "$#" "${2:-}"
      ROLES_CONF="$2"
      ROLES_CONF_SET=1
      shift 2
      ;;
    --as-of)
      _require_opt_val "$1" "$#" "${2:-}"
      AS_OF="$2"
      AS_OF_SET=1
      shift 2
      ;;
    --routing-telemetry)
      _require_opt_val "$1" "$#" "${2:-}"
      ROUTING_TELEMETRY="$2"
      ROUTING_TELEMETRY_SET=1
      shift 2
      ;;
    --routing-telemetry-root)
      _require_opt_val "$1" "$#" "${2:-}"
      ROUTING_TELEMETRY_ROOT="$2"
      ROUTING_TELEMETRY_ROOT_SET=1
      shift 2
      ;;
    -*)
      printf 'Error: unknown option: %s\n' "$1" >&2
      usage >&2
      exit 64
      ;;
    *)
      if [ -z "$SUBCMD" ]; then
        SUBCMD="$1"
      else
        printf 'Error: unexpected positional argument: %s\n' "$1" >&2
        usage >&2
        exit 64
      fi
      shift
      ;;
  esac
done

if [ "$SHOW_HELP" -eq 1 ]; then
  usage
  exit 0
fi

if [ -z "$SUBCMD" ]; then
  printf 'Error: subcommand required (status|doctor|pending|dashboard)\n' >&2
  usage >&2
  exit 64
fi

case "$SUBCMD" in
  status|doctor|pending|dashboard) ;;
  *)
    printf 'Error: unknown subcommand: %s\n' "$SUBCMD" >&2
    usage >&2
    exit 64
    ;;
esac

if [ "$OUT_SET" -eq 1 ] && [ "$SUBCMD" != "dashboard" ]; then
  case "$OUT_PATH" in
    /tmp|/tmp/*|/private/tmp|/private/tmp/*|*/.private|*/.private/*|.private|.private/*)
      printf 'Error: --out path is forbidden (/tmp or .private)\n' >&2
      exit 2
      ;;
  esac
  printf 'Error: --out is only supported with dashboard\n' >&2
  exit 64
fi

PY_BIN=""
if ! PY_BIN=$(_loop_find_python); then
  printf 'Error: Python 3.9+ is required\n' >&2
  exit 2
fi

LOOP_CTL_CFG_JSON=$(
  "$PY_BIN" -B -c '
import json, sys
print(json.dumps({
    "repo_root": sys.argv[1],
    "subcmd": sys.argv[2],
    "json_mode": sys.argv[3] == "1",
    "no_link": sys.argv[4] == "1",
    "deep": sys.argv[35] == "1",
    "out_path": sys.argv[5] if sys.argv[6] == "1" else None,
    "workflow_root": sys.argv[7] if sys.argv[8] == "1" else None,
    "rag_root": sys.argv[9] if sys.argv[10] == "1" else None,
    "ac_root": sys.argv[11] if sys.argv[12] == "1" else None,
    "kevh_root": sys.argv[13] if sys.argv[14] == "1" else None,
    "mcts_root": sys.argv[15] if sys.argv[16] == "1" else None,
    "staging_dir": sys.argv[17] if sys.argv[18] == "1" else None,
    "rag_db": sys.argv[19] if sys.argv[20] == "1" else None,
    "ac_python": sys.argv[21] if sys.argv[22] == "1" else None,
    "ac_memory_dir": sys.argv[23] if sys.argv[24] == "1" else None,
    "ac_memory_fixture": sys.argv[25] if sys.argv[26] == "1" else None,
    "roles_conf": sys.argv[27] if sys.argv[28] == "1" else None,
    "as_of": sys.argv[29] if sys.argv[30] == "1" else None,
    "routing_telemetry": sys.argv[31] if sys.argv[32] == "1" else None,
    "routing_telemetry_root": sys.argv[33] if sys.argv[34] == "1" else None,
}))
' \
    "$REPO_ROOT" "$SUBCMD" "$JSON_MODE" "$NO_LINK" \
    "$OUT_PATH" "$OUT_SET" \
    "$WORKFLOW_ROOT" "$WORKFLOW_SET" \
    "$RAG_ROOT" "$RAG_SET" \
    "$AC_ROOT" "$AC_SET" \
    "$KEVH_ROOT" "$KEVH_SET" \
    "$MCTS_ROOT" "$MCTS_SET" \
    "$STAGING_DIR" "$STAGING_SET" \
    "$RAG_DB" "$RAG_DB_SET" \
    "$AC_PYTHON" "$AC_PYTHON_SET" \
    "$AC_MEMORY_DIR" "$AC_MEMORY_DIR_SET" \
    "$AC_MEMORY_FIXTURE" "$AC_MEMORY_FIXTURE_SET" \
    "$ROLES_CONF" "$ROLES_CONF_SET" \
    "$AS_OF" "$AS_OF_SET" \
    "$ROUTING_TELEMETRY" "$ROUTING_TELEMETRY_SET" \
    "$ROUTING_TELEMETRY_ROOT" "$ROUTING_TELEMETRY_ROOT_SET" \
    "$DEEP_MODE"
)

LOOP_CTL_SCRIPT_DIR="$SCRIPT_DIR"
export LOOP_CTL_CFG_JSON LOOP_CTL_SCRIPT_DIR

"$PY_BIN" -B -c '
from __future__ import annotations

from datetime import date, datetime, timedelta
import errno
import importlib.util
import json
import math
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import time
from typing import Any, Dict, FrozenSet, List, Mapping, Optional, Sequence, Tuple

EXIT_OK = 0
EXIT_BLOCKED = 2
EXIT_USAGE = 64

_ABS_PATH_TOKEN_RE = re.compile(
    r"(?:file:/+[^\s\x27\"`<>]+|(?:^|(?<=[\s\x27\"`:=;,(\[]))/(?:Users|home|private|var|tmp|opt|etc|Volumes)[^\s\x27\"`<>]*)"
)
_GENERIC_ABS_TOKEN_RE = re.compile(
    r"(?:^|(?<=[\s\x27\"`:=;,(\[]))(?:[A-Za-z]:[\\/][^\s\x27\"`<>]+|/(?:[^\s/\x27\"`<>]+/)+[^\s/\x27\"`<>]*)"
)


def _sanitize_reason(text: str) -> str:
    cleaned = re.sub(r"[^A-Za-z0-9_.:-]+", "_", str(text or "")).strip("_")
    return (cleaned[:48] if cleaned else "error")


def _is_safe_rel_path(raw: str) -> bool:
    if not raw or raw.startswith("/") or ".." in raw:
        return False
    if "/Users/" in raw or "/home/" in raw:
        return False
    return bool(re.fullmatch(r"[A-Za-z0-9._/\-]+", raw))


def _build_source_overrides(cfg: Mapping[str, Any], no_link: bool) -> List[Dict[str, Any]]:
    if no_link:
        return []
    override_specs = (
        ("workflow_root", "--workflow-root"),
        ("rag_root", "--rag-root"),
        ("ac_root", "--ac-root"),
        ("kevh_root", "--kevh-root"),
        ("mcts_root", "--mcts-root"),
        ("staging_dir", "--staging-dir"),
        ("rag_db", "--rag-db"),
        ("ac_python", "--ac-python"),
        ("ac_memory_dir", "--ac-memory-dir"),
        ("ac_memory_fixture", "--ac-memory-fixture"),
        ("roles_conf", "--roles-conf"),
        ("as_of", "--as-of"),
        ("routing_telemetry", "--routing-telemetry"),
        ("routing_telemetry_root", "--routing-telemetry-root"),
    )
    overrides: List[Dict[str, Any]] = []
    for cfg_key, cli_flag in override_specs:
        raw = cfg.get(cfg_key)
        if not isinstance(raw, str) or not raw:
            continue
        if cfg_key == "as_of":
            overrides.append({
                "key": cfg_key,
                "flag": cli_flag,
                "value": validate_as_of(raw),
                "redacted": False,
            })
        elif _is_safe_rel_path(raw):
            overrides.append({
                "key": cfg_key,
                "flag": cli_flag,
                "value": raw,
                "redacted": False,
            })
        else:
            overrides.append({
                "key": cfg_key,
                "flag": cli_flag,
                "value": "<path>",
                "redacted": True,
            })
    return overrides


def _collect_known_paths(cfg: Mapping[str, Any]) -> List[str]:
    items: List[str] = []
    for env_key in (
        "HOME",
        "TMPDIR",
        "TEMP",
        "TMP",
        "PWD",
        "WORKFLOW_HOME",
        "WORKFLOW_CONFIG",
        "WORKFLOW_RAG_CORPUS_ROOT",
        "KEV_HARNESS_PRIVATE_DIR",
        "LOOP_CTL_ROUTING_TELEMETRY",
        "LOOP_CTL_ROUTING_TELEMETRY_ROOT",
    ):
        val = os.environ.get(env_key, "")
        if val:
            items.append(val)
    rag_prof_env = os.environ.get("WORKFLOW_RAG_PROFILE", "").strip()
    if rag_prof_env and (os.path.isabs(rag_prof_env) or os.path.sep in rag_prof_env):
        items.append(rag_prof_env)
    try:
        items.append(os.getcwd())
    except OSError:
        pass
    try:
        items.append(str(Path.home()))
    except Exception:
        pass

    for key in (
        "repo_root",
        "out_path",
        "workflow_root",
        "rag_root",
        "ac_root",
        "kevh_root",
        "mcts_root",
        "staging_dir",
        "rag_db",
        "ac_python",
        "ac_memory_dir",
        "ac_memory_fixture",
        "roles_conf",
        "routing_telemetry",
        "routing_telemetry_root",
    ):
        val = cfg.get(key)
        if isinstance(val, str) and val:
            items.append(val)

    expanded: set[str] = set()
    for raw in items:
        if len(raw) <= 1:
            continue
        if not _is_safe_rel_path(raw):
            expanded.add(raw)
        try:
            expanded.add(os.path.abspath(raw))
            expanded.add(os.path.realpath(raw))
        except (OSError, ValueError):
            pass
    return sorted((p for p in expanded if len(p) > 1), key=len, reverse=True)


def sanitize_text(text: str, known_paths: Sequence[str] = ()) -> str:
    if not text:
        return text
    cleaned = " ".join(str(text).splitlines()).strip()
    for kp in known_paths:
        if kp in cleaned:
            cleaned = cleaned.replace(kp, "<path>")
    cleaned = _ABS_PATH_TOKEN_RE.sub("<path>", cleaned)
    cleaned = _GENERIC_ABS_TOKEN_RE.sub("<path>", cleaned)
    return cleaned


def sanitize_payload(value: Any, known_paths: Sequence[str] = ()) -> Any:
    if isinstance(value, str):
        return sanitize_text(value, known_paths)
    if isinstance(value, Mapping):
        return {
            str(k): sanitize_payload(v, known_paths)
            for k, v in value.items()
        }
    if isinstance(value, (list, tuple)):
        return [sanitize_payload(item, known_paths) for item in value]
    return value


def _has_private_segment(raw_path: str) -> bool:
    parts = re.split(r"[\\/]+", raw_path.replace("\\", "/"))
    return any(p.lower() == ".private" for p in parts if p)


def _is_tmp_path(raw_path: str) -> bool:
    norm = os.path.normpath(raw_path)
    return (
        norm == "/tmp"
        or norm.startswith("/tmp/")
        or norm == "/private/tmp"
        or norm.startswith("/private/tmp/")
    )


def _resolve_raw_routing_telemetry(cfg: Mapping[str, Any]) -> Optional[str]:
    raw_file = cfg.get("routing_telemetry")
    if raw_file is None:
        env_file = os.environ.get("LOOP_CTL_ROUTING_TELEMETRY", "")
        if env_file.strip():
            raw_file = env_file.strip()
        elif env_file and any(ord(ch) < 0x20 or ord(ch) == 0x7F for ch in env_file):
            raw_file = env_file
    if raw_file is None:
        return None
    return str(raw_file)


def _resolve_raw_routing_telemetry_root(cfg: Mapping[str, Any]) -> Optional[str]:
    raw_root = cfg.get("routing_telemetry_root")
    if raw_root is None:
        env_root = os.environ.get("LOOP_CTL_ROUTING_TELEMETRY_ROOT", "")
        if env_root.strip():
            raw_root = env_root.strip()
        elif env_root and any(ord(ch) < 0x20 or ord(ch) == 0x7F for ch in env_root):
            raw_root = env_root
    if raw_root is None:
        return None
    return str(raw_root)


def _path_norm_variants(abs_p: str, real_p: str) -> FrozenSet[str]:
    variants = {os.path.normpath(abs_p), os.path.normpath(real_p)}
    try:
        parent_real = os.path.realpath(os.path.dirname(abs_p))
        leaf = os.path.basename(abs_p)
        if leaf:
            variants.add(os.path.normpath(os.path.join(parent_real, leaf)))
    except (OSError, ValueError):
        pass
    return frozenset(variants)


def _path_stat_identities(candidates: Sequence[str]) -> FrozenSet[Tuple[int, int]]:
    identities: set[Tuple[int, int]] = set()
    for cand in candidates:
        for stat_fn in (os.lstat, os.stat):
            try:
                st = stat_fn(cand)
                identities.add((st.st_dev, st.st_ino))
            except (OSError, ValueError):
                pass
    return frozenset(identities)


def _out_overlaps_routing_telemetry(
    out_abs: str, out_real: str, raw_rt: Optional[str]
) -> bool:
    if not raw_rt or not raw_rt.strip():
        return False
    if "\x00" in raw_rt or "\n" in raw_rt or "\r" in raw_rt:
        return False
    try:
        rt_exp = os.path.expanduser(raw_rt)
        rt_abs = os.path.abspath(rt_exp)
        try:
            rt_real = os.path.realpath(rt_abs)
        except OSError:
            rt_real = rt_abs
    except (OSError, ValueError):
        return False

    out_norms = _path_norm_variants(out_abs, out_real)
    rt_norms = _path_norm_variants(rt_abs, rt_real)
    if out_norms & rt_norms:
        return True

    for out_cand in out_norms:
        for rt_cand in rt_norms:
            try:
                if os.path.samefile(out_cand, rt_cand):
                    return True
            except (OSError, ValueError):
                pass

    out_ids = _path_stat_identities(tuple(out_norms))
    rt_ids = _path_stat_identities(tuple(rt_norms))
    if out_ids & rt_ids:
        return True

    return False


def validate_out_path(
    raw_path: str,
    known_paths: Sequence[str],
    telemetry_source: Optional[str] = None,
) -> Path:
    if not raw_path or not raw_path.strip():
        sys.stderr.write("Error: --out path must not be empty\n")
        raise SystemExit(EXIT_BLOCKED)
    if "\x00" in raw_path or "\n" in raw_path or "\r" in raw_path:
        sys.stderr.write("Error: --out path contains invalid control characters\n")
        raise SystemExit(EXIT_BLOCKED)

    expanded = os.path.expanduser(raw_path)
    abs_path = os.path.abspath(expanded)
    try:
        real_path = os.path.realpath(abs_path)
    except OSError:
        real_path = abs_path

    for candidate in (raw_path, expanded, abs_path, real_path):
        if _is_tmp_path(candidate):
            sys.stderr.write("Error: --out refuses writing to /tmp\n")
            raise SystemExit(EXIT_BLOCKED)
        if _has_private_segment(candidate):
            sys.stderr.write("Error: --out refuses writing inside .private\n")
            raise SystemExit(EXIT_BLOCKED)

    effective_rt = telemetry_source
    if effective_rt is None:
        env_rt = os.environ.get("LOOP_CTL_ROUTING_TELEMETRY", "")
        if env_rt.strip():
            effective_rt = env_rt.strip()
    if _out_overlaps_routing_telemetry(abs_path, real_path, effective_rt):
        sys.stderr.write("Error: --out refuses overwriting routing telemetry source\n")
        raise SystemExit(EXIT_BLOCKED)

    out_p = Path(abs_path)
    if out_p.exists() and out_p.is_dir():
        sys.stderr.write(
            f"Error: --out target is a directory: {sanitize_text(raw_path, known_paths)}\n"
        )
        raise SystemExit(EXIT_BLOCKED)

    # Also check parent realpath in case parent is a symlink to /tmp or .private
    parent = out_p.parent
    try:
        real_parent = os.path.realpath(str(parent))
    except OSError:
        real_parent = str(parent)
    if _is_tmp_path(real_parent) or _has_private_segment(real_parent):
        sys.stderr.write("Error: --out parent resolves to forbidden /tmp or .private\n")
        raise SystemExit(EXIT_BLOCKED)

    return out_p


def validate_as_of(raw_val: Optional[str]) -> str:
    if raw_val is None:
        return date.today().isoformat()
    if not re.match(r"^\d{4}-\d{2}-\d{2}$", raw_val):
        sys.stderr.write(f"Error: invalid --as-of date \x27{_sanitize_reason(raw_val)}\x27 (expected YYYY-MM-DD)\n")
        raise SystemExit(EXIT_USAGE)
    try:
        datetime.strptime(raw_val, "%Y-%m-%d")
    except ValueError:
        sys.stderr.write(f"Error: invalid --as-of calendar date \x27{_sanitize_reason(raw_val)}\x27\n")
        raise SystemExit(EXIT_USAGE)
    return raw_val


def _read_roles_conf(roles_conf_path: Optional[str]) -> Dict[str, str]:
    candidates: List[Path] = []
    if roles_conf_path:
        candidates.append(Path(os.path.expanduser(roles_conf_path)))
    else:
        env_cfg = os.environ.get("WORKFLOW_CONFIG", "").strip()
        if env_cfg:
            candidates.append(Path(os.path.expanduser(env_cfg)))
        else:
            candidates.append(Path.home() / ".config" / "workflow" / "roles.conf")

    parsed: Dict[str, str] = {}
    for cand in candidates:
        try:
            if not cand.is_file():
                continue
            text = cand.read_text(encoding="utf-8")
        except OSError:
            continue
        for raw_line in text.splitlines():
            line = raw_line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            k, v = line.split("=", 1)
            key = k.strip()
            val = v.strip().strip("\"").strip("\x27")
            if key and val:
                parsed[key] = val
        break
    return parsed


def _first_existing_dir(candidates: Sequence[str]) -> Optional[str]:
    for cand in candidates:
        if cand and os.path.isdir(cand):
            return cand
    return None


def _resolve_roots(cfg: Mapping[str, Any]) -> Dict[str, Optional[str]]:
    if cfg["no_link"]:
        return {
            "workflow_root": None,
            "rag_root": None,
            "ac_root": None,
            "kevh_root": None,
            "mcts_root": None,
            "staging_dir": None,
            "rag_profile": None,
            "rag_corpus_root": None,
            "rag_db": None,
            "ac_python": None,
            "ac_memory_dir": None,
            "ac_memory_fixture": None,
        }

    roles = _read_roles_conf(cfg.get("roles_conf"))
    repo_root = Path(cfg["repo_root"])
    # Support both normal checkout (<playground>/ai-agent-loop) and worktree (<playground>/ai-agent-loop/.scratch/worktrees/<name>)
    playground_candidates: List[Path] = []
    for p in (repo_root.parent, repo_root.parent.parent, repo_root.parent.parent.parent, repo_root.parent.parent.parent.parent):
        if p not in playground_candidates:
            playground_candidates.append(p)

    def _disable_sibling_autodiscover() -> bool:
        return os.environ.get("LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER") == "1"

    def _find_sibling(*rel_paths: str) -> Optional[str]:
        if _disable_sibling_autodiscover():
            return None
        for base in playground_candidates:
            for rel in rel_paths:
                cand = base / rel
                if cand.is_dir():
                    return str(cand)
        return None

    def _pick_root(explicit: Optional[str], env_names: Sequence[str], role_keys: Sequence[str], *sibling_rels: str) -> Optional[str]:
        if explicit is not None:
            return os.path.expanduser(explicit)
        for env_name in env_names:
            val = os.environ.get(env_name, "").strip()
            if val:
                return os.path.expanduser(val)
        for rk in role_keys:
            val = roles.get(rk, "").strip()
            if val:
                return os.path.expanduser(val)
        return _find_sibling(*sibling_rels)

    workflow_root = _pick_root(
        cfg.get("workflow_root"),
        ("LOOP_CTL_WORKFLOW_ROOT", "WORKFLOW_HOME"),
        ("workflow_root",),
        "workflow",
    )
    rag_root = _pick_root(
        cfg.get("rag_root"),
        ("LOOP_CTL_RAG_ROOT", "WORKFLOW_RAG_HARNESS_ROOT"),
        ("rag_harness_root",),
        "rag-harness",
    )
    ac_root = _pick_root(
        cfg.get("ac_root"),
        ("LOOP_CTL_AC_ROOT", "WORKFLOW_AC_ROOT"),
        ("ac_root",),
        "project/agent-context-mcp-server",
        "agent-context-mcp-server",
    )
    kevh_root = _pick_root(
        cfg.get("kevh_root"),
        ("LOOP_CTL_KEVH_ROOT",),
        ("kevh_root",),
        "kev-harness",
    )
    mcts_root = _pick_root(
        cfg.get("mcts_root"),
        ("LOOP_CTL_MCTS_ROOT",),
        ("mcts_root",),
        "mcts-dual-system",
    )

    staging_dir: Optional[str] = None
    if cfg.get("staging_dir") is not None:
        staging_dir = os.path.expanduser(cfg["staging_dir"])
    elif os.environ.get("WORKFLOW_RAG_STAGING_DIR", "").strip():
        staging_dir = os.path.expanduser(os.environ["WORKFLOW_RAG_STAGING_DIR"].strip())
    elif not _disable_sibling_autodiscover():
        try:
            default_staging = Path.home() / ".local" / "share" / "rag-harness" / "staging"
            st = os.lstat(str(default_staging))
            if stat.S_ISDIR(st.st_mode):
                staging_dir = str(default_staging)
        except (OSError, RuntimeError):
            staging_dir = None

    rag_profile: Optional[str] = None
    if os.environ.get("WORKFLOW_RAG_PROFILE", "").strip():
        rag_profile = os.path.expanduser(os.environ["WORKFLOW_RAG_PROFILE"].strip())

    rag_corpus_root: Optional[str] = None
    if os.environ.get("WORKFLOW_RAG_CORPUS_ROOT", "").strip():
        rag_corpus_root = os.path.expanduser(os.environ["WORKFLOW_RAG_CORPUS_ROOT"].strip())

    rag_db: Optional[str] = None
    if cfg.get("rag_db") is not None:
        rag_db = os.path.expanduser(cfg["rag_db"])
    elif os.environ.get("WORKFLOW_RAG_DB", "").strip():
        rag_db = os.path.expanduser(os.environ["WORKFLOW_RAG_DB"].strip())
    elif roles.get("rag_db_path", "").strip():
        rag_db = os.path.expanduser(roles["rag_db_path"].strip())

    ac_python: Optional[str] = None
    if cfg.get("ac_python") is not None:
        ac_python = os.path.expanduser(cfg["ac_python"])
    elif os.environ.get("LOOP_CTL_AC_PYTHON", "").strip():
        ac_python = os.path.expanduser(os.environ["LOOP_CTL_AC_PYTHON"].strip())
    elif os.environ.get("WORKFLOW_AC_PYTHON", "").strip():
        ac_python = os.path.expanduser(os.environ["WORKFLOW_AC_PYTHON"].strip())
    elif roles.get("ac_python", "").strip():
        ac_python = os.path.expanduser(roles["ac_python"].strip())
    elif ac_root and os.path.isfile(os.path.join(ac_root, ".venv", "bin", "python")):
        ac_python = os.path.join(ac_root, ".venv", "bin", "python")

    ac_memory_dir: Optional[str] = None
    if cfg.get("ac_memory_dir") is not None:
        ac_memory_dir = os.path.expanduser(cfg["ac_memory_dir"])
    elif os.environ.get("LOOP_CTL_AC_MEMORY_DIR", "").strip():
        ac_memory_dir = os.path.expanduser(os.environ["LOOP_CTL_AC_MEMORY_DIR"].strip())

    ac_memory_fixture: Optional[str] = None
    if cfg.get("ac_memory_fixture") is not None:
        ac_memory_fixture = os.path.expanduser(cfg["ac_memory_fixture"])
    elif os.environ.get("LOOP_CTL_AC_MEMORY_FIXTURE", "").strip():
        ac_memory_fixture = os.path.expanduser(os.environ["LOOP_CTL_AC_MEMORY_FIXTURE"].strip())

    return {
        "workflow_root": workflow_root,
        "rag_root": rag_root,
        "ac_root": ac_root,
        "kevh_root": kevh_root,
        "mcts_root": mcts_root,
        "staging_dir": staging_dir,
        "rag_profile": rag_profile,
        "rag_corpus_root": rag_corpus_root,
        "rag_db": rag_db,
        "ac_python": ac_python,
        "ac_memory_dir": ac_memory_dir,
        "ac_memory_fixture": ac_memory_fixture,
    }


def _check_file(path: Optional[str], *, require_exec: bool = False) -> Dict[str, Any]:
    if not path or not os.path.isfile(path):
        return {"exists": False, "readable": False, "executable": False}
    readable = os.access(path, os.R_OK)
    executable = os.access(path, os.X_OK) if require_exec else readable
    return {"exists": True, "readable": readable, "executable": executable}


def _run_ro_cmd(
    cmd: Sequence[str],
    *,
    env_overrides: Optional[Mapping[str, str]] = None,
    strip_env_keys: Sequence[str] = (),
    timeout_sec: float = 10.0,
) -> Tuple[Optional[int], str, str, Optional[str]]:
    env = dict(os.environ)
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    env["LC_ALL"] = "C"
    for k in strip_env_keys:
        env.pop(k, None)
    if env_overrides:
        for k, v in env_overrides.items():
            env[k] = v
    try:
        proc = subprocess.run(
            list(cmd),
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            env=env,
            timeout=timeout_sec,
            check=False,
        )
        raw_out = proc.stdout or b""
        raw_err = proc.stderr or b""
        try:
            out_text = raw_out.decode("utf-8")
            err_text = raw_err.decode("utf-8")
        except UnicodeDecodeError:
            return None, "", "", "decode_error"
        return proc.returncode, out_text, err_text, None
    except subprocess.TimeoutExpired:
        return None, "", "", "timeout"
    except OSError as exc:
        return None, "", "", f"exec_{type(exc).__name__}"


def _safe_json_loads(raw: str) -> Any:
    text = raw.strip()
    if not text:
        return None
    try:
        return json.loads(text)
    except (ValueError, TypeError, RecursionError):
        return None


def _format_pending_line(state: str, count: Optional[int], reason: Optional[str]) -> str:
    if state == "count":
        return f"Pending RAG Approvals: {count}"
    if state == "zero":
        return "Pending RAG Approvals: 0"
    if state == "unavailable":
        return "Pending RAG Approvals: unavailable"
    safe = _sanitize_reason(reason or "error")
    return f"Pending RAG Approvals: unknown ({safe})"


def _opt_nonneg_int(val: Any) -> Optional[int]:
    if val is None or isinstance(val, bool) or not isinstance(val, int) or val < 0:
        return None
    return int(val)


def probe_pending(roots: Mapping[str, Optional[str]], no_link: bool) -> Dict[str, Any]:
    if no_link:
        return {
            "state": "unavailable",
            "count": None,
            "oldest_age_days": None,
            "reason": "no_link_mode",
            "line": "Pending RAG Approvals: unavailable",
            "source": "none",
        }

    wf_root = roots.get("workflow_root")
    rag_root = roots.get("rag_root")
    staging_dir = roots.get("staging_dir")
    rag_profile = roots.get("rag_profile")
    rag_corpus_root = roots.get("rag_corpus_root")

    pre_audit_pending = (
        os.path.join(wf_root, "teamwork-workflow", "skill", "scripts", "pre-audit-pending.sh")
        if wf_root
        else None
    )
    rag_queue_py = (
        os.path.join(rag_root, "setup", "rag-lib", "rag_queue.py")
        if rag_root
        else None
    )

    has_pre_audit = bool(pre_audit_pending and os.path.isfile(pre_audit_pending) and os.access(pre_audit_pending, os.R_OK))
    has_rag_queue = bool(rag_queue_py and os.path.isfile(rag_queue_py) and os.access(rag_queue_py, os.R_OK))

    if has_pre_audit:
        cmd: List[str] = ["/bin/bash", pre_audit_pending, "--json"]
        if has_rag_queue and rag_queue_py:
            cmd.extend(["--rag-queue", rag_queue_py])
        if staging_dir:
            cmd.extend(["--staging-dir", staging_dir])
        if rag_profile:
            cmd.extend(["--profile", rag_profile])
        if rag_corpus_root:
            cmd.extend(["--corpus-root", rag_corpus_root])
        rc, out, _err, exec_err = _run_ro_cmd(
            cmd,
            strip_env_keys=(
                "WORKFLOW_RAG_QUEUE_SCRIPT",
                "WORKFLOW_RAG_HARNESS_ROOT",
                "WORKFLOW_RAG_STAGING_DIR",
            ),
        )
        if exec_err:
            return {
                "state": "unknown",
                "count": None,
                "oldest_age_days": None,
                "reason": _sanitize_reason(exec_err),
                "line": _format_pending_line("unknown", None, exec_err),
                "source": "pre-audit-pending.sh",
            }
        if rc != 0:
            reason = f"exit_{rc}"
            return {
                "state": "unknown",
                "count": None,
                "oldest_age_days": None,
                "reason": reason,
                "line": _format_pending_line("unknown", None, reason),
                "source": "pre-audit-pending.sh",
            }
        obj = _safe_json_loads(out)
        if not isinstance(obj, dict):
            return {
                "state": "unknown",
                "count": None,
                "oldest_age_days": None,
                "reason": "invalid_json",
                "line": _format_pending_line("unknown", None, "invalid_json"),
                "source": "pre-audit-pending.sh",
            }
        state = obj.get("state")
        count = obj.get("pending_count")
        reason = obj.get("reason")
        oldest_age = _opt_nonneg_int(obj.get("oldest_age_days"))
        if state == "count" and isinstance(count, int) and not isinstance(count, bool) and count > 0:
            return {
                "state": "count",
                "count": count,
                "oldest_age_days": oldest_age,
                "reason": None,
                "line": _format_pending_line("count", count, None),
                "source": "pre-audit-pending.sh",
            }
        if state == "zero" and count == 0 and not isinstance(count, bool):
            return {
                "state": "zero",
                "count": 0,
                "oldest_age_days": oldest_age,
                "reason": None,
                "line": _format_pending_line("zero", 0, None),
                "source": "pre-audit-pending.sh",
            }
        if state == "unavailable":
            safe_reason = _sanitize_reason(str(reason or "unavailable"))
            return {
                "state": "unavailable",
                "count": None,
                "oldest_age_days": None,
                "reason": safe_reason,
                "line": "Pending RAG Approvals: unavailable",
                "source": "pre-audit-pending.sh",
            }
        safe_reason = _sanitize_reason(str(reason or f"invalid_state_{state}"))
        return {
            "state": "unknown",
            "count": None,
            "oldest_age_days": None,
            "reason": safe_reason,
            "line": _format_pending_line("unknown", None, safe_reason),
            "source": "pre-audit-pending.sh",
        }

    if has_rag_queue and rag_queue_py:
        cmd = [sys.executable, "-B", rag_queue_py, "list"]
        if rag_profile:
            cmd.extend(["--profile", rag_profile])
        if staging_dir:
            cmd.extend(["--staging-dir", staging_dir])
        if rag_corpus_root:
            cmd.extend(["--corpus-root", rag_corpus_root])
        rc, out, _err, exec_err = _run_ro_cmd(cmd)
        if exec_err:
            return {
                "state": "unknown",
                "count": None,
                "oldest_age_days": None,
                "reason": _sanitize_reason(exec_err),
                "line": _format_pending_line("unknown", None, exec_err),
                "source": "rag_queue.py",
            }
        raw_obj = _safe_json_loads(out)
        parsed: Optional[Dict[str, Any]] = raw_obj if isinstance(raw_obj, dict) else None
        payload = parsed.get("payload") if isinstance(parsed, dict) else None
        err_code = None
        if isinstance(payload, dict) and isinstance(payload.get("error"), str):
            err_code = payload.get("error")
        elif isinstance(parsed, dict) and isinstance(parsed.get("error"), str):
            err_code = parsed.get("error")

        if err_code == "STAGING_DIR_UNAVAILABLE":
            return {
                "state": "unavailable",
                "count": None,
                "oldest_age_days": None,
                "reason": "staging_dir_unavailable",
                "line": "Pending RAG Approvals: unavailable",
                "source": "rag_queue.py",
            }
        if rc != 0:
            reason = f"exit_{rc}_{err_code}" if err_code else f"exit_{rc}"
            safe = _sanitize_reason(reason)
            return {
                "state": "unknown",
                "count": None,
                "oldest_age_days": None,
                "reason": safe,
                "line": _format_pending_line("unknown", None, safe),
                "source": "rag_queue.py",
            }
        if parsed is None or parsed.get("ok") is not True or not isinstance(payload, dict):
            reason = _sanitize_reason(err_code or "invalid_payload")
            return {
                "state": "unknown",
                "count": None,
                "oldest_age_days": None,
                "reason": reason,
                "line": _format_pending_line("unknown", None, reason),
                "source": "rag_queue.py",
            }
        count = payload.get("pending_count")
        if isinstance(count, bool) or not isinstance(count, int) or count < 0:
            return {
                "state": "unknown",
                "count": None,
                "oldest_age_days": None,
                "reason": "invalid_pending_count",
                "line": _format_pending_line("unknown", None, "invalid_pending_count"),
                "source": "rag_queue.py",
            }
        oldest_age = _opt_nonneg_int(payload.get("oldest_age_days"))
        if count == 0:
            return {
                "state": "zero",
                "count": 0,
                "oldest_age_days": oldest_age if oldest_age is not None else 0,
                "reason": None,
                "line": "Pending RAG Approvals: 0",
                "source": "rag_queue.py",
            }
        return {
            "state": "count",
            "count": count,
            "oldest_age_days": oldest_age,
            "reason": None,
            "line": f"Pending RAG Approvals: {count}",
            "source": "rag_queue.py",
        }

    return {
        "state": "unavailable",
        "count": None,
        "oldest_age_days": None,
        "reason": "pending_probe_unavailable",
        "line": "Pending RAG Approvals: unavailable",
        "source": "none",
    }


def _scan_staging_oldest_age_days(staging_dir: Optional[str]) -> Optional[int]:
    if not staging_dir:
        return None
    try:
        st_dir = os.lstat(staging_dir)
    except OSError:
        return None
    if not stat.S_ISDIR(st_dir.st_mode) or not os.access(staging_dir, os.R_OK):
        return None

    now_epoch = time.time()
    max_age: Optional[int] = None
    walk_failed = False

    def _on_err(_exc: OSError) -> None:
        nonlocal walk_failed
        walk_failed = True

    for dirpath, dirnames, filenames in os.walk(staging_dir, onerror=_on_err):
        dirnames[:] = sorted(
            d
            for d in dirnames
            if d not in ("rejected", "promoted") and not d.startswith(".")
        )
        for fname in sorted(filenames):
            if fname.startswith(".") or not fname.endswith(".md"):
                continue
            full_path = os.path.join(dirpath, fname)
            try:
                st = os.lstat(full_path)
            except OSError:
                return None
            if stat.S_ISLNK(st.st_mode) or not stat.S_ISREG(st.st_mode):
                return None
            age = int((now_epoch - st.st_mtime) // 86400) if now_epoch > st.st_mtime else 0
            if max_age is None or age > max_age:
                max_age = age

    if walk_failed:
        return None
    return max_age


def _probe_oldest_age_days(
    roots: Mapping[str, Optional[str]],
    pending: Mapping[str, Any],
    no_link: bool,
    *,
    deep: bool,
) -> Optional[int]:
    if no_link or not deep:
        return None
    p_state = pending.get("state")
    if p_state in ("unavailable", "unknown"):
        return None
    direct_age = _opt_nonneg_int(pending.get("oldest_age_days"))
    if direct_age is not None:
        return direct_age
    if p_state == "zero":
        return 0
    if p_state != "count":
        return None

    rag_root = roots.get("rag_root")
    staging_dir = roots.get("staging_dir")
    rag_profile = roots.get("rag_profile")
    rag_corpus_root = roots.get("rag_corpus_root")
    rag_queue_py = (
        os.path.join(rag_root, "setup", "rag-lib", "rag_queue.py")
        if rag_root
        else None
    )
    if (
        pending.get("source") == "pre-audit-pending.sh"
        and rag_queue_py
        and os.path.isfile(rag_queue_py)
        and os.access(rag_queue_py, os.R_OK)
    ):
        cmd = [sys.executable, "-B", rag_queue_py, "list"]
        if rag_profile:
            cmd.extend(["--profile", rag_profile])
        if staging_dir:
            cmd.extend(["--staging-dir", staging_dir])
        if rag_corpus_root:
            cmd.extend(["--corpus-root", rag_corpus_root])
        rc, out, _err, exec_err = _run_ro_cmd(cmd)
        if exec_err is None and rc == 0 and out.strip():
            parsed = _safe_json_loads(out)
            if isinstance(parsed, dict) and parsed.get("ok") is True:
                payload = parsed.get("payload")
                if isinstance(payload, dict):
                    rq_age = _opt_nonneg_int(payload.get("oldest_age_days"))
                    if rq_age is not None:
                        return rq_age

    return _scan_staging_oldest_age_days(staging_dir)


def _probe_python_help(script_path: str, *, module_mode: bool = False, python_bin: Optional[str] = None, pythonpath: Optional[str] = None) -> str:
    py = python_bin or sys.executable
    if module_mode:
        cmd = [py, "-B", "-m", script_path, "--help"]
    else:
        cmd = [py, "-B", script_path, "--help"]
    env_ov = {"PYTHONPATH": pythonpath} if pythonpath else None
    rc, _out, _err, exec_err = _run_ro_cmd(cmd, env_overrides=env_ov, timeout_sec=8.0)
    if exec_err:
        return f"unknown ({_sanitize_reason(exec_err)})"
    if rc == 0:
        return "available"
    return f"unknown (exit_{rc})"


def probe_workflow(roots: Mapping[str, Optional[str]], no_link: bool, *, deep: bool = True) -> Dict[str, Any]:
    if no_link:
        return {
            "stage": "As-Is",
            "status": "standalone",
            "available": False,
            "capabilities": {
                "triage": "standalone",
                "circuit_breaker": "standalone",
                "state_gate": "standalone",
                "pending_surface": "standalone",
            },
            "reason": "no_link_mode",
        }

    wf_root = roots.get("workflow_root")
    if not wf_root or not os.path.isdir(wf_root):
        return {
            "stage": "As-Is",
            "status": "unavailable",
            "available": False,
            "capabilities": {
                "triage": "unavailable",
                "circuit_breaker": "unavailable",
                "state_gate": "unavailable",
                "pending_surface": "unavailable",
            },
            "reason": "workflow_root_missing",
        }

    rel_map = {
        "triage": os.path.join(wf_root, "teamwork-workflow", "skill", "scripts", "l0-triage.py"),
        "circuit_breaker": os.path.join(wf_root, "teamwork-workflow", "skill", "scripts", "l0-circuit-breaker.py"),
        "state_gate": os.path.join(wf_root, "teamwork-workflow", "skill", "scripts", "l0-state-gate.py"),
        "pending_surface": os.path.join(wf_root, "teamwork-workflow", "skill", "scripts", "pre-audit-pending.sh"),
        "dispatch": os.path.join(wf_root, "lib", "wf-dispatch.sh"),
    }

    checks: Dict[str, Any] = {}
    caps: Dict[str, str] = {}
    ok_count = 0
    for key, fpath in rel_map.items():
        info = _check_file(fpath, require_exec=(key in ("pending_surface", "dispatch")))
        checks[key] = info
        if key == "dispatch":
            continue
        if not info["exists"] or not info["readable"]:
            caps[key] = "unavailable"
        elif deep:
            if fpath.endswith(".py"):
                caps[key] = _probe_python_help(fpath)
            else:
                rc, _o, _e, err = _run_ro_cmd(["/bin/bash", "-n", fpath])
                rc_reason = f"exit_{rc}"
                caps[key] = "available" if (err is None and rc == 0) else f"unknown ({_sanitize_reason(err or rc_reason)})"
        else:
            caps[key] = "available" if info["executable"] or fpath.endswith(".py") else "degraded"
        if caps[key] == "available":
            ok_count += 1

    if ok_count == 4 and checks["dispatch"]["exists"]:
        status = "available"
        reason = None
    elif ok_count > 0:
        status = "degraded"
        reason = "partial_scripts_unavailable"
    elif any(c.startswith("unknown") for c in caps.values()):
        status = "unknown"
        reason = "workflow_probe_failed"
    else:
        status = "unavailable"
        reason = "workflow_scripts_missing"

    return {
        "stage": "As-Is",
        "status": status,
        "available": status in ("available", "degraded"),
        "capabilities": caps,
        "checks": checks,
        "reason": reason,
    }


def probe_rag(
    roots: Mapping[str, Optional[str]],
    pending: Mapping[str, Any],
    no_link: bool,
    *,
    oldest_age_days: Optional[int] = None,
) -> Dict[str, Any]:
    if no_link:
        return {
            "stage": "As-Is",
            "status": "standalone",
            "available": False,
            "data_source_configured": False,
            "pending_state": "unavailable",
            "pending_count": None,
            "oldest_age_days": None,
            "reason": "no_link_mode",
        }

    rag_root = roots.get("rag_root")
    if not rag_root or not os.path.isdir(rag_root):
        return {
            "stage": "As-Is",
            "status": "unavailable",
            "available": False,
            "data_source_configured": False,
            "pending_state": pending["state"],
            "pending_count": pending["count"],
            "oldest_age_days": oldest_age_days,
            "reason": "rag_root_missing",
        }

    files = {
        "rag_queue": os.path.join(rag_root, "setup", "rag-lib", "rag_queue.py"),
        "rag_cli": os.path.join(rag_root, "setup", "rag-lib", "rag.py"),
        "tw_adapter": os.path.join(rag_root, "setup", "rag-lib", "teamwork", "tw_adapter.py"),
    }
    checks = {k: _check_file(v) for k, v in files.items()}
    present_count = sum(1 for c in checks.values() if c["exists"] and c["readable"])
    staging_dir = roots.get("staging_dir")
    staging_configured = bool(
        staging_dir and os.path.isdir(staging_dir) and os.access(staging_dir, os.R_OK)
    )
    if pending["state"] == "unavailable" and pending.get("reason") == "staging_dir_unavailable":
        staging_configured = False

    if present_count == 0:
        status = "unavailable"
        reason: Optional[str] = "rag_scripts_missing"
        staging_configured = False
    elif pending["state"] == "unknown":
        status = "unknown"
        reason = pending.get("reason")
    elif present_count == len(files):
        status = "available"
        reason = (
            None
            if (pending["state"] in ("count", "zero") and staging_configured)
            else (pending.get("reason") or "staging_dir_unavailable")
        )
    else:
        status = "degraded"
        reason = "partial_rag_scripts_missing"

    return {
        "stage": "As-Is",
        "status": status,
        "available": status in ("available", "degraded"),
        "data_source_configured": staging_configured,
        "pending_state": pending["state"],
        "pending_count": pending["count"],
        "oldest_age_days": oldest_age_days,
        "checks": checks,
        "reason": reason,
    }


def _resolve_memory_source(
    roots: Mapping[str, Optional[str]],
    *,
    require_readable: bool = False,
) -> Tuple[Optional[str], Optional[str]]:
    mem_fixture = roots.get("ac_memory_fixture")
    mem_dir = roots.get("ac_memory_dir")
    if mem_fixture is not None or mem_dir is not None:
        if not require_readable:
            return mem_fixture, mem_dir
        valid_fixture = (
            mem_fixture
            if (mem_fixture and os.path.isfile(mem_fixture) and os.access(mem_fixture, os.R_OK))
            else None
        )
        valid_dir: Optional[str] = None
        if mem_dir and os.path.isdir(mem_dir) and os.access(mem_dir, os.R_OK):
            try:
                if any(Path(mem_dir).rglob("*.md")):
                    valid_dir = mem_dir
            except OSError:
                valid_dir = None
        return valid_fixture, valid_dir

    if os.environ.get("LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER") == "1":
        return None, None
    try:
        default_mem_dir = Path.home() / ".config" / "agent-context" / "memories" / "approved"
        if (
            default_mem_dir.is_dir()
            and os.access(str(default_mem_dir), os.R_OK)
            and any(default_mem_dir.rglob("*.md"))
        ):
            return None, str(default_mem_dir)
    except OSError:
        return None, None
    return None, None


def probe_agent_context(
    roots: Mapping[str, Optional[str]],
    as_of: str,
    no_link: bool,
    *,
    deep: bool = True,
) -> Dict[str, Any]:
    if no_link:
        return {
            "stage": "As-Is",
            "status": "standalone",
            "available": False,
            "memory_lifecycle": "standalone",
            "memory_source_configured": False,
            "rag_available": False,
            "stale_count": None,
            "conflict_count": None,
            "conflict_reason": "rag_db_unavailable",
            "draft_candidate_count": None,
            "total_entries": None,
            "reason": "no_link_mode",
        }

    ac_root = roots.get("ac_root")
    if not ac_root or not os.path.isdir(ac_root):
        return {
            "stage": "As-Is",
            "status": "unavailable",
            "available": False,
            "memory_lifecycle": "unavailable",
            "memory_source_configured": False,
            "rag_available": False,
            "stale_count": None,
            "conflict_count": None,
            "conflict_reason": "rag_db_unavailable",
            "draft_candidate_count": None,
            "total_entries": None,
            "reason": "ac_root_missing",
        }

    lifecycle_cli = os.path.join(ac_root, "src", "agent_context", "memory_lifecycle", "cli.py")
    main_cli = os.path.join(ac_root, "src", "agent_context", "cli.py")
    checks = {
        "memory_lifecycle_cli": _check_file(lifecycle_cli),
        "agent_context_cli": _check_file(main_cli),
    }

    if not checks["memory_lifecycle_cli"]["exists"] or not checks["memory_lifecycle_cli"]["readable"]:
        return {
            "stage": "As-Is",
            "status": "unavailable",
            "available": False,
            "memory_lifecycle": "unavailable",
            "memory_source_configured": False,
            "rag_available": False,
            "stale_count": None,
            "conflict_count": None,
            "conflict_reason": "rag_db_unavailable",
            "draft_candidate_count": None,
            "total_entries": None,
            "checks": checks,
            "reason": "memory_lifecycle_cli_missing",
        }

    src_dir = os.path.join(ac_root, "src")
    py_candidates: List[str] = []
    if roots.get("ac_python"):
        py_candidates.append(str(roots["ac_python"]))
    if sys.executable not in py_candidates:
        py_candidates.append(sys.executable)

    working_py: Optional[str] = None
    last_err: Optional[str] = None
    if deep:
        for py in py_candidates:
            if not os.path.isfile(py) or not os.access(py, os.X_OK):
                last_err = "ac_python_not_executable"
                continue
            res = _probe_python_help(
                "agent_context.memory_lifecycle.cli",
                module_mode=True,
                python_bin=py,
                pythonpath=src_dir,
            )
            if res == "available":
                working_py = py
                break
            last_err = res
    else:
        for py in py_candidates:
            if os.path.isfile(py) and os.access(py, os.X_OK):
                working_py = py
                break

    if not working_py:
        reason = _sanitize_reason(last_err or "ac_python_unavailable")
        return {
            "stage": "As-Is",
            "status": "unknown" if deep else "degraded",
            "available": False,
            "memory_lifecycle": f"unknown ({reason})" if deep else "unavailable",
            "memory_source_configured": False,
            "rag_available": False,
            "stale_count": None,
            "conflict_count": None,
            "conflict_reason": "rag_db_unavailable",
            "draft_candidate_count": None,
            "total_entries": None,
            "checks": checks,
            "reason": reason,
        }

    if not deep:
        mem_fixture, mem_dir = _resolve_memory_source(roots, require_readable=True)
        mem_configured = bool(mem_fixture or mem_dir)
        return {
            "stage": "As-Is",
            "status": "available",
            "available": True,
            "memory_lifecycle": "available",
            "memory_source_configured": mem_configured,
            "rag_available": None,
            "stale_count": None,
            "conflict_count": None,
            "conflict_reason": None,
            "draft_candidate_count": None,
            "total_entries": None,
            "checks": checks,
            "reason": None if mem_configured else "memory_source_unconfigured",
        }

    # Resolve optional memory source (never crash if default ~/.config is sandboxed/missing)
    mem_fixture, mem_dir = _resolve_memory_source(roots, require_readable=False)

    if not mem_fixture and not mem_dir:
        return {
            "stage": "As-Is",
            "status": "available",
            "available": True,
            "memory_lifecycle": "available",
            "memory_source_configured": False,
            "rag_available": False,
            "stale_count": None,
            "conflict_count": None,
            "conflict_reason": "rag_db_unavailable",
            "draft_candidate_count": None,
            "total_entries": None,
            "checks": checks,
            "reason": "memory_source_unconfigured",
        }

    cmd = [working_py, "-B", "-m", "agent_context.memory_lifecycle.cli"]
    if mem_fixture:
        cmd.extend(["--memory-fixture", mem_fixture])
    elif mem_dir:
        cmd.extend(["--memory-dir", mem_dir])
    rag_db_raw = roots.get("rag_db")
    rag_db_readable = bool(
        rag_db_raw and os.path.isfile(str(rag_db_raw)) and os.access(str(rag_db_raw), os.R_OK)
    )
    if rag_db_readable:
        cmd.extend(["--rag-db", str(rag_db_raw)])
    cmd.extend(["--as-of", as_of])

    rc, out, _err, exec_err = _run_ro_cmd(cmd, env_overrides={"PYTHONPATH": src_dir}, timeout_sec=10.0)
    if exec_err or rc != 0:
        reason = _sanitize_reason(exec_err or f"exit_{rc}")
        return {
            "stage": "As-Is",
            "status": "unknown",
            "available": False,
            "memory_lifecycle": f"unknown ({reason})",
            "memory_source_configured": True,
            "rag_available": False,
            "stale_count": None,
            "conflict_count": None,
            "conflict_reason": "rag_db_unavailable",
            "draft_candidate_count": None,
            "total_entries": None,
            "checks": checks,
            "reason": reason,
        }

    data = _safe_json_loads(out)

    if not isinstance(data, dict) or data.get("ok") is not True:
        err_code = None
        if isinstance(data, dict) and isinstance(data.get("error"), dict):
            err_code = data["error"].get("code")
        reason = _sanitize_reason(str(err_code or "invalid_json"))
        return {
            "stage": "As-Is",
            "status": "unknown",
            "available": False,
            "memory_lifecycle": f"unknown ({reason})",
            "memory_source_configured": True,
            "rag_available": False,
            "stale_count": None,
            "conflict_count": None,
            "conflict_reason": "rag_db_unavailable",
            "draft_candidate_count": None,
            "total_entries": None,
            "checks": checks,
            "reason": reason,
        }

    stale_list = data.get("stale_candidates")
    conflict_list = data.get("conflicts")
    draft_list = data.get("draft_candidates")
    total_entries = data.get("total_entries")

    if not isinstance(stale_list, list) or not isinstance(conflict_list, list):
        return {
            "stage": "As-Is",
            "status": "unknown",
            "available": False,
            "memory_lifecycle": "unknown (missing_fields)",
            "memory_source_configured": True,
            "rag_available": False,
            "stale_count": None,
            "conflict_count": None,
            "conflict_reason": "rag_db_unavailable",
            "draft_candidate_count": None,
            "total_entries": None,
            "checks": checks,
            "reason": "missing_fields",
        }

    rag_available = bool(rag_db_readable and data.get("rag_available") is True)
    if rag_available:
        conflict_count: Optional[int] = len(conflict_list)
        conflict_reason: Optional[str] = None
        ac_reason: Optional[str] = None
    else:
        conflict_count = None
        conflict_reason = "rag_db_unavailable"
        ac_reason = "rag_db_unavailable"

    return {
        "stage": "As-Is",
        "status": "available",
        "available": True,
        "memory_lifecycle": "available",
        "memory_source_configured": True,
        "rag_available": rag_available,
        "stale_count": len(stale_list),
        "conflict_count": conflict_count,
        "conflict_reason": conflict_reason,
        "draft_candidate_count": len(draft_list) if isinstance(draft_list, list) else None,
        "total_entries": total_entries if isinstance(total_entries, int) and not isinstance(total_entries, bool) else None,
        "checks": checks,
        "reason": ac_reason,
    }


_MAX_CALIBRATION_BYTES = 1048576
_CALIBRATION_REPORT_REL_PATHS = (
    "calibration-report.json",
    "calibration_report.json",
    "reports/calibration-report.json",
    "reports/calibration_report.json",
    "calibration/calibration-report.json",
    "calibration/calibration_report.json",
)


def _empty_calibration_telemetry(state: str) -> Dict[str, Any]:
    return {
        "state": state,
        "ece": None,
        "ece_max": None,
        "abstain_rate": None,
        "system1_calls_after_rollback": None,
        "sample_count": None,
        "human_approved": None,
        "can_promote": None,
        "recommendation": None,
    }


def _reject_nonfinite_json(literal: str) -> Any:
    raise ValueError(f"non-finite JSON constant: {literal}")


def _extract_opt_float(src: Mapping[str, Any], fallback: Mapping[str, Any], key: str) -> Optional[float]:
    val = src[key] if key in src else fallback.get(key)
    if val is None:
        return None
    if isinstance(val, bool) or not isinstance(val, (int, float)):
        raise ValueError(f"expected float for {key}")
    try:
        fval = float(val)
    except (ValueError, OverflowError, TypeError) as exc:
        raise ValueError(f"invalid float for {key}") from exc
    if not math.isfinite(fval):
        raise ValueError(f"non-finite float for {key}")
    return fval


def _extract_opt_int(src: Mapping[str, Any], fallback: Mapping[str, Any], key: str) -> Optional[int]:
    val = src[key] if key in src else fallback.get(key)
    if val is None:
        return None
    if isinstance(val, bool) or not isinstance(val, int):
        raise ValueError(f"expected int for {key}")
    return val


def _extract_opt_bool(src: Mapping[str, Any], fallback: Mapping[str, Any], key: str) -> Optional[bool]:
    val = src[key] if key in src else fallback.get(key)
    if val is None:
        return None
    if not isinstance(val, bool):
        raise ValueError(f"expected bool for {key}")
    return val


def _extract_opt_str(src: Mapping[str, Any], fallback: Mapping[str, Any], key: str) -> Optional[str]:
    val = src[key] if key in src else fallback.get(key)
    if val is None:
        return None
    if not isinstance(val, str):
        raise ValueError(f"expected str for {key}")
    cleaned = val.strip()
    return cleaned if cleaned else None


def _open_calibration_report_fd(priv_fd: int) -> Tuple[str, Optional[int]]:
    dir_flags = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW
    file_flags = os.O_RDONLY | os.O_NOFOLLOW
    for rel_path in _CALIBRATION_REPORT_REL_PATHS:
        parts = rel_path.split("/")
        opened_dirs: List[int] = []
        cur_fd = priv_fd
        missing_dir = False
        try:
            for seg in parts[:-1]:
                try:
                    next_fd = os.open(seg, dir_flags, dir_fd=cur_fd)
                except FileNotFoundError:
                    missing_dir = True
                    break
                except OSError:
                    return "unknown", None
                opened_dirs.append(next_fd)
                cur_fd = next_fd
            if missing_dir:
                continue
            try:
                file_fd = os.open(parts[-1], file_flags, dir_fd=cur_fd)
            except FileNotFoundError:
                continue
            except OSError:
                return "unknown", None
            return "found", file_fd
        finally:
            for dfd in reversed(opened_dirs):
                try:
                    os.close(dfd)
                except OSError:
                    pass
    return "unavailable", None


def _probe_calibration_telemetry(repo_root: str, private_mode: str) -> Dict[str, Any]:
    if private_mode == "public_forced":
        return _empty_calibration_telemetry("public_forced")

    env_priv = os.environ.get("KEV_HARNESS_PRIVATE_DIR", "").strip()
    if env_priv:
        if "\x00" in env_priv:
            return _empty_calibration_telemetry("unknown")
        expanded = Path(os.path.expanduser(env_priv))
        if str(expanded).startswith("~"):
            return _empty_calibration_telemetry("unknown")
        priv_candidate = expanded if expanded.is_absolute() else (Path(repo_root) / expanded)
    else:
        priv_candidate = Path(repo_root) / ".private"

    dir_flags = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW
    priv_fd = -1
    file_fd = -1
    try:
        try:
            priv_fd = os.open(str(priv_candidate), dir_flags)
        except FileNotFoundError:
            return _empty_calibration_telemetry("unavailable")
        except OSError:
            return _empty_calibration_telemetry("unknown")

        try:
            repo_st = os.stat(repo_root)
            priv_fst = os.fstat(priv_fd)
        except OSError:
            return _empty_calibration_telemetry("unknown")
        if (priv_fst.st_dev, priv_fst.st_ino) == (repo_st.st_dev, repo_st.st_ino):
            return _empty_calibration_telemetry("unknown")

        probe_status, file_fd_opt = _open_calibration_report_fd(priv_fd)
        if probe_status != "found" or file_fd_opt is None:
            return _empty_calibration_telemetry(probe_status)
        file_fd = file_fd_opt

        try:
            fst = os.fstat(file_fd)
            if not stat.S_ISREG(fst.st_mode) or fst.st_size > _MAX_CALIBRATION_BYTES:
                return _empty_calibration_telemetry("unknown")
            fh = os.fdopen(file_fd, "r", encoding="utf-8")
            file_fd = -1
            with fh:
                raw_text = fh.read(_MAX_CALIBRATION_BYTES + 1)
        except (OSError, UnicodeDecodeError):
            return _empty_calibration_telemetry("unknown")
    finally:
        if file_fd >= 0:
            try:
                os.close(file_fd)
            except OSError:
                pass
        if priv_fd >= 0:
            try:
                os.close(priv_fd)
            except OSError:
                pass

    if len(raw_text) > _MAX_CALIBRATION_BYTES or len(raw_text.encode("utf-8")) > _MAX_CALIBRATION_BYTES:
        return _empty_calibration_telemetry("unknown")

    try:
        parsed = json.loads(raw_text, parse_constant=_reject_nonfinite_json)
    except (ValueError, OverflowError, TypeError, RecursionError):
        return _empty_calibration_telemetry("unknown")

    if not isinstance(parsed, dict):
        return _empty_calibration_telemetry("unknown")

    report_node = parsed.get("report")
    if "report" in parsed and report_node is not None and not isinstance(report_node, dict):
        return _empty_calibration_telemetry("unknown")
    src = report_node if isinstance(report_node, dict) else parsed

    try:
        ece = _extract_opt_float(src, parsed, "ece")
        ece_max = _extract_opt_float(src, parsed, "ece_max")
        abstain_rate = _extract_opt_float(src, parsed, "abstain_rate")
        system1_calls_after_rollback = _extract_opt_int(src, parsed, "system1_calls_after_rollback")
        sample_count = _extract_opt_int(src, parsed, "sample_count")
        human_approved = _extract_opt_bool(src, parsed, "human_approved")
        can_promote = _extract_opt_bool(src, parsed, "can_promote")
        recommendation = _extract_opt_str(src, parsed, "recommendation")
    except (ValueError, OverflowError, TypeError):
        return _empty_calibration_telemetry("unknown")

    if all(
        v is None
        for v in (
            ece,
            ece_max,
            abstain_rate,
            system1_calls_after_rollback,
            sample_count,
            human_approved,
            can_promote,
            recommendation,
        )
    ):
        return _empty_calibration_telemetry("unknown")

    return {
        "state": "available",
        "ece": ece,
        "ece_max": ece_max,
        "abstain_rate": abstain_rate,
        "system1_calls_after_rollback": system1_calls_after_rollback,
        "sample_count": sample_count,
        "human_approved": human_approved,
        "can_promote": can_promote,
        "recommendation": recommendation,
    }


_RT_SCHEMA_VERSION = "routing-telemetry/1"
_RT_MAX_FILE_BYTES = 1048576
_RT_MAX_LINE_BYTES = 8192
_RT_VALID_ROUTES = ("fast", "standard", "mcts")
_RT_ROUTE_RANK = {"fast": 0, "standard": 1, "mcts": 2}
_RT_VALID_RISK_LEVELS = ("low", "medium", "high")
_RT_VALID_BREAKER_STATES = ("closed", "open", "half-open")
_RT_VALID_BREAKER_ACTIONS = ("continue", "abort_replan", "escalate_mcts")
_RT_VALID_OUTCOME_RESULTS = ("passed", "failed", "reworked", "escalated")
_RT_VALID_RISK_TAGS: FrozenSet[str] = frozenset(
    {
        "payment",
        "billing",
        "finance",
        "financial",
        "transaction",
        "金流",
        "auth",
        "authz",
        "authn",
        "permission",
        "rbac",
        "acl",
        "privilege",
        "security_boundary",
        "權限",
        "batch_delete",
        "bulk_delete",
        "mass_delete",
        "truncate",
        "drop_table",
        "批次刪除",
        "irreversible_data_change",
        "irreversible_data_mutation",
        "irreversible_migration",
        "destructive_migration",
        "schema_drop",
        "data_wipe",
        "不可逆資料異動",
        "l0_gate",
        "l0_gates",
        "l0_redline",
        "l0_state_gate",
        "l0_audit_gate",
        "l0_閘門",
        "l0閘門",
    }
)
_RT_VALID_BREAKER_REASON_CODES: FrozenSet[str] = frozenset(
    {
        "consecutive_failures_threshold_reached",
        "scope_out_of_bounds",
        "half_open_probe_failed",
        "circuit_already_open",
        "absolute_path_forbidden",
        "path_traversal_escape",
        "invalid_path_type",
        "invalid_empty_path",
        "invalid_nul_byte",
        "invalid_control_char",
        "invalid_path",
        "missing_observation",
        "empty_sample",
    }
)
_RT_COMMON_KEYS: FrozenSet[str] = frozenset({"schema", "event_type", "task_id", "ts"})
_RT_TRIAGE_KEYS: FrozenSet[str] = _RT_COMMON_KEYS | frozenset(
    {"features", "score", "risk_level", "l0_route", "adopted_route"}
)
_RT_TRIAGE_FEATURE_KEYS: FrozenSet[str] = frozenset(
    {
        "changed_files_count",
        "cross_module_edges",
        "similar_failure_count",
        "spec_ambiguity",
        "coverage_gap",
        "matched_risk_tags",
    }
)
_RT_BREAKER_KEYS: FrozenSet[str] = _RT_COMMON_KEYS | frozenset(
    {
        "state",
        "should_trip",
        "recommended_action",
        "executed_abort",
        "consecutive_failures",
        "reason_codes",
    }
)
_RT_OUTCOME_KEYS: FrozenSet[str] = _RT_COMMON_KEYS | frozenset({"result"})
_RT_EVENT_KEYS: Dict[str, FrozenSet[str]] = {
    "triage": _RT_TRIAGE_KEYS,
    "breaker": _RT_BREAKER_KEYS,
    "outcome": _RT_OUTCOME_KEYS,
}
_RT_TASK_ID_RE = re.compile(r"\A[A-Za-z0-9][A-Za-z0-9._-]{0,63}\Z")
_RT_UTC_ISO8601_RE = re.compile(
    r"\A(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2})(?:\.(\d{1,6}))?(Z|\+00:00)\Z"
)
_RT_WINDOWS_DRIVE_RE = re.compile(r"[A-Za-z]:[\\/]")
_RT_FORBIDDEN_PATH_PREFIX_RE = re.compile(
    r"(?:^|[^A-Za-z0-9_])/(?:users|home|etc|tmp|private/tmp)(?:/|$)",
    re.IGNORECASE,
)
_RT_FORBIDDEN_PATH_SUBSTRINGS = (
    "/users/",
    "/home/",
    "/etc/",
    "/tmp/",
    "/private/tmp/",
)


class _RtValidationError(ValueError):
    def __init__(self, reason_code: str) -> None:
        super().__init__(reason_code)
        self.reason_code = reason_code


def _empty_routing_telemetry(state: str, reason: Optional[str]) -> Dict[str, Any]:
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
        "reason": _sanitize_reason(reason) if reason is not None else None,
    }


def _rt_reject_duplicate_keys(pairs: List[Tuple[str, Any]]) -> Dict[str, Any]:
    obj: Dict[str, Any] = {}
    for key, val in pairs:
        if key in obj:
            raise _RtValidationError("duplicate_json_key")
        obj[key] = val
    return obj


def _rt_check_safe_string(value: str, *, allow_double_dot: bool = False) -> None:
    if any(ord(ch) < 0x20 or ord(ch) == 0x7F for ch in value):
        raise _RtValidationError("forbidden_string_pattern")
    if not allow_double_dot and ".." in value:
        raise _RtValidationError("forbidden_string_pattern")
    lower = value.lower()
    for token in _RT_FORBIDDEN_PATH_SUBSTRINGS:
        if token in lower:
            raise _RtValidationError("forbidden_string_pattern")
    if _RT_FORBIDDEN_PATH_PREFIX_RE.search(value) or _RT_WINDOWS_DRIVE_RE.search(value):
        raise _RtValidationError("forbidden_string_pattern")


def _rt_scan_all_strings(
    obj: Any, depth: int = 0, *, allow_double_dot: bool = False
) -> None:
    if depth > 8:
        raise _RtValidationError("invalid_structure")
    if isinstance(obj, str):
        _rt_check_safe_string(obj, allow_double_dot=allow_double_dot)
    elif isinstance(obj, Mapping):
        for key, val in obj.items():
            if not isinstance(key, str):
                raise _RtValidationError("invalid_structure")
            _rt_check_safe_string(key)
            _rt_scan_all_strings(
                val,
                depth + 1,
                allow_double_dot=(depth == 0 and key == "task_id"),
            )
    elif isinstance(obj, (list, tuple)):
        for item in obj:
            _rt_scan_all_strings(item, depth + 1)


def _rt_require_non_neg_int(value: Any) -> int:
    if isinstance(value, bool) or not isinstance(value, int) or value < 0:
        raise _RtValidationError("invalid_field_value")
    return value


def _rt_require_unit_float(value: Any) -> float:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise _RtValidationError("invalid_field_value")
    try:
        num = float(value)
    except (ValueError, OverflowError, TypeError) as exc:
        raise _RtValidationError("invalid_field_value") from exc
    if not math.isfinite(num) or num < 0.0 or num > 1.0:
        raise _RtValidationError("invalid_field_value")
    return 0.0 if num == 0.0 else num


def _rt_validate_utc_ts(value: Any) -> str:
    if not isinstance(value, str):
        raise _RtValidationError("invalid_timestamp")
    match = _RT_UTC_ISO8601_RE.fullmatch(value)
    if not match:
        raise _RtValidationError("invalid_timestamp")
    base, frac = match.group(1), match.group(2)
    if frac is not None:
        padded_frac = frac.ljust(6, "0")
        iso_norm = f"{base}.{padded_frac}+00:00"
    else:
        iso_norm = f"{base}+00:00"
    try:
        parsed = datetime.fromisoformat(iso_norm)
    except ValueError as exc:
        raise _RtValidationError("invalid_timestamp") from exc
    if parsed.tzinfo is None or parsed.utcoffset() != timedelta(0):
        raise _RtValidationError("invalid_timestamp")
    return value


def _rt_validate_triage_features(raw_features: Any) -> None:
    if not isinstance(raw_features, Mapping):
        raise _RtValidationError("invalid_field_value")
    actual_keys = set(raw_features.keys())
    if actual_keys - _RT_TRIAGE_FEATURE_KEYS:
        raise _RtValidationError("forbidden_or_unknown_key")
    if _RT_TRIAGE_FEATURE_KEYS - actual_keys:
        raise _RtValidationError("missing_required_key")
    _rt_require_non_neg_int(raw_features["changed_files_count"])
    _rt_require_non_neg_int(raw_features["cross_module_edges"])
    _rt_require_non_neg_int(raw_features["similar_failure_count"])
    _rt_require_unit_float(raw_features["spec_ambiguity"])
    _rt_require_unit_float(raw_features["coverage_gap"])
    tags = raw_features["matched_risk_tags"]
    if not isinstance(tags, list):
        raise _RtValidationError("invalid_field_value")
    for tag in tags:
        if not isinstance(tag, str) or tag not in _RT_VALID_RISK_TAGS:
            raise _RtValidationError("invalid_risk_tag")


def _rt_validate_reason_codes(value: Any) -> None:
    if not isinstance(value, list):
        raise _RtValidationError("invalid_field_value")
    for code in value:
        if not isinstance(code, str) or code not in _RT_VALID_BREAKER_REASON_CODES:
            raise _RtValidationError("invalid_reason_code")


def _rt_validate_event(parsed: Mapping[str, Any]) -> Tuple[str, str, Optional[str], Optional[str], bool]:
    _rt_scan_all_strings(parsed)
    schema = parsed.get("schema")
    if not isinstance(schema, str) or schema != _RT_SCHEMA_VERSION:
        raise _RtValidationError("invalid_schema")
    event_type = parsed.get("event_type")
    if not isinstance(event_type, str) or event_type not in _RT_EVENT_KEYS:
        raise _RtValidationError("invalid_event_type")
    expected_keys = _RT_EVENT_KEYS[event_type]
    actual_keys = set(parsed.keys())
    if actual_keys - expected_keys:
        raise _RtValidationError("forbidden_or_unknown_key")
    if expected_keys - actual_keys:
        raise _RtValidationError("missing_required_key")
    task_id = parsed["task_id"]
    if not isinstance(task_id, str) or not _RT_TASK_ID_RE.fullmatch(task_id):
        raise _RtValidationError("invalid_task_id")
    _rt_validate_utc_ts(parsed["ts"])

    if event_type == "triage":
        _rt_validate_triage_features(parsed["features"])
        _rt_require_unit_float(parsed["score"])
        risk_level = parsed["risk_level"]
        if not isinstance(risk_level, str) or risk_level not in _RT_VALID_RISK_LEVELS:
            raise _RtValidationError("invalid_field_value")
        l0_route = parsed["l0_route"]
        adopted_route = parsed["adopted_route"]
        if not isinstance(l0_route, str) or l0_route not in _RT_ROUTE_RANK:
            raise _RtValidationError("invalid_route")
        if not isinstance(adopted_route, str) or adopted_route not in _RT_ROUTE_RANK:
            raise _RtValidationError("invalid_route")
        if _RT_ROUTE_RANK[adopted_route] < _RT_ROUTE_RANK[l0_route]:
            raise _RtValidationError("illegal_downgrade")
        return event_type, task_id, l0_route, adopted_route, False

    if event_type == "breaker":
        b_state = parsed["state"]
        if not isinstance(b_state, str) or b_state not in _RT_VALID_BREAKER_STATES:
            raise _RtValidationError("invalid_field_value")
        if not isinstance(parsed["should_trip"], bool):
            raise _RtValidationError("invalid_field_value")
        action = parsed["recommended_action"]
        if not isinstance(action, str) or action not in _RT_VALID_BREAKER_ACTIONS:
            raise _RtValidationError("invalid_field_value")
        if parsed["executed_abort"] is not False:
            raise _RtValidationError("executed_abort_violation")
        _rt_require_non_neg_int(parsed["consecutive_failures"])
        _rt_validate_reason_codes(parsed["reason_codes"])
        return event_type, task_id, None, None, (action != "continue")

    outcome_res = parsed["result"]
    if not isinstance(outcome_res, str) or outcome_res not in _RT_VALID_OUTCOME_RESULTS:
        raise _RtValidationError("invalid_field_value")
    return event_type, task_id, None, None, False


def _rt_validate_raw_path(raw_val: str) -> Optional[str]:
    if not isinstance(raw_val, str) or not raw_val.strip():
        return "invalid_path"
    if any(ord(ch) < 0x20 or ord(ch) == 0x7F for ch in raw_val):
        return "invalid_path"
    if "\\" in raw_val or _RT_WINDOWS_DRIVE_RE.search(raw_val):
        return "invalid_path"
    if _is_tmp_path(raw_val):
        return "forbidden_tmp_path"
    if ".." in Path(raw_val).parts:
        return "path_escape"
    return None


def _rt_normalize_darwin_var(abs_path: Path) -> Path:
    parts = abs_path.parts
    if sys.platform == "darwin" and len(parts) >= 2 and parts[0] == "/" and parts[1] == "var":
        try:
            if os.path.realpath("/var") == "/private/var":
                return Path("/private/var", *parts[2:])
        except OSError:
            pass
    return abs_path


def _rt_open_dir_chain_nofollow(abs_dir: Path) -> Tuple[Optional[int], Optional[str]]:
    norm_dir = _rt_normalize_darwin_var(abs_dir)
    parts = norm_dir.parts
    if not parts or parts[0] != "/":
        return None, "invalid_parent_path"

    dir_flags = os.O_RDONLY | os.O_DIRECTORY | getattr(os, "O_NOFOLLOW", 0)
    cur_fd = -1
    try:
        try:
            cur_fd = os.open("/", dir_flags)
        except OSError:
            return None, "invalid_parent_path"

        for seg in parts[1:]:
            if seg in ("", "."):
                continue
            if seg == "..":
                return None, "path_escape"
            try:
                next_fd = os.open(seg, dir_flags, dir_fd=cur_fd)
            except FileNotFoundError:
                return None, "file_not_found"
            except OSError as exc:
                if exc.errno == errno.ELOOP:
                    return None, "symlink_forbidden"
                try:
                    seg_st = os.lstat(seg, dir_fd=cur_fd)
                    if stat.S_ISLNK(seg_st.st_mode):
                        return None, "symlink_forbidden"
                except OSError:
                    pass
                return None, "invalid_parent_path"
            prev_fd = cur_fd
            cur_fd = next_fd
            try:
                os.close(prev_fd)
            except OSError:
                pass

        result_fd = cur_fd
        cur_fd = -1
        return result_fd, None
    finally:
        if cur_fd >= 0:
            try:
                os.close(cur_fd)
            except OSError:
                pass


def _normalize_rt_root(raw_dir: str) -> Tuple[Optional[Path], Optional[str]]:
    root_err = _rt_validate_raw_path(raw_dir)
    if root_err is not None:
        return None, root_err
    root_exp = os.path.expanduser(raw_dir)
    if root_exp.startswith("~"):
        return None, "invalid_root"
    root_p = Path(root_exp)
    abs_root = Path(os.path.abspath(str(root_p if root_p.is_absolute() else (Path.cwd() / root_p))))
    if abs_root == Path("/") or _is_tmp_path(str(abs_root)):
        return None, ("forbidden_tmp_path" if _is_tmp_path(str(abs_root)) else "invalid_root")
    abs_root = _rt_normalize_darwin_var(abs_root)
    if abs_root == Path("/") or _is_tmp_path(str(abs_root)):
        return None, ("forbidden_tmp_path" if _is_tmp_path(str(abs_root)) else "invalid_root")
    return abs_root, None


def _rt_open_file_fd(
    raw_file: str, raw_root: Optional[str], default_root: str
) -> Tuple[str, Optional[int], Optional[str]]:
    file_err = _rt_validate_raw_path(raw_file)
    if file_err is not None:
        return "unknown", None, file_err

    file_exp = os.path.expanduser(raw_file)
    if file_exp.startswith("~"):
        return "unknown", None, "invalid_path"
    file_p = Path(file_exp)
    abs_file = Path(os.path.abspath(str(file_p if file_p.is_absolute() else (Path.cwd() / file_p))))
    if _is_tmp_path(str(abs_file)):
        return "unknown", None, "forbidden_tmp_path"
    abs_file = _rt_normalize_darwin_var(abs_file)
    if _is_tmp_path(str(abs_file)):
        return "unknown", None, "forbidden_tmp_path"
    if abs_file == Path("/") or not abs_file.name:
        return "unknown", None, "not_regular_file"

    dir_flags = os.O_RDONLY | os.O_DIRECTORY | getattr(os, "O_NOFOLLOW", 0)
    file_flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_NONBLOCK", 0)

    def _open_leaf_in_dir(dir_fd: int, leaf_name: str) -> Tuple[str, Optional[int], Optional[str]]:
        try:
            file_fd = os.open(leaf_name, file_flags, dir_fd=dir_fd)
        except FileNotFoundError:
            return "unavailable", None, "file_not_found"
        except OSError as exc:
            if exc.errno == errno.ELOOP:
                return "unknown", None, "symlink_forbidden"
            try:
                leaf_st = os.lstat(leaf_name, dir_fd=dir_fd)
                if stat.S_ISLNK(leaf_st.st_mode):
                    return "unknown", None, "symlink_forbidden"
            except OSError:
                pass
            return "unknown", None, "unreadable_file"
        return "found", file_fd, None

    def _open_rel_from_root_fd(
        root_fd: int, rel_parts: Tuple[str, ...]
    ) -> Tuple[str, Optional[int], Optional[str]]:
        cur_fd = root_fd
        try:
            for seg in rel_parts[:-1]:
                try:
                    next_fd = os.open(seg, dir_flags, dir_fd=cur_fd)
                except FileNotFoundError:
                    return "unavailable", None, "file_not_found"
                except OSError as exc:
                    if exc.errno == errno.ELOOP:
                        return "unknown", None, "symlink_forbidden"
                    try:
                        seg_st = os.lstat(seg, dir_fd=cur_fd)
                        if stat.S_ISLNK(seg_st.st_mode):
                            return "unknown", None, "symlink_forbidden"
                    except OSError:
                        pass
                    return "unknown", None, "invalid_parent_path"
                prev_fd = cur_fd
                cur_fd = next_fd
                try:
                    os.close(prev_fd)
                except OSError:
                    pass

            return _open_leaf_in_dir(cur_fd, rel_parts[-1])
        finally:
            if cur_fd >= 0:
                try:
                    os.close(cur_fd)
                except OSError:
                    pass

    if raw_root is not None:
        abs_root, norm_err = _normalize_rt_root(raw_root)
        if abs_root is None:
            return "unknown", None, (norm_err or "invalid_root")

        root_fd, root_open_err = _rt_open_dir_chain_nofollow(abs_root)
        if root_fd is None:
            if root_open_err == "symlink_forbidden":
                return "unknown", None, "symlink_forbidden"
            return "unknown", None, "invalid_root"

        try:
            rel_parts = abs_file.relative_to(abs_root).parts
        except ValueError:
            try:
                os.close(root_fd)
            except OSError:
                pass
            return "unknown", None, "path_escape"
        if not rel_parts:
            try:
                os.close(root_fd)
            except OSError:
                pass
            return "unknown", None, "not_regular_file"

        return _open_rel_from_root_fd(root_fd, rel_parts)

    abs_default_root, norm_err = _normalize_rt_root(default_root)
    if abs_default_root is None:
        return "unknown", None, (norm_err or "invalid_root")

    try:
        rel_parts = abs_file.relative_to(abs_default_root).parts
    except ValueError:
        return "unknown", None, "path_escape"
    if not rel_parts:
        return "unknown", None, "not_regular_file"

    root_fd, root_open_err = _rt_open_dir_chain_nofollow(abs_default_root)
    if root_fd is None:
        if root_open_err == "file_not_found":
            return "unavailable", None, "file_not_found"
        if root_open_err == "symlink_forbidden":
            return "unknown", None, "symlink_forbidden"
        return "unknown", None, (root_open_err or "invalid_root")

    return _open_rel_from_root_fd(root_fd, rel_parts)


def _probe_routing_telemetry(cfg: Mapping[str, Any], no_link: bool) -> Dict[str, Any]:
    if no_link:
        return _empty_routing_telemetry("standalone", "no_link_mode")

    raw_file = _resolve_raw_routing_telemetry(cfg)
    if raw_file is None:
        return _empty_routing_telemetry("unavailable", "routing_telemetry_unconfigured")

    raw_root = _resolve_raw_routing_telemetry_root(cfg)
    default_root = str(Path(cfg["repo_root"]) / ".scratch")

    open_state, file_fd_opt, open_reason = _rt_open_file_fd(raw_file, raw_root, default_root)
    if open_state != "found" or file_fd_opt is None:
        return _empty_routing_telemetry(open_state, open_reason or "unreadable_file")

    file_fd = file_fd_opt
    chunks: List[bytes] = []
    total_bytes = 0
    try:
        fst = os.fstat(file_fd)
        if not stat.S_ISREG(fst.st_mode):
            return _empty_routing_telemetry("unknown", "not_regular_file")
        if fst.st_size > _RT_MAX_FILE_BYTES:
            return _empty_routing_telemetry("unknown", "file_too_large")
        while True:
            remaining = (_RT_MAX_FILE_BYTES + 1) - total_bytes
            if remaining <= 0:
                break
            chunk = os.read(file_fd, min(65536, remaining))
            if not chunk:
                break
            chunks.append(chunk)
            total_bytes += len(chunk)
            if total_bytes > _RT_MAX_FILE_BYTES:
                return _empty_routing_telemetry("unknown", "file_too_large")
    except OSError:
        return _empty_routing_telemetry("unknown", "read_error")
    finally:
        try:
            os.close(file_fd)
        except OSError:
            pass

    raw_bytes = b"".join(chunks)
    l0_dist: Dict[str, int] = {r: 0 for r in _RT_VALID_ROUTES}
    adopted_dist: Dict[str, int] = {r: 0 for r in _RT_VALID_ROUTES}
    task_ids = set()
    triage_count = 0
    breaker_event_count = 0
    outcome_count = 0
    breaker_recommend_count = 0

    if raw_bytes:
        for raw_line in raw_bytes.split(b"\n"):
            if raw_line.endswith(b"\r"):
                raw_line = raw_line[:-1]
            if len(raw_line) > _RT_MAX_LINE_BYTES:
                return _empty_routing_telemetry("unknown", "line_too_large")
            if not raw_line:
                continue
            try:
                line_text = raw_line.decode("utf-8")
            except UnicodeDecodeError:
                return _empty_routing_telemetry("unknown", "invalid_utf8")
            if not line_text.strip():
                continue
            try:
                parsed = json.loads(
                    line_text,
                    parse_constant=_reject_nonfinite_json,
                    object_pairs_hook=_rt_reject_duplicate_keys,
                )
            except _RtValidationError as exc:
                return _empty_routing_telemetry("unknown", exc.reason_code)
            except (ValueError, OverflowError, TypeError, RecursionError):
                return _empty_routing_telemetry("unknown", "invalid_json")
            if not isinstance(parsed, dict):
                return _empty_routing_telemetry("unknown", "invalid_json")
            try:
                et, tid, l0_r, ad_r, is_brk_rec = _rt_validate_event(parsed)
            except _RtValidationError as exc:
                return _empty_routing_telemetry("unknown", exc.reason_code)
            task_ids.add(tid)
            if et == "triage":
                triage_count += 1
                if l0_r is not None:
                    l0_dist[l0_r] += 1
                if ad_r is not None:
                    adopted_dist[ad_r] += 1
            elif et == "breaker":
                breaker_event_count += 1
                if is_brk_rec:
                    breaker_recommend_count += 1
            elif et == "outcome":
                outcome_count += 1

    event_count = triage_count + breaker_event_count + outcome_count
    return {
        "state": "available",
        "event_count": event_count,
        "task_count": len(task_ids),
        "triage_count": triage_count,
        "breaker_event_count": breaker_event_count,
        "outcome_count": outcome_count,
        "l0_route_distribution": l0_dist,
        "adopted_route_distribution": adopted_dist,
        "breaker_recommend_count": breaker_recommend_count,
        "downgrade_violations": 0,
        "executed_abort_all_false": True,
        "reason": None,
    }


_KEVH_L1_NODE_IDS = ("WF-01", "WF-03", "WF-08", "WF-12", "WF-15")
_KEVH_DISABLE_TOKENS = frozenset({"0", "false", "off", "no", "disabled", "l2_only"})


def _normalize_kevh_node_env_keys(node_id: str) -> Tuple[str, ...]:
    upper = node_id.upper()
    normalized = upper.replace("-", "_")
    candidates = (
        f"KEVH_NODE_{normalized}_MODE",
        f"KEVH_NODE_{upper}_MODE",
        f"KEVH_NODE_{node_id}_MODE",
    )
    deduped: List[str] = []
    for key in candidates:
        if key not in deduped:
            deduped.append(key)
    return tuple(deduped)


def _is_kevh_disabled_value(raw: Any) -> bool:
    if raw is None:
        return False
    return str(raw).strip().lower() in _KEVH_DISABLE_TOKENS


def _resolve_kevh_node_modes(env: Mapping[str, str]) -> Dict[str, str]:
    global_disabled = _is_kevh_disabled_value(env.get("KEVH_L1_ENABLED"))
    modes: Dict[str, str] = {}
    for node_id in _KEVH_L1_NODE_IDS:
        if global_disabled or any(
            _is_kevh_disabled_value(env.get(key))
            for key in _normalize_kevh_node_env_keys(node_id)
        ):
            modes[node_id] = "l2_only"
        else:
            modes[node_id] = "shadow"
    return modes


def probe_kev_harness(roots: Mapping[str, Optional[str]], no_link: bool) -> Dict[str, Any]:
    if no_link:
        return {
            "stage": "To-Be/Shadow",
            "status": "standalone",
            "available": False,
            "entrypoints_available": False,
            "l1_enabled": False,
            "active_traffic_allowed": False,
            "node_effective_modes": {nid: "standalone" for nid in _KEVH_L1_NODE_IDS},
            "private_dir_mode": "no-link",
            "calibration_telemetry": _empty_calibration_telemetry("standalone"),
            "reason": "no_link_mode",
        }

    kevh_root = roots.get("kevh_root")
    private_mode = _describe_kevh_private_env()
    node_modes = _resolve_kevh_node_modes(os.environ)
    active_traffic_allowed = any(mode == "active" for mode in node_modes.values())
    if not kevh_root or not os.path.isdir(kevh_root):
        return {
            "stage": "To-Be/Shadow",
            "status": "unavailable",
            "available": False,
            "entrypoints_available": False,
            "l1_enabled": bool(active_traffic_allowed),
            "active_traffic_allowed": bool(active_traffic_allowed),
            "node_effective_modes": node_modes,
            "private_dir_mode": private_mode,
            "calibration_telemetry": _empty_calibration_telemetry("unavailable"),
            "reason": "kevh_root_missing",
        }

    files = {
        "run_all": os.path.join(kevh_root, "scripts", "run_all.sh"),
        "health_check": os.path.join(kevh_root, "scripts", "health_check.sh"),
        "verify_specs": os.path.join(kevh_root, "scripts", "verify_specs.py"),
    }
    checks = {k: _check_file(v, require_exec=(k != "verify_specs")) for k, v in files.items()}
    present = sum(1 for c in checks.values() if c["exists"] and c["readable"])
    entrypoints_available = present == len(files)

    if entrypoints_available:
        status = "shadow"
        reason: Optional[str] = None
    elif present > 0:
        status = "degraded"
        reason = "partial_kevh_scripts_missing"
    else:
        status = "unavailable"
        reason = "kevh_scripts_missing"

    cal_telemetry = (
        _probe_calibration_telemetry(kevh_root, private_mode)
        if (status == "shadow" or present > 0)
        else _empty_calibration_telemetry("unavailable")
    )

    return {
        "stage": "To-Be/Shadow",
        "status": status,
        "available": present > 0,
        "entrypoints_available": bool(entrypoints_available),
        "l1_enabled": bool(active_traffic_allowed),
        "active_traffic_allowed": bool(active_traffic_allowed),
        "node_effective_modes": node_modes,
        "private_dir_mode": private_mode,
        "calibration_telemetry": cal_telemetry,
        "checks": checks,
        "reason": reason,
    }


def _describe_kevh_private_env() -> str:
    if "KEV_HARNESS_PRIVATE_DIR" not in os.environ:
        return "unset"
    val = os.environ.get("KEV_HARNESS_PRIVATE_DIR", "")
    if not val.strip():
        return "public_forced"
    return "configured"


def probe_mcts(roots: Mapping[str, Optional[str]], no_link: bool) -> Dict[str, Any]:
    if no_link:
        return {
            "stage": "To-Be/Shadow",
            "status": "standalone",
            "available": False,
            "calibration_telemetry": _empty_calibration_telemetry("standalone"),
            "reason": "no_link_mode",
        }

    mcts_root = roots.get("mcts_root")
    if not mcts_root or not os.path.isdir(mcts_root):
        return {
            "stage": "To-Be/Shadow",
            "status": "unavailable",
            "available": False,
            "calibration_telemetry": _empty_calibration_telemetry("unavailable"),
            "reason": "mcts_root_missing",
        }

    files = {
        "mcts_main": os.path.join(mcts_root, "src", "mcts_engine", "__main__.py"),
        "verify_arch": os.path.join(mcts_root, "scripts", "verify_arch.py"),
    }
    checks = {k: _check_file(v) for k, v in files.items()}
    present = sum(1 for c in checks.values() if c["exists"] and c["readable"])

    if present == len(files):
        status = "shadow"
        reason: Optional[str] = None
    elif present > 0:
        status = "degraded"
        reason = "partial_mcts_files_missing"
    else:
        status = "unavailable"
        reason = "mcts_files_missing"

    private_mode = _describe_kevh_private_env()
    cal_telemetry = (
        _probe_calibration_telemetry(mcts_root, private_mode)
        if (status == "shadow" or present > 0)
        else _empty_calibration_telemetry("unavailable")
    )

    return {
        "stage": "To-Be/Shadow",
        "status": status,
        "available": present > 0,
        "calibration_telemetry": cal_telemetry,
        "checks": checks,
        "reason": reason,
    }


def _build_dimensions(
    subsystems: Mapping[str, Mapping[str, Any]],
    pending: Mapping[str, Any],
) -> List[Dict[str, Any]]:
    wf = subsystems["workflow"]
    rag = subsystems["rag-harness"]
    ac = subsystems["agent-context"]
    kevh = subsystems["kev-harness"]
    mcts = subsystems["mcts-dual-system"]

    wf_caps = wf["capabilities"]
    wf_triage = wf_caps["triage"]
    wf_breaker = wf_caps["circuit_breaker"]
    wf_gate = wf_caps["state_gate"]
    rag_status = rag["status"]
    pending_line = pending["line"]
    ac_status = ac["status"]
    kevh_status = kevh["status"]
    kevh_l1 = kevh["l1_enabled"]
    kevh_priv = kevh["private_dir_mode"]
    ac_stale = ac.get("stale_count") if ac.get("stale_count") is not None else "n/a"
    ac_conflicts = ac.get("conflict_count") if ac.get("conflict_count") is not None else "n/a"
    p_state = pending["state"]
    p_cnt = pending["count"]
    p_cnt_suffix = f" ({p_cnt})" if p_cnt is not None else ""
    mcts_status = mcts["status"]

    return [
        {
            "id": "perception",
            "zh": "感受",
            "en": "Perception & Routing",
            "repo": "workflow",
            "stage": wf["stage"],
            "status": wf["status"],
            "summary": (
                f"triage={wf_triage}, "
                f"breaker={wf_breaker}, "
                f"state_gate={wf_gate}"
            ),
        },
        {
            "id": "memory",
            "zh": "記憶",
            "en": "Dual-Layer Memory",
            "repo": "rag-harness + agent-context",
            "stage": "As-Is",
            "status": (
                "available"
                if (rag["status"] == "available" and ac["status"] == "available")
                else ("standalone" if rag["status"] == "standalone" else (
                    "degraded"
                    if (rag["available"] or ac["available"])
                    else ("unknown" if ("unknown" in (rag["status"], ac["status"])) else "unavailable")
                ))
            ),
            "summary": (
                f"rag={rag_status} ({pending_line}); "
                f"ac={ac_status}"
            ),
        },
        {
            "id": "reflection",
            "zh": "反射",
            "en": "System 1 Intuition",
            "repo": "kev-harness",
            "stage": kevh["stage"],
            "status": kevh["status"],
            "summary": (
                f"status={kevh_status}, "
                f"l1_enabled={kevh_l1}, "
                f"private_dir={kevh_priv}"
            ),
        },
        {
            "id": "experience",
            "zh": "經驗",
            "en": "Lifecycle & Approvals",
            "repo": "agent-context + rag-harness",
            "stage": "As-Is",
            "status": ac["status"],
            "summary": (
                f"stale={ac_stale}, "
                f"conflicts={ac_conflicts}, "
                f"pending={p_state}"
                f"{p_cnt_suffix}"
            ),
        },
        {
            "id": "learning",
            "zh": "學習",
            "en": "System 2 MCTS & Distillation",
            "repo": "mcts-dual-system",
            "stage": mcts["stage"],
            "status": mcts["status"],
            "summary": f"status={mcts_status} (L2 MCTS + sleep distillation)",
        },
    ]


def _load_hud_renderer() -> Any:
    script_dir = os.environ.get("LOOP_CTL_SCRIPT_DIR", "").strip()
    if not script_dir:
        cfg_raw = os.environ.get("LOOP_CTL_CFG_JSON", "")
        if cfg_raw:
            repo_root = str(json.loads(cfg_raw).get("repo_root", "")).strip()
            if repo_root:
                script_dir = os.path.join(repo_root, "scripts")
    if not script_dir:
        script_dir = os.path.join(os.getcwd(), "scripts")
    hud_path = os.path.join(script_dir, "loop_dashboard_hud.py")
    spec = importlib.util.spec_from_file_location("loop_dashboard_hud", hud_path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"failed to load HUD module from {hud_path}")
    mod = importlib.util.module_from_spec(spec)
    sys.modules["loop_dashboard_hud"] = mod
    spec.loader.exec_module(mod)
    return mod.render_neural_hud_html


def _atomic_write_html(out_path: Path, content: str, known_paths: Sequence[str]) -> None:
    try:
        out_path.parent.mkdir(parents=True, exist_ok=True)
        tmp_name = f".loop-ctl-{os.getpid()}.tmp.html"
        tmp_path = out_path.parent / tmp_name
        tmp_path.write_text(content, encoding="utf-8")
        os.replace(str(tmp_path), str(out_path))
    except OSError as exc:
        try:
            tmp_path.unlink(missing_ok=True)
        except Exception:
            pass
        sys.stderr.write(
            f"Error: failed to write dashboard HTML: {sanitize_text(str(exc), known_paths)}\n"
        )
        raise SystemExit(EXIT_BLOCKED)


_BACKLOG_THRESHOLD_SPECS: Tuple[Tuple[str, int, int], ...] = (
    ("pending_count", 5, 20),
    ("oldest_age_days", 7, 14),
    ("stale_count", 5, 15),
    ("conflict_count", 2, 10),
    ("draft_candidate_count", 5, 12),
)


def _extract_backlog_metrics(
    pending: Mapping[str, Any],
    oldest_age_days: Optional[int],
    ac: Mapping[str, Any],
    no_link: bool,
) -> Dict[str, Optional[int]]:
    if no_link:
        return {name: None for name, _, _ in _BACKLOG_THRESHOLD_SPECS}
    raw_pending = (
        pending.get("count")
        if pending.get("state") in ("count", "zero")
        else None
    )
    return {
        "pending_count": _opt_nonneg_int(raw_pending),
        "oldest_age_days": _opt_nonneg_int(oldest_age_days),
        "stale_count": _opt_nonneg_int(ac.get("stale_count")),
        "conflict_count": _opt_nonneg_int(ac.get("conflict_count")),
        "draft_candidate_count": _opt_nonneg_int(ac.get("draft_candidate_count")),
    }


def evaluate_backlog_health(
    metrics: Mapping[str, Optional[int]],
    *,
    no_link: bool = False,
) -> Dict[str, Any]:
    """Pure evaluator: classify accumulation warnings without altering non-blocking exit 0."""
    if no_link:
        return {
            "overall_status": "standalone",
            "warning_count": 0,
            "warnings": [],
            "metrics": {name: None for name, _, _ in _BACKLOG_THRESHOLD_SPECS},
            "observable_fields": [],
            "unobservable_fields": [name for name, _, _ in _BACKLOG_THRESHOLD_SPECS],
            "blocking": False,
            "recommended_exit_code": EXIT_OK,
        }

    warnings: List[Dict[str, Any]] = []
    observable_fields: List[str] = []
    unobservable_fields: List[str] = []
    normalized_metrics: Dict[str, Optional[int]] = {}
    has_degraded = False
    has_warn = False

    for field_name, warn_th, deg_th in _BACKLOG_THRESHOLD_SPECS:
        val = _opt_nonneg_int(metrics.get(field_name))
        if val is None:
            normalized_metrics[field_name] = None
            unobservable_fields.append(field_name)
            continue
        normalized_metrics[field_name] = val
        observable_fields.append(field_name)
        if val >= deg_th:
            has_degraded = True
            warnings.append({
                "metric": field_name,
                "level": "degraded",
                "value": val,
                "threshold": deg_th,
                "action": "advisory_only_review_backlog",
            })
        elif val >= warn_th:
            has_warn = True
            warnings.append({
                "metric": field_name,
                "level": "warn",
                "value": val,
                "threshold": warn_th,
                "action": "advisory_only_review_backlog",
            })

    overall_status = "degraded" if has_degraded else ("warn" if has_warn else "ok")
    return {
        "overall_status": overall_status,
        "warning_count": len(warnings),
        "warnings": warnings,
        "metrics": normalized_metrics,
        "observable_fields": observable_fields,
        "unobservable_fields": unobservable_fields,
        "blocking": False,
        "recommended_exit_code": EXIT_OK,
    }


def _summarize_doctor(raw_subs: Mapping[str, Mapping[str, Any]]) -> Dict[str, Any]:
    ready_statuses = ("available", "shadow")
    entrypoints_ready = 0
    healthy = 0
    data_sources_configured = 0
    unconfigured_sources: List[str] = []

    rag = raw_subs.get("rag-harness", {})
    ac = raw_subs.get("agent-context", {})
    if rag.get("data_source_configured") is True:
        data_sources_configured += 1
    if ac.get("memory_source_configured") is True:
        data_sources_configured += 1

    for name, sub in raw_subs.items():
        if sub.get("status") not in ready_statuses:
            continue
        entrypoints_ready += 1
        gap_reason: Optional[str] = None
        if name == "rag-harness" and sub.get("data_source_configured") is not True:
            gap_reason = "staging_dir_unavailable"
        elif name == "agent-context" and sub.get("memory_source_configured") is not True:
            gap_reason = "memory_source_unconfigured"

        if gap_reason is not None:
            unconfigured_sources.append(f"{name}:{gap_reason}")
        else:
            healthy += 1

    return {
        "healthy": healthy,
        "entrypoints_ready": entrypoints_ready,
        "data_sources_configured": data_sources_configured,
        "unconfigured_sources": sorted(unconfigured_sources),
        "degraded": sum(1 for s in raw_subs.values() if s["status"] == "degraded"),
        "unavailable": sum(1 for s in raw_subs.values() if s["status"] == "unavailable"),
        "unknown": sum(1 for s in raw_subs.values() if str(s["status"]).startswith("unknown")),
        "standalone": sum(1 for s in raw_subs.values() if s["status"] == "standalone"),
    }


def _strip_checks(subsystems: Mapping[str, Mapping[str, Any]]) -> Dict[str, Any]:
    cleaned: Dict[str, Any] = {}
    for k, v in subsystems.items():
        cleaned[k] = {sk: sv for sk, sv in v.items() if sk != "checks"}
    return cleaned


def main() -> int:
    cfg = json.loads(os.environ["LOOP_CTL_CFG_JSON"])
    known_paths = _collect_known_paths(cfg)
    subcmd = cfg["subcmd"]
    json_mode = bool(cfg["json_mode"])
    no_link = bool(cfg["no_link"])
    deep_mode = bool(cfg.get("deep"))
    as_of = validate_as_of(cfg.get("as_of"))

    out_target: Optional[Path] = None
    if cfg.get("out_path") is not None:
        out_target = validate_out_path(
            cfg["out_path"],
            known_paths,
            telemetry_source=_resolve_raw_routing_telemetry(cfg),
        )

    roots = _resolve_roots(cfg)
    mode = "no-link" if no_link else "linked"

    if subcmd == "pending":
        pending = probe_pending(roots, no_link)
        payload = sanitize_payload(
            {
                "schema": "loop-pending/1",
                "ok": True,
                "mode": mode,
                "pending_approvals": {
                    "state": pending["state"],
                    "count": pending["count"],
                    "reason": pending["reason"],
                    "line": pending["line"],
                    "source": pending["source"],
                },
            },
            known_paths,
        )
        if json_mode:
            sys.stdout.write(json.dumps(payload, ensure_ascii=False, sort_keys=True) + "\n")
        else:
            sys.stdout.write(payload["pending_approvals"]["line"] + "\n")
        return EXIT_OK

    if subcmd == "doctor":
        pending = probe_pending(roots, no_link)
        oldest_age_days = _probe_oldest_age_days(roots, pending, no_link, deep=deep_mode)
        wf = probe_workflow(roots, no_link, deep=deep_mode)
        rag = probe_rag(roots, pending, no_link, oldest_age_days=oldest_age_days)
        ac = probe_agent_context(roots, as_of, no_link, deep=deep_mode)
        kevh = probe_kev_harness(roots, no_link)
        mcts = probe_mcts(roots, no_link)
        raw_subs = {
            "workflow": wf,
            "rag-harness": rag,
            "agent-context": ac,
            "kev-harness": kevh,
            "mcts-dual-system": mcts,
        }
        summary = _summarize_doctor(raw_subs)
        backlog_health = evaluate_backlog_health(
            _extract_backlog_metrics(pending, oldest_age_days, ac, no_link),
            no_link=no_link,
        )
        payload = sanitize_payload(
            {
                "schema": "loop-doctor/1",
                "ok": True,
                "mode": mode,
                "deep": deep_mode,
                "subsystems": raw_subs,
                "summary": summary,
                "backlog_health": backlog_health,
            },
            known_paths,
        )
        if json_mode:
            sys.stdout.write(json.dumps(payload, ensure_ascii=False, sort_keys=True) + "\n")
        else:
            sys.stdout.write(f"loop-ctl doctor (mode={mode}, deep={str(deep_mode).lower()})\n")
            for name in ("workflow", "rag-harness", "agent-context", "kev-harness", "mcts-dual-system"):
                s = payload["subsystems"][name]
                s_stage = s["stage"]
                s_status = s["status"]
                sys.stdout.write(f"- {name} [{s_stage}]: {s_status}")
                if s.get("reason"):
                    s_reason = s["reason"]
                    sys.stdout.write(f" ({s_reason})")
                sys.stdout.write("\n")
            bh = payload["backlog_health"]
            bh_status = bh["overall_status"]
            bh_wcount = bh["warning_count"]
            sys.stdout.write(
                f"Backlog Health: {bh_status} (warnings={bh_wcount}, blocking=false)\n"
            )
        return EXIT_OK

    # status & dashboard both aggregate all 5 subsystems + pending
    pending = probe_pending(roots, no_link)
    oldest_age_days = (
        _probe_oldest_age_days(roots, pending, no_link, deep=True)
        if subcmd == "status"
        else None
    )
    wf = probe_workflow(roots, no_link, deep=True)
    rag = probe_rag(roots, pending, no_link, oldest_age_days=oldest_age_days)
    ac = probe_agent_context(roots, as_of, no_link, deep=True)
    kevh = probe_kev_harness(roots, no_link)
    mcts = probe_mcts(roots, no_link)
    subsystems = _strip_checks(
        {
            "workflow": wf,
            "rag-harness": rag,
            "agent-context": ac,
            "kev-harness": kevh,
            "mcts-dual-system": mcts,
        }
    )
    routing_telemetry = _probe_routing_telemetry(cfg, no_link)

    if subcmd == "status":
        backlog_health = evaluate_backlog_health(
            _extract_backlog_metrics(pending, oldest_age_days, ac, no_link),
            no_link=no_link,
        )
        payload = sanitize_payload(
            {
                "schema": "loop-status/1",
                "ok": True,
                "mode": mode,
                "as_of": as_of,
                "subsystems": subsystems,
                "pending_approvals": {
                    "state": pending["state"],
                    "count": pending["count"],
                    "reason": pending["reason"],
                },
                "routing_telemetry": routing_telemetry,
                "backlog_health": backlog_health,
            },
            known_paths,
        )
        if json_mode:
            sys.stdout.write(json.dumps(payload, ensure_ascii=False, sort_keys=True) + "\n")
        else:
            sys.stdout.write(f"loop-ctl status (mode={mode}, as_of={as_of})\n")
            for name in ("workflow", "rag-harness", "agent-context", "kev-harness", "mcts-dual-system"):
                s = payload["subsystems"][name]
                s_stage = s["stage"]
                s_status = s["status"]
                sys.stdout.write(f"- {name} [{s_stage}]: {s_status}")
                if s.get("reason"):
                    s_reason = s["reason"]
                    sys.stdout.write(f" ({s_reason})")
                sys.stdout.write("\n")
            sys.stdout.write(pending["line"] + "\n")
            rt = payload["routing_telemetry"]
            rt_state = rt["state"]
            if rt_state == "available":
                rt_ev = rt["event_count"]
                rt_tk = rt["task_count"]
                sys.stdout.write(f"Routing Telemetry: available (events={rt_ev}, tasks={rt_tk})\n")
            elif rt.get("reason"):
                rt_reason = rt["reason"]
                sys.stdout.write(f"Routing Telemetry: {rt_state} ({rt_reason})\n")
            else:
                sys.stdout.write(f"Routing Telemetry: {rt_state}\n")
            bh = payload["backlog_health"]
            bh_status = bh["overall_status"]
            bh_wcount = bh["warning_count"]
            sys.stdout.write(
                f"Backlog Health: {bh_status} (warnings={bh_wcount}, blocking=false)\n"
            )
        return EXIT_OK

    # subcmd == "dashboard"
    sanitized_subs = sanitize_payload(subsystems, known_paths)
    sanitized_pending = sanitize_payload(pending, known_paths)
    sanitized_rt = sanitize_payload(routing_telemetry, known_paths)
    dimensions = sanitize_payload(_build_dimensions(sanitized_subs, sanitized_pending), known_paths)
    source_overrides = _build_source_overrides(cfg, no_link)
    render_neural_hud_html = _load_hud_renderer()
    rendered_html = render_neural_hud_html(
        {
            "mode": mode,
            "as_of": as_of,
            "subsystems": sanitized_subs,
            "pending": sanitized_pending,
            "dimensions": dimensions,
            "source_overrides": source_overrides,
            "routing_telemetry": sanitized_rt,
        }
    )
    rendered_html = sanitize_text_multiline(rendered_html, known_paths)

    written = False
    out_name: Optional[str] = None
    if out_target is not None:
        _atomic_write_html(out_target, rendered_html, known_paths)
        written = True
        out_name = out_target.name

    if json_mode:
        payload = sanitize_payload(
            {
                "schema": "loop-dashboard/1",
                "ok": True,
                "mode": mode,
                "as_of": as_of,
                "written": written,
                "out_name": out_name,
                "dimensions": dimensions,
                "subsystems": sanitized_subs,
                "pending_approvals": {
                    "state": sanitized_pending["state"],
                    "count": sanitized_pending["count"],
                    "reason": sanitized_pending["reason"],
                },
                "routing_telemetry": sanitized_rt,
            },
            known_paths,
        )
        if not written:
            payload["html"] = rendered_html
        sys.stdout.write(json.dumps(payload, ensure_ascii=False, sort_keys=True) + "\n")
    elif written:
        sys.stdout.write(f"[OK] dashboard written: {out_name}\n")
    else:
        sys.stdout.write(rendered_html)
    return EXIT_OK


def sanitize_text_multiline(text: str, known_paths: Sequence[str] = ()) -> str:
    lines = text.splitlines(keepends=True)
    out: List[str] = []
    for line in lines:
        ending = "\n" if line.endswith("\n") else ""
        body = line[:-1] if ending else line
        for kp in known_paths:
            if kp in body:
                body = body.replace(kp, "<path>")
        body = _ABS_PATH_TOKEN_RE.sub("<path>", body)
        body = _GENERIC_ABS_TOKEN_RE.sub("<path>", body)
        out.append(body + ending)
    return "".join(out)


if __name__ == "__main__":
    raise SystemExit(main())
'
