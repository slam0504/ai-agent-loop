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
    "$AS_OF" "$AS_OF_SET"
)

export LOOP_CTL_CFG_JSON

"$PY_BIN" -B -c '
from __future__ import annotations

from datetime import date, datetime
import html
import json
import os
from pathlib import Path
import re
import subprocess
import sys
from typing import Any, Dict, List, Mapping, Optional, Sequence, Tuple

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
    ):
        val = cfg.get(key)
        if isinstance(val, str) and val:
            items.append(val)

    expanded: set[str] = set()
    for raw in items:
        if len(raw) <= 1:
            continue
        expanded.add(raw)
        try:
            expanded.add(os.path.abspath(raw))
            expanded.add(os.path.realpath(raw))
        except OSError:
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


def validate_out_path(raw_path: str, known_paths: Sequence[str]) -> Path:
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

    def _find_sibling(*rel_paths: str) -> Optional[str]:
        if os.environ.get("LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER") == "1":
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
            text=True,
            env=env,
            timeout=timeout_sec,
            check=False,
        )
        return proc.returncode, proc.stdout or "", proc.stderr or "", None
    except subprocess.TimeoutExpired:
        return None, "", "", "timeout"
    except OSError as exc:
        return None, "", "", f"exec_{type(exc).__name__}"


def _format_pending_line(state: str, count: Optional[int], reason: Optional[str]) -> str:
    if state == "count":
        return f"Pending RAG Approvals: {count}"
    if state == "zero":
        return "Pending RAG Approvals: 0"
    if state == "unavailable":
        return "Pending RAG Approvals: unavailable"
    safe = _sanitize_reason(reason or "error")
    return f"Pending RAG Approvals: unknown ({safe})"


def probe_pending(roots: Mapping[str, Optional[str]], no_link: bool) -> Dict[str, Any]:
    if no_link:
        return {
            "state": "unavailable",
            "count": None,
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
                "reason": _sanitize_reason(exec_err),
                "line": _format_pending_line("unknown", None, exec_err),
                "source": "pre-audit-pending.sh",
            }
        if rc != 0:
            reason = f"exit_{rc}"
            return {
                "state": "unknown",
                "count": None,
                "reason": reason,
                "line": _format_pending_line("unknown", None, reason),
                "source": "pre-audit-pending.sh",
            }
        try:
            obj = json.loads(out.strip()) if out.strip() else None
        except ValueError:
            obj = None
        if not isinstance(obj, dict):
            return {
                "state": "unknown",
                "count": None,
                "reason": "invalid_json",
                "line": _format_pending_line("unknown", None, "invalid_json"),
                "source": "pre-audit-pending.sh",
            }
        state = obj.get("state")
        count = obj.get("pending_count")
        reason = obj.get("reason")
        if state == "count" and isinstance(count, int) and not isinstance(count, bool) and count > 0:
            return {
                "state": "count",
                "count": count,
                "reason": None,
                "line": _format_pending_line("count", count, None),
                "source": "pre-audit-pending.sh",
            }
        if state == "zero" and count == 0 and not isinstance(count, bool):
            return {
                "state": "zero",
                "count": 0,
                "reason": None,
                "line": _format_pending_line("zero", 0, None),
                "source": "pre-audit-pending.sh",
            }
        if state == "unavailable":
            safe_reason = _sanitize_reason(str(reason or "unavailable"))
            return {
                "state": "unavailable",
                "count": None,
                "reason": safe_reason,
                "line": "Pending RAG Approvals: unavailable",
                "source": "pre-audit-pending.sh",
            }
        safe_reason = _sanitize_reason(str(reason or f"invalid_state_{state}"))
        return {
            "state": "unknown",
            "count": None,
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
                "reason": _sanitize_reason(exec_err),
                "line": _format_pending_line("unknown", None, exec_err),
                "source": "rag_queue.py",
            }
        parsed: Optional[Dict[str, Any]] = None
        if out.strip():
            try:
                raw_obj = json.loads(out.strip())
                if isinstance(raw_obj, dict):
                    parsed = raw_obj
            except ValueError:
                parsed = None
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
                "reason": safe,
                "line": _format_pending_line("unknown", None, safe),
                "source": "rag_queue.py",
            }
        if parsed is None or parsed.get("ok") is not True or not isinstance(payload, dict):
            reason = _sanitize_reason(err_code or "invalid_payload")
            return {
                "state": "unknown",
                "count": None,
                "reason": reason,
                "line": _format_pending_line("unknown", None, reason),
                "source": "rag_queue.py",
            }
        count = payload.get("pending_count")
        if isinstance(count, bool) or not isinstance(count, int) or count < 0:
            return {
                "state": "unknown",
                "count": None,
                "reason": "invalid_pending_count",
                "line": _format_pending_line("unknown", None, "invalid_pending_count"),
                "source": "rag_queue.py",
            }
        if count == 0:
            return {
                "state": "zero",
                "count": 0,
                "reason": None,
                "line": "Pending RAG Approvals: 0",
                "source": "rag_queue.py",
            }
        return {
            "state": "count",
            "count": count,
            "reason": None,
            "line": f"Pending RAG Approvals: {count}",
            "source": "rag_queue.py",
        }

    return {
        "state": "unavailable",
        "count": None,
        "reason": "pending_probe_unavailable",
        "line": "Pending RAG Approvals: unavailable",
        "source": "none",
    }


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


def probe_rag(roots: Mapping[str, Optional[str]], pending: Mapping[str, Any], no_link: bool) -> Dict[str, Any]:
    if no_link:
        return {
            "stage": "As-Is",
            "status": "standalone",
            "available": False,
            "pending_state": "unavailable",
            "pending_count": None,
            "reason": "no_link_mode",
        }

    rag_root = roots.get("rag_root")
    if not rag_root or not os.path.isdir(rag_root):
        return {
            "stage": "As-Is",
            "status": "unavailable",
            "available": False,
            "pending_state": pending["state"],
            "pending_count": pending["count"],
            "reason": "rag_root_missing",
        }

    files = {
        "rag_queue": os.path.join(rag_root, "setup", "rag-lib", "rag_queue.py"),
        "rag_cli": os.path.join(rag_root, "setup", "rag-lib", "rag.py"),
        "tw_adapter": os.path.join(rag_root, "setup", "rag-lib", "teamwork", "tw_adapter.py"),
    }
    checks = {k: _check_file(v) for k, v in files.items()}
    present_count = sum(1 for c in checks.values() if c["exists"] and c["readable"])

    if present_count == 0:
        status = "unavailable"
        reason: Optional[str] = "rag_scripts_missing"
    elif pending["state"] == "unknown":
        status = "unknown"
        reason = pending.get("reason")
    elif present_count == len(files):
        status = "available"
        reason = None if pending["state"] in ("count", "zero") else pending.get("reason")
    else:
        status = "degraded"
        reason = "partial_rag_scripts_missing"

    return {
        "stage": "As-Is",
        "status": status,
        "available": status in ("available", "degraded"),
        "pending_state": pending["state"],
        "pending_count": pending["count"],
        "checks": checks,
        "reason": reason,
    }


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
            "stale_count": None,
            "conflict_count": None,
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
            "stale_count": None,
            "conflict_count": None,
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
            "stale_count": None,
            "conflict_count": None,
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
            "stale_count": None,
            "conflict_count": None,
            "draft_candidate_count": None,
            "total_entries": None,
            "checks": checks,
            "reason": reason,
        }

    if not deep:
        return {
            "stage": "As-Is",
            "status": "available",
            "available": True,
            "memory_lifecycle": "available",
            "stale_count": None,
            "conflict_count": None,
            "draft_candidate_count": None,
            "total_entries": None,
            "checks": checks,
            "reason": None,
        }

    # Resolve optional memory source (never crash if default ~/.config is sandboxed/missing)
    mem_fixture = roots.get("ac_memory_fixture")
    mem_dir = roots.get("ac_memory_dir")
    if not mem_fixture and not mem_dir:
        try:
            default_mem_dir = Path.home() / ".config" / "agent-context" / "memories" / "approved"
            if default_mem_dir.is_dir() and any(default_mem_dir.rglob("*.md")):
                mem_dir = str(default_mem_dir)
        except OSError:
            mem_dir = None

    if not mem_fixture and not mem_dir:
        return {
            "stage": "As-Is",
            "status": "available",
            "available": True,
            "memory_lifecycle": "available",
            "stale_count": None,
            "conflict_count": None,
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
    if roots.get("rag_db") and os.path.isfile(str(roots["rag_db"])):
        cmd.extend(["--rag-db", str(roots["rag_db"])])
    cmd.extend(["--as-of", as_of])

    rc, out, _err, exec_err = _run_ro_cmd(cmd, env_overrides={"PYTHONPATH": src_dir}, timeout_sec=10.0)
    if exec_err or rc != 0:
        reason = _sanitize_reason(exec_err or f"exit_{rc}")
        return {
            "stage": "As-Is",
            "status": "unknown",
            "available": False,
            "memory_lifecycle": f"unknown ({reason})",
            "stale_count": None,
            "conflict_count": None,
            "draft_candidate_count": None,
            "total_entries": None,
            "checks": checks,
            "reason": reason,
        }

    try:
        data = json.loads(out.strip()) if out.strip() else None
    except ValueError:
        data = None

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
            "stale_count": None,
            "conflict_count": None,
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
            "stale_count": None,
            "conflict_count": None,
            "draft_candidate_count": None,
            "total_entries": None,
            "checks": checks,
            "reason": "missing_fields",
        }

    return {
        "stage": "As-Is",
        "status": "available",
        "available": True,
        "memory_lifecycle": "available",
        "stale_count": len(stale_list),
        "conflict_count": len(conflict_list),
        "draft_candidate_count": len(draft_list) if isinstance(draft_list, list) else None,
        "total_entries": total_entries if isinstance(total_entries, int) and not isinstance(total_entries, bool) else None,
        "checks": checks,
        "reason": None,
    }


def probe_kev_harness(roots: Mapping[str, Optional[str]], no_link: bool) -> Dict[str, Any]:
    if no_link:
        return {
            "stage": "To-Be/Shadow",
            "status": "standalone",
            "available": False,
            "l1_enabled": False,
            "private_dir_mode": "no-link",
            "reason": "no_link_mode",
        }

    kevh_root = roots.get("kevh_root")
    if not kevh_root or not os.path.isdir(kevh_root):
        return {
            "stage": "To-Be/Shadow",
            "status": "unavailable",
            "available": False,
            "l1_enabled": os.environ.get("KEVH_L1_ENABLED", "0") == "1",
            "private_dir_mode": _describe_kevh_private_env(),
            "reason": "kevh_root_missing",
        }

    files = {
        "run_all": os.path.join(kevh_root, "scripts", "run_all.sh"),
        "health_check": os.path.join(kevh_root, "scripts", "health_check.sh"),
        "verify_specs": os.path.join(kevh_root, "scripts", "verify_specs.py"),
    }
    checks = {k: _check_file(v, require_exec=(k != "verify_specs")) for k, v in files.items()}
    present = sum(1 for c in checks.values() if c["exists"] and c["readable"])

    if present == len(files):
        status = "shadow"
        reason: Optional[str] = None
    elif present > 0:
        status = "degraded"
        reason = "partial_kevh_scripts_missing"
    else:
        status = "unavailable"
        reason = "kevh_scripts_missing"

    return {
        "stage": "To-Be/Shadow",
        "status": status,
        "available": present > 0,
        "l1_enabled": os.environ.get("KEVH_L1_ENABLED", "0") == "1",
        "private_dir_mode": _describe_kevh_private_env(),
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
            "reason": "no_link_mode",
        }

    mcts_root = roots.get("mcts_root")
    if not mcts_root or not os.path.isdir(mcts_root):
        return {
            "stage": "To-Be/Shadow",
            "status": "unavailable",
            "available": False,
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

    return {
        "stage": "To-Be/Shadow",
        "status": status,
        "available": present > 0,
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


def _render_dashboard_html(
    *,
    mode: str,
    as_of: str,
    subsystems: Mapping[str, Mapping[str, Any]],
    pending: Mapping[str, Any],
    dimensions: Sequence[Mapping[str, Any]],
) -> str:
    def _badge_cls(status: str) -> str:
        if status in ("available", "healthy", "count", "zero"):
            return "badge-ok"
        if status in ("shadow",):
            return "badge-shadow"
        if status in ("degraded", "standalone"):
            return "badge-warn"
        if status.startswith("unknown"):
            return "badge-unknown"
        return "badge-off"

    dim_cards: List[str] = []
    for dim in dimensions:
        cls = _badge_cls(str(dim["status"]))
        dim_zh = html.escape(str(dim["zh"]))
        dim_en = html.escape(str(dim["en"]))
        dim_status = html.escape(str(dim["status"]))
        dim_repo = html.escape(str(dim["repo"]))
        dim_stage = html.escape(str(dim["stage"]))
        dim_summary = html.escape(str(dim["summary"]))
        dim_cards.append(
            "<article class=\"card\">"
            f"<div class=\"card-head\"><span class=\"dim-title\">{dim_zh} · {dim_en}</span>"
            f"<span class=\"badge {cls}\">{dim_status}</span></div>"
            f"<div class=\"meta\">Repo: <code>{dim_repo}</code> · Stage: <strong>{dim_stage}</strong></div>"
            f"<p class=\"summary\">{dim_summary}</p>"
            "</article>"
        )

    sub_rows: List[str] = []
    for name in ("workflow", "rag-harness", "agent-context", "kev-harness", "mcts-dual-system"):
        sub = subsystems[name]
        cls = _badge_cls(str(sub["status"]))
        reason = sub.get("reason") or "-"
        sub_stage = html.escape(str(sub["stage"]))
        sub_status = html.escape(str(sub["status"]))
        sub_rows.append(
            "<tr>"
            f"<td><code>{html.escape(name)}</code></td>"
            f"<td>{sub_stage}</td>"
            f"<td><span class=\"badge {cls}\">{sub_status}</span></td>"
            f"<td>{html.escape(str(reason))}</td>"
            "</tr>"
        )

    p_cls = _badge_cls(str(pending["state"]))
    p_count_display = str(pending["count"]) if pending["count"] is not None else "-"
    p_reason_display = str(pending["reason"]) if pending.get("reason") else "-"
    dim_cards_html = "".join(dim_cards)
    sub_rows_html = "".join(sub_rows)
    p_line_html = html.escape(str(pending["line"]))
    p_state_html = html.escape(str(pending["state"]))
    p_source_html = html.escape(str(pending.get("source") or "none"))

    return f"""<!DOCTYPE html>
<html lang="zh-Hant">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>ai-agent-loop Cognitive Dashboard</title>
<style>
  :root {{
    --bg: #07080f;
    --panel: #0d1021;
    --panel-alt: #121730;
    --border: rgba(0, 240, 255, 0.3);
    --neon-cyan: #00f0ff;
    --neon-magenta: #ff2a85;
    --neon-yellow: #fcee0a;
    --text: #e6faff;
    --muted: #8ab4c9;
    --ok-bg: rgba(0, 240, 255, 0.12);
    --ok-fg: #00f0ff;
    --ok-bd: rgba(0, 240, 255, 0.78);
    --shadow-bg: rgba(168, 85, 247, 0.16);
    --shadow-fg: #d8b4fe;
    --shadow-bd: rgba(192, 132, 252, 0.78);
    --warn-bg: rgba(252, 238, 10, 0.14);
    --warn-fg: #fcee0a;
    --warn-bd: rgba(252, 238, 10, 0.82);
    --unk-bg: rgba(255, 42, 133, 0.14);
    --unk-fg: #ff77b7;
    --unk-bd: rgba(255, 42, 133, 0.75);
    --off-bg: rgba(255, 42, 133, 0.2);
    --off-fg: #ff4d94;
    --off-bd: rgba(255, 42, 133, 0.9);
    --font-display: "Michroma", "Orbitron", "Share Tech Mono", "Taipei Sans TC", "GenSekiGothic TW", ui-monospace, monospace, sans-serif;
    --font-mono: "Share Tech Mono", "Orbitron", "Taipei Sans TC", "GenSekiGothic TW", ui-monospace, SFMono-Regular, Menlo, monospace;
  }}
  * {{ box-sizing: border-box; }}
  body {{
    margin: 0;
    padding: 28px 24px 36px;
    font-family: var(--font-display);
    background-color: var(--bg);
    background-image:
      radial-gradient(circle at 12% 8%, rgba(0, 240, 255, 0.11), transparent 36%),
      radial-gradient(circle at 88% 14%, rgba(255, 42, 133, 0.11), transparent 34%),
      repeating-linear-gradient(
        0deg,
        rgba(0, 240, 255, 0.035) 0px,
        rgba(0, 240, 255, 0.035) 1px,
        transparent 1px,
        transparent 32px
      ),
      repeating-linear-gradient(
        90deg,
        rgba(0, 240, 255, 0.035) 0px,
        rgba(0, 240, 255, 0.035) 1px,
        transparent 1px,
        transparent 32px
      );
    color: var(--text);
    line-height: 1.55;
    min-height: 100vh;
    position: relative;
  }}
  .scanlines {{
    position: fixed;
    inset: 0;
    pointer-events: none;
    z-index: 999;
    background: repeating-linear-gradient(
      180deg,
      rgba(0, 240, 255, 0.03) 0px,
      rgba(0, 240, 255, 0.03) 1px,
      rgba(7, 8, 15, 0.14) 1px,
      rgba(7, 8, 15, 0.14) 3px
    );
    animation: scanFlicker 6s linear infinite;
  }}
  @keyframes scanFlicker {{
    0%, 100% {{ opacity: 0.55; }}
    50% {{ opacity: 0.38; }}
  }}
  @keyframes hudPulse {{
    0%, 100% {{
      opacity: 1;
      box-shadow: 0 0 8px var(--neon-cyan), 0 0 18px rgba(0, 240, 255, 0.65);
    }}
    50% {{
      opacity: 0.45;
      box-shadow: 0 0 4px var(--neon-magenta), 0 0 10px rgba(255, 42, 133, 0.5);
    }}
  }}
  .wrap {{
    max-width: 1140px;
    margin: 0 auto;
    position: relative;
    z-index: 1;
  }}
  .hud-header {{
    display: flex;
    flex-wrap: wrap;
    justify-content: space-between;
    align-items: center;
    gap: 16px;
    padding: 18px 22px;
    margin-bottom: 24px;
    background: linear-gradient(135deg, rgba(13, 16, 33, 0.96), rgba(18, 23, 48, 0.92));
    border: 1px solid var(--border);
    border-top: 2px solid var(--neon-cyan);
    border-left: 3px solid var(--neon-magenta);
    clip-path: polygon(0 0, calc(100% - 14px) 0, 100% 14px, 100% 100%, 14px 100%, 0 calc(100% - 14px));
    box-shadow:
      0 0 24px rgba(0, 240, 255, 0.14),
      inset 0 0 24px rgba(0, 240, 255, 0.05);
  }}
  .hud-title-row {{
    display: flex;
    align-items: center;
    gap: 12px;
  }}
  .hud-pulse {{
    width: 10px;
    height: 10px;
    border-radius: 50%;
    background: var(--neon-cyan);
    flex-shrink: 0;
    animation: hudPulse 2.2s ease-in-out infinite;
  }}
  h1 {{
    margin: 0;
    font-size: 1.35rem;
    letter-spacing: 0.06em;
    text-transform: uppercase;
    color: var(--text);
    text-shadow:
      0 0 10px rgba(0, 240, 255, 0.6),
      2px 0 12px rgba(255, 42, 133, 0.45);
  }}
  .hud-pills {{
    display: flex;
    flex-wrap: wrap;
    gap: 10px;
  }}
  .pill {{
    display: inline-flex;
    align-items: center;
    gap: 8px;
    padding: 5px 12px;
    font-family: var(--font-mono);
    font-size: 0.82rem;
    letter-spacing: 0.06em;
    text-transform: uppercase;
    background: rgba(7, 8, 15, 0.88);
    border: 1px solid rgba(0, 240, 255, 0.45);
    color: var(--text);
    clip-path: polygon(0 0, calc(100% - 8px) 0, 100% 8px, 100% 100%, 8px 100%, 0 calc(100% - 8px));
    box-shadow: 0 0 10px rgba(0, 240, 255, 0.14);
  }}
  .pill-key {{
    color: var(--neon-cyan);
    text-shadow: 0 0 8px rgba(0, 240, 255, 0.55);
  }}
  h2 {{
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 10px;
    margin: 26px 0 14px;
    padding-bottom: 6px;
    border-bottom: 1px solid rgba(0, 240, 255, 0.22);
    font-size: 0.98rem;
    color: var(--text);
    text-transform: uppercase;
    letter-spacing: 0.07em;
    text-shadow: 0 0 8px rgba(0, 240, 255, 0.3);
  }}
  .hud-tag {{
    display: inline-block;
    padding: 2px 9px;
    font-family: var(--font-mono);
    font-size: 0.8rem;
    letter-spacing: 0.08em;
    color: var(--neon-yellow);
    background: rgba(252, 238, 10, 0.1);
    border: 1px solid rgba(252, 238, 10, 0.65);
    text-shadow: 0 0 8px rgba(252, 238, 10, 0.5);
    box-shadow: 0 0 10px rgba(252, 238, 10, 0.16);
  }}
  .grid {{
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(260px, 1fr));
    gap: 16px;
  }}
  .card {{
    background: linear-gradient(160deg, var(--panel), var(--panel-alt));
    border: 1px solid var(--border);
    border-top: 2px solid var(--neon-cyan);
    border-left: 2px solid rgba(0, 240, 255, 0.72);
    padding: 15px 17px;
    clip-path: polygon(0 0, calc(100% - 14px) 0, 100% 14px, 100% 100%, 14px 100%, 0 calc(100% - 14px));
    box-shadow:
      0 0 16px rgba(0, 240, 255, 0.11),
      inset 0 0 20px rgba(0, 240, 255, 0.04);
    transition: transform 0.18s ease, box-shadow 0.18s ease, border-color 0.18s ease;
  }}
  .card:hover {{
    border-color: var(--neon-magenta);
    box-shadow:
      0 0 22px rgba(255, 42, 133, 0.22),
      inset 0 0 20px rgba(0, 240, 255, 0.07);
  }}
  .card-head {{
    display: flex;
    justify-content: space-between;
    align-items: center;
    gap: 8px;
    margin-bottom: 8px;
  }}
  .dim-title {{
    font-weight: 700;
    font-size: 0.96rem;
    color: var(--text);
    text-shadow: 0 0 6px rgba(0, 240, 255, 0.25);
  }}
  .meta {{
    font-family: var(--font-mono);
    font-size: 0.81rem;
    color: var(--muted);
    margin-bottom: 6px;
  }}
  .summary {{
    margin: 0;
    font-family: var(--font-mono);
    font-size: 0.86rem;
    color: var(--text);
  }}
  .badge {{
    display: inline-block;
    padding: 3px 9px;
    font-family: var(--font-mono);
    font-size: 0.76rem;
    font-weight: 700;
    letter-spacing: 0.06em;
    text-transform: uppercase;
    border: 1px solid transparent;
    clip-path: polygon(0 0, calc(100% - 6px) 0, 100% 6px, 100% 100%, 6px 100%, 0 calc(100% - 6px));
  }}
  .badge-ok {{
    background: var(--ok-bg);
    color: var(--ok-fg);
    border-color: var(--ok-bd);
    box-shadow: 0 0 10px rgba(0, 240, 255, 0.28);
    text-shadow: 0 0 6px rgba(0, 240, 255, 0.6);
  }}
  .badge-shadow {{
    background: var(--shadow-bg);
    color: var(--shadow-fg);
    border-color: var(--shadow-bd);
    box-shadow: 0 0 10px rgba(192, 132, 252, 0.28);
    text-shadow: 0 0 6px rgba(216, 180, 254, 0.5);
  }}
  .badge-warn {{
    background: var(--warn-bg);
    color: var(--warn-fg);
    border-color: var(--warn-bd);
    box-shadow: 0 0 10px rgba(252, 238, 10, 0.28);
    text-shadow: 0 0 6px rgba(252, 238, 10, 0.5);
  }}
  .badge-unknown {{
    background: var(--unk-bg);
    color: var(--unk-fg);
    border-color: var(--unk-bd);
    box-shadow: 0 0 10px rgba(255, 42, 133, 0.24);
    text-shadow: 0 0 6px rgba(255, 119, 183, 0.45);
  }}
  .badge-off {{
    background: var(--off-bg);
    color: var(--off-fg);
    border-color: var(--off-bd);
    box-shadow: 0 0 12px rgba(255, 42, 133, 0.35);
    text-shadow: 0 0 6px rgba(255, 77, 148, 0.6);
  }}
  .table-wrap {{
    width: 100%;
    overflow-x: auto;
    background: linear-gradient(160deg, var(--panel), var(--panel-alt));
    border: 1px solid var(--border);
    border-top: 2px solid var(--neon-cyan);
    border-left: 2px solid var(--neon-magenta);
    clip-path: polygon(0 0, calc(100% - 14px) 0, 100% 14px, 100% 100%, 14px 100%, 0 calc(100% - 14px));
    box-shadow: 0 0 18px rgba(0, 240, 255, 0.12);
  }}
  table {{
    width: 100%;
    border-collapse: collapse;
    background: transparent;
  }}
  th, td {{
    text-align: left;
    padding: 11px 14px;
    border-bottom: 1px solid rgba(0, 240, 255, 0.16);
    font-size: 0.86rem;
  }}
  th {{
    font-family: var(--font-mono);
    color: var(--neon-cyan);
    font-weight: 700;
    text-transform: uppercase;
    letter-spacing: 0.06em;
    background: rgba(7, 8, 15, 0.55);
    text-shadow: 0 0 8px rgba(0, 240, 255, 0.35);
  }}
  td {{
    font-family: var(--font-mono);
    color: var(--text);
  }}
  tr:last-child td {{ border-bottom: none; }}
  tbody tr:hover {{ background: rgba(0, 240, 255, 0.05); }}
  code {{
    font-family: var(--font-mono);
    font-size: 0.86em;
    color: var(--neon-cyan);
  }}
  footer {{
    margin-top: 26px;
    padding-top: 12px;
    border-top: 1px solid rgba(0, 240, 255, 0.2);
    font-family: var(--font-mono);
    font-size: 0.78rem;
    color: var(--muted);
    letter-spacing: 0.04em;
  }}
  @media (max-width: 640px) {{
    body {{ padding: 14px 12px 24px; }}
    .hud-header {{ padding: 14px; }}
    h1 {{ font-size: 1.05rem; }}
    th, td {{ padding: 9px 10px; font-size: 0.8rem; }}
  }}
  @media (prefers-reduced-motion: reduce) {{
    *, *::before, *::after {{
      animation: none !important;
      transition: none !important;
    }}
    .scanlines {{
      display: none !important;
    }}
  }}
</style>
</head>
<body>
<div class="scanlines" aria-hidden="true"></div>
<div class="wrap">
  <header class="hud-header">
    <div>
      <div class="hud-title-row">
        <span class="hud-pulse" aria-hidden="true"></span>
        <h1>ai-agent-loop · Offline Cognitive Dashboard</h1>
      </div>
      <div class="meta">Read-only 5-repository state snapshot (As-Is vs To-Be/Shadow)</div>
    </div>
    <div class="hud-pills">
      <span class="pill"><span class="pill-key">MODE</span> <strong>{html.escape(mode)}</strong></span>
      <span class="pill"><span class="pill-key">AS-OF</span> <strong>{html.escape(as_of)}</strong></span>
    </div>
  </header>

  <h2><span class="hud-tag">SYS://01</span> <span>5 Cognitive Dimensions (感受 · 記憶 · 反射 · 經驗 · 學習)</span></h2>
  <section class="grid">
    {dim_cards_html}
  </section>

  <h2><span class="hud-tag">QUEUE://02</span> <span>Pending RAG Approvals Queue</span></h2>
  <section class="card">
    <div class="card-head">
      <span class="dim-title">{p_line_html}</span>
      <span class="badge {p_cls}">{p_state_html}</span>
    </div>
    <div class="meta">Count: <strong>{html.escape(p_count_display)}</strong> · Reason: <code>{html.escape(p_reason_display)}</code> · Source: <code>{p_source_html}</code></div>
  </section>

  <h2><span class="hud-tag">NODES://03</span> <span>Subsystems Status</span></h2>
  <div class="table-wrap">
    <table>
      <thead>
        <tr><th>Subsystem</th><th>Stage</th><th>Status</th><th>Detail / Reason</th></tr>
      </thead>
      <tbody>
        {sub_rows_html}
      </tbody>
    </table>
  </div>

  <footer>Generated strictly offline via Python standard library. Zero external assets; host paths sanitized.</footer>
</div>
</body>
</html>
"""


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
    as_of = validate_as_of(cfg.get("as_of"))

    out_target: Optional[Path] = None
    if cfg.get("out_path") is not None:
        out_target = validate_out_path(cfg["out_path"], known_paths)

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
        wf = probe_workflow(roots, no_link, deep=False)
        rag = probe_rag(roots, pending, no_link)
        ac = probe_agent_context(roots, as_of, no_link, deep=False)
        kevh = probe_kev_harness(roots, no_link)
        mcts = probe_mcts(roots, no_link)
        raw_subs = {
            "workflow": wf,
            "rag-harness": rag,
            "agent-context": ac,
            "kev-harness": kevh,
            "mcts-dual-system": mcts,
        }
        summary = {
            "healthy": sum(1 for s in raw_subs.values() if s["status"] in ("available", "shadow")),
            "degraded": sum(1 for s in raw_subs.values() if s["status"] == "degraded"),
            "unavailable": sum(1 for s in raw_subs.values() if s["status"] == "unavailable"),
            "unknown": sum(1 for s in raw_subs.values() if str(s["status"]).startswith("unknown")),
            "standalone": sum(1 for s in raw_subs.values() if s["status"] == "standalone"),
        }
        payload = sanitize_payload(
            {
                "schema": "loop-doctor/1",
                "ok": True,
                "mode": mode,
                "subsystems": raw_subs,
                "summary": summary,
            },
            known_paths,
        )
        if json_mode:
            sys.stdout.write(json.dumps(payload, ensure_ascii=False, sort_keys=True) + "\n")
        else:
            sys.stdout.write(f"loop-ctl doctor (mode={mode})\n")
            for name in ("workflow", "rag-harness", "agent-context", "kev-harness", "mcts-dual-system"):
                s = payload["subsystems"][name]
                s_stage = s["stage"]
                s_status = s["status"]
                sys.stdout.write(f"- {name} [{s_stage}]: {s_status}")
                if s.get("reason"):
                    s_reason = s["reason"]
                    sys.stdout.write(f" ({s_reason})")
                sys.stdout.write("\n")
        return EXIT_OK

    # status & dashboard both aggregate all 5 subsystems + pending
    pending = probe_pending(roots, no_link)
    wf = probe_workflow(roots, no_link, deep=True)
    rag = probe_rag(roots, pending, no_link)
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

    if subcmd == "status":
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
        return EXIT_OK

    # subcmd == "dashboard"
    sanitized_subs = sanitize_payload(subsystems, known_paths)
    sanitized_pending = sanitize_payload(pending, known_paths)
    dimensions = sanitize_payload(_build_dimensions(sanitized_subs, sanitized_pending), known_paths)
    rendered_html = _render_dashboard_html(
        mode=mode,
        as_of=as_of,
        subsystems=sanitized_subs,
        pending=sanitized_pending,
        dimensions=dimensions,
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
